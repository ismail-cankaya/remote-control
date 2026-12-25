import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../pairing/sas.dart';
import 'connection.dart';
import 'errors.dart';
import 'hello.dart';
import 'paired_agent.dart';
import 'pairing_uri.dart';

String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');
Uint8List _unb64(String s) => base64Url.decode(base64Url.normalize(s));

Uint8List _hex(String h) => Uint8List.fromList([
  for (var i = 0; i < h.length; i += 2)
    int.parse(h.substring(i, i + 2), radix: 16),
]);

PairedAgent _agentFrom(
  Object? result,
  String host,
  int port,
  String fingerprint,
) {
  if (result
      case final Map<String, Object?> r &&
          {
            'token': final String token,
            'deviceId': final String id,
            'deviceName': final String name,
          }) {
    return PairedAgent(
      deviceId: id,
      name: name,
      host: host,
      port: port,
      fingerprint: fingerprint,
      token: token,
      guestUntil: parseGuestUntil(r),
    );
  }
  throw const RcPairingException('protocol');
}

Map<String, Object?> _clientParams(ClientIdentity me) => {
  'clientId': me.clientId,
  'clientName': me.name,
  'platform': me.platform,
};

/// QR yolu: parmak izi QR'dan sabitlenir, QR sırrıyla token alınır.
Future<PairedAgent> pairWithQr(PairingUri u, ClientIdentity me) async {
  final c = await RcConnection.connect(
    host: u.host,
    port: u.port,
    pinnedFingerprint: u.fingerprint,
  );
  try {
    await hello(c, me);
    final r = await c.request('pairing.claim', {
      'secret': u.secret,
      ..._clientParams(me),
    });
    return _agentFrom(r, u.host, u.port, c.peerFingerprint);
  } finally {
    await c.close();
  }
}

/// Elle yol (ADR-0017): kod → taahhüt → nonce takası → iki ekranda SAS → onay.
class SasPairing {
  SasPairing._(this._c, this.sas, this._host, this._port);

  final RcConnection _c;
  final String _host;
  final int _port;

  /// Kumandada gösterilecek 6 haneli kod; PC ekranındakiyle aynı olmalı.
  final String sas;

  /// Bu bağlantıda görülen (onaydan sonra sabitlenecek) parmak izi.
  String get fingerprint => _c.peerFingerprint;

  static Future<SasPairing> begin({
    required String host,
    required int port,
    required String code,
    required ClientIdentity me,
  }) async {
    final c = await RcConnection.connect(host: host, port: port);
    try {
      await hello(c, me);
      final b = await c.request('pairing.begin', {
        'code': code,
        ..._clientParams(me),
      });
      if (b case {'commitment': final String commitB64}) {
        final commitment = _unb64(commitB64);
        final rnd = Random.secure();
        final nc = Uint8List.fromList(
          List.generate(32, (_) => rnd.nextInt(256)),
        );
        final r = await c.request('pairing.reveal', {'nonce': _b64(nc)});
        if (r case {'nonce': final String naB64}) {
          final na = _unb64(naB64);
          final expected = computeCommitment(na);
          if (na.length != 32 || !_equal(expected, commitment)) {
            throw const RcPairingException('commitment');
          }
          final sas = computeSas(
            na: na,
            nc: nc,
            fingerprint: _hex(c.peerFingerprint),
            clientId: me.clientId,
          );
          return SasPairing._(c, sas, host, port);
        }
      }
      throw const RcPairingException('protocol');
    } catch (_) {
      await c.close();
      rethrow;
    }
  }

  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var d = 0;
    for (var i = 0; i < a.length; i++) {
      d |= a[i] ^ b[i];
    }
    return d == 0;
  }

  /// Kullanıcı kodların aynı olduğunu onayladı; PC onayını bekler (en fazla ~130 sn).
  Future<PairedAgent> confirm() async {
    try {
      final r = await _c.requestWithTimeout(
        'pairing.confirm',
        const {},
        const Duration(seconds: 130),
      );
      return _agentFrom(r, _host, _port, _c.peerFingerprint);
    } finally {
      await _c.close();
    }
  }

  /// Kullanıcı vazgeçti: bağlantı kapanır, ajan akışı bitirir.
  Future<void> cancel() => _c.close();
}
