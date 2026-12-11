import 'dart:io';

import '../protocol/message.dart';
import 'channel.dart';
import 'errors.dart';

/// `admin.pairing.start` yanıtı.
class PairingOffer {
  const PairingOffer({
    required this.code,
    required this.qrUri,
    required this.expiresAt,
  });
  final String code;
  final String qrUri;
  final DateTime expiresAt;
}

/// Ajandaki eşleşmiş bir kumanda.
class PairedClient {
  const PairedClient({
    required this.clientId,
    required this.name,
    required this.platform,
    required this.pairedAt,
    required this.lastSeenAt,
  });
  final String clientId;
  final String name;
  final String platform;
  final DateTime pairedAt;
  final DateTime lastSeenAt;
}

/// Yerel servisin yönetim kanalı (`ws://127.0.0.1:47801/admin`, ADR-0019).
class AdminClient {
  AdminClient._(this._ch);
  final RpcChannel _ch;

  /// Servis çalışmıyorsa veya token yanlışsa [RcUnreachableException].
  static Future<AdminClient> connect({
    String host = '127.0.0.1',
    int port = 47801,
    required String token,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final ws = await WebSocket.connect(
        'ws://$host:$port/admin',
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(timeout);
      return AdminClient._(RpcChannel(ws));
    } catch (e) {
      throw RcUnreachableException(host, port, e);
    }
  }

  Stream<RcEvent> get events => _ch.events;
  Future<void> get done => _ch.done;

  Future<PairingOffer> startPairing() async {
    final r = await _ch.request('admin.pairing.start');
    if (r case {
      'code': final String code,
      'qrUri': final String uri,
      'expiresAt': final String exp,
    }) {
      return PairingOffer(
        code: code,
        qrUri: uri,
        expiresAt: DateTime.parse(exp),
      );
    }
    throw const RcPairingException('protocol');
  }

  Future<void> cancelPairing() => _ch.request('admin.pairing.cancel');
  Future<void> decide(bool approve) =>
      _ch.request('admin.pairing.decide', {'approve': approve});
  Future<void> revoke(String clientId) =>
      _ch.request('admin.devices.revoke', {'clientId': clientId});

  Future<List<PairedClient>> listDevices() async {
    final r = await _ch.request('admin.devices.list');
    if (r case {'devices': final List<Object?> list}) {
      return [
        for (final d in list)
          if (d case {
            'clientId': final String id,
            'name': final String name,
            'platform': final String platform,
            'pairedAt': final String p,
            'lastSeenAt': final String l,
          })
            PairedClient(
              clientId: id,
              name: name,
              platform: platform,
              pairedAt: DateTime.parse(p),
              lastSeenAt: DateTime.parse(l),
            ),
      ];
    }
    throw const RcPairingException('protocol');
  }

  Future<void> close() => _ch.close();
}

/// `%ProgramData%\RemoteControl\admin.token` dosyasını okur.
Future<String> readAdminToken({String? programData}) async {
  final base =
      programData ?? Platform.environment['ProgramData'] ?? r'C:\ProgramData';
  return (await File(
    '$base\\RemoteControl\\admin.token',
  ).readAsString()).trim();
}
