import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:rc_core/rc_core.dart';

/// İşleyicinin fırlattığı protokol hatası.
class FakeError implements Exception {
  FakeError(this.code, this.message, [this.data]);
  final String code;
  final String message;
  final Object? data;
}

typedef FakeHandler = FutureOr<Object?> Function(RcRequest req, FakeConn conn);

class FakeConn {
  FakeConn(this.ws);
  final WebSocket ws;
  void event(String name, Map<String, Object?> data) =>
      ws.add(encodeMessage(RcEvent(name, data)));
  Future<void> drop() => ws.close();
}

String fixturePath(String name) => 'test/fixtures/$name';

/// PEM sertifikanın SHA-256(DER) parmak izi.
String fingerprintOf(String certName) {
  final pem = File(fixturePath('${certName}_cert.pem')).readAsStringSync();
  final body = pem
      .split(RegExp(r'\r?\n'))
      .where((l) => l.isNotEmpty && !l.startsWith('-----'))
      .join();
  return sha256.convert(base64.decode(body)).toString();
}

/// Sabit sertifikalı, betiklenebilir TLS WebSocket ajanı.
class FakeAgent {
  FakeAgent._(this.server, this.fingerprint);
  final HttpServer server;
  final String fingerprint;
  final conns = <FakeConn>[];
  int get port => server.port;

  static Future<FakeAgent> start(
    FakeHandler handler, {
    String cert = 'test',
  }) async {
    final ctx = SecurityContext()
      ..useCertificateChain(fixturePath('${cert}_cert.pem'))
      ..usePrivateKey(fixturePath('${cert}_key.pem'));
    final server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      ctx,
    );
    final agent = FakeAgent._(server, fingerprintOf(cert));
    server.listen((req) async {
      final ws = await WebSocketTransformer.upgrade(req);
      final conn = FakeConn(ws);
      agent.conns.add(conn);
      ws.listen((data) async {
        final msg = decodeMessage(data as String);
        if (msg is! RcRequest) return;
        try {
          final result = await handler(msg, conn);
          if (ws.closeCode == null) {
            ws.add(encodeMessage(RcResponse(msg.id, result)));
          }
        } on FakeError catch (e) {
          ws.add(
            encodeMessage(
              RcErrorResponse(msg.id, RcError(e.code, e.message, e.data)),
            ),
          );
        }
      });
    });
    return agent;
  }

  Future<void> close() => server.close(force: true);
}

/// Standart hello yanıtı.
Map<String, Object?> helloResult({
  bool paired = false,
  bool tokenRejected = false,
}) => {
  'protocolVersion': 1,
  'deviceId': 'agent-1',
  'deviceName': 'Çalışma Masası PC',
  'platform': 'windows',
  'appVersion': '0.1.0',
  'paired': paired,
  if (tokenRejected) 'tokenRejected': true,
};

const me = ClientIdentity(
  clientId: 'client-1',
  name: 'Test Telefonu',
  platform: 'android',
  appVersion: '0.1.0',
);
