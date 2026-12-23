import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../protocol/message.dart';
import 'channel.dart';
import 'errors.dart';

/// Güvenilir kök kullanmayan, yalnız [fingerprint] parmak izli sertifikayı
/// kabul eden istemci (null: her sertifika; [onCertificate] görülen izi alır).
/// Kontrol kanalı ve `/files` aktarımı aynı sabitlemeyi paylaşır.
HttpClient pinnedHttpClient(
  String? fingerprint, {
  Duration timeout = const Duration(seconds: 10),
  void Function(String fingerprint)? onCertificate,
}) => HttpClient(context: SecurityContext(withTrustedRoots: false))
  ..connectionTimeout = timeout
  ..badCertificateCallback = (cert, _, _) {
    final seen = sha256.convert(cert.der).toString();
    onCertificate?.call(seen);
    return fingerprint == null || seen == fingerprint;
  };

/// Ajanın dış kontrol kanalına (`wss://host:port/ws`) sertifika sabitlemeli bağlantı.
class RcConnection {
  RcConnection._(this._ch, this.peerFingerprint);

  final RpcChannel _ch;

  /// Varsayılan canlılık yoklaması aralığı ([connect]).
  static const defaultKeepAlive = Duration(seconds: 10);

  /// Bluetooth yavaştır: sağlam bağlantı kopmuş sayılmasın (ADR-0042 §7).
  static const bluetoothKeepAlive = Duration(seconds: 30);
  static const bluetoothTimeout = Duration(seconds: 60);

  /// Ajanın TLS sertifikasının SHA-256(DER) parmak izi (64 küçük harf hex).
  final String peerFingerprint;

  /// [pinnedFingerprint] verilirse yalnız o sertifika kabul edilir ([RcPinMismatchException]);
  /// verilmezse her sertifika kabul edilir ve [peerFingerprint] kaydedilir (SAS ile doğrulanır).
  /// Güvenilir kök sertifika kullanılmaz: CA imzalı bir sertifika da parmak izi denetiminden geçer.
  ///
  /// [keepAlive]: bu aralıkla ping gönderilir; aralık içinde pong gelmezse bağlantı
  /// kapanır ve [done] tamamlanır. Wi-Fi düşmesi, ağ değişimi, PC'nin uykuya girmesi
  /// gibi sessiz kopmalar (yarı açık TCP) böylece saniyeler içinde fark edilir ve
  /// kumanda yeniden bağlanır (ADR-0034). Ajanlar ping'e kendiliğinden pong verir.
  static Future<RcConnection> connect({
    required String host,
    required int port,
    String? pinnedFingerprint,
    Duration timeout = const Duration(seconds: 10),
    Duration keepAlive = defaultKeepAlive,
    Duration requestTimeout = const Duration(seconds: 10),
  }) async {
    String? seen;
    final client = pinnedHttpClient(
      pinnedFingerprint,
      timeout: timeout,
      onCertificate: (fp) => seen = fp,
    );
    final h = host.contains(':') ? '[$host]' : host;
    try {
      final ws = await WebSocket.connect(
        'wss://$h:$port/ws',
        customClient: client,
      ).timeout(timeout);
      ws.pingInterval = keepAlive;
      return RcConnection._(
        RpcChannel(ws, defaultTimeout: requestTimeout),
        seen!,
      );
    } catch (e) {
      if (pinnedFingerprint != null &&
          seen != null &&
          seen != pinnedFingerprint) {
        throw RcPinMismatchException(pinnedFingerprint, seen!);
      }
      throw RcUnreachableException(host, port, e);
    } finally {
      client.close();
    }
  }

  Stream<RcEvent> get events => _ch.events;
  bool get isClosed => _ch.isClosed;
  Future<void> get done => _ch.done;

  /// İstek gönderir; varsayılan süre [connect]'teki `requestTimeout`tur (10 sn).
  Future<Object?> request(
    String method, [
    Map<String, Object?> params = const {},
  ]) => _ch.request(method, params);

  /// Süresi özel istek (örn. PC onayını bekleyen `pairing.confirm`).
  Future<Object?> requestWithTimeout(
    String method,
    Map<String, Object?> params,
    Duration timeout,
  ) => _ch.request(method, params, timeout);

  Future<void> close() => _ch.close();
}
