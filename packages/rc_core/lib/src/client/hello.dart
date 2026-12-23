import '../protocol/message.dart';
import 'connection.dart';
import 'errors.dart';
import 'paired_agent.dart';

/// Kumandanın kendini tanıttığı bilgiler (`clientId` kalıcı UUID).
class ClientIdentity {
  const ClientIdentity({
    required this.clientId,
    required this.name,
    required this.platform,
    required this.appVersion,
  });
  final String clientId;
  final String name;
  final String platform; // android | windows
  final String appVersion;
}

/// `hello` yanıtı.
class HelloResult {
  const HelloResult({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.paired,
    required this.tokenRejected,
  });
  final String deviceId;
  final String deviceName;
  final String platform;
  final bool paired;
  final bool tokenRejected;
}

Map<String, Object?> _map(Object? v) {
  if (v is Map<String, Object?>) return v;
  throw const RcPairingException('protocol');
}

String _str(Map<String, Object?> m, String k) {
  final v = m[k];
  if (v is String) return v;
  throw const RcPairingException('protocol');
}

/// Bağlantının ilk mesajı.
Future<HelloResult> hello(
  RcConnection c,
  ClientIdentity me, {
  String? token,
}) async {
  final r = _map(
    await c.request('hello', {
      'protocolVersion': kProtocolVersion,
      'deviceId': me.clientId,
      'deviceName': me.name,
      'platform': me.platform,
      'appVersion': me.appVersion,
      'token': ?token,
    }),
  );
  return HelloResult(
    deviceId: _str(r, 'deviceId'),
    deviceName: _str(r, 'deviceName'),
    platform: _str(r, 'platform'),
    paired: r['paired'] == true,
    tokenRejected: r['tokenRejected'] == true,
  );
}

/// Eşleşmiş ajana sabitlenmiş parmak iziyle bağlanır ve token'la tanıtır.
/// Token iptal edilmişse [RcPairingException] (`revoked`).
Future<RcConnection> connectPaired(
  PairedAgent a,
  ClientIdentity me, {
  Duration timeout = const Duration(seconds: 10),

  /// Verilirse ağ yerine bu yerel Bluetooth köprüsüne (127.0.0.1) bağlanılır.
  int? bluetoothPort,
}) async {
  final c = bluetoothPort == null
      ? await RcConnection.connect(
          host: a.host,
          port: a.port,
          pinnedFingerprint: a.fingerprint,
          timeout: timeout,
        )
      : await RcConnection.connect(
          host: '127.0.0.1',
          port: bluetoothPort,
          pinnedFingerprint: a.fingerprint,
          timeout: const Duration(seconds: 20),
          keepAlive: RcConnection.bluetoothKeepAlive,
          requestTimeout: RcConnection.bluetoothTimeout,
        );
  try {
    final h = await hello(c, me, token: a.token);
    if (!h.paired) throw const RcPairingException('revoked');
    return c;
  } catch (_) {
    await c.close();
    rethrow;
  }
}

/// `device.info` yanıtı.
class DeviceInfo {
  const DeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.osVersion,
    required this.appVersion,
    this.bluetoothAddress,
    this.lanAddress,
  });
  final String deviceId;
  final String deviceName;
  final String platform;
  final String osVersion;
  final String appVersion;

  /// Ajanın dinlediği Bluetooth adresi ve yerel ağ adresi; bilinmiyorsa null.
  final String? bluetoothAddress;
  final AgentAddress? lanAddress;
}

Future<DeviceInfo> deviceInfo(RcConnection c) async {
  final r = _map(await c.request('device.info'));
  return DeviceInfo(
    deviceId: _str(r, 'deviceId'),
    deviceName: _str(r, 'deviceName'),
    platform: _str(r, 'platform'),
    osVersion: _str(r, 'osVersion'),
    appVersion: _str(r, 'appVersion'),
    bluetoothAddress: switch (r['bluetoothAddress']) {
      final String a when a.isNotEmpty => a,
      _ => null,
    },
    lanAddress: switch (r['lanAddress']) {
      {'host': final String h, 'port': final int p} when h.isNotEmpty => (
        host: h,
        port: p,
      ),
      _ => null,
    },
  );
}
