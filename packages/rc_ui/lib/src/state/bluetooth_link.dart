import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_device.dart';

/// Eşli bilgisayara Bluetooth bağlantısı açan yerel köprü (ADR-0042).
abstract class BluetoothTunnel {
  /// Bağlantıyı açar ve 127.0.0.1'deki kapısını verir; açılamazsa [RcUnreachableException].
  Future<int> open(String address);
}

/// Android köprüsü (`BluetoothTunnelChannel.kt`).
class ChannelBluetoothTunnel implements BluetoothTunnel {
  const ChannelBluetoothTunnel();
  static const _channel = MethodChannel('rc/bttunnel');

  @override
  Future<int> open(String address) async {
    try {
      return (await _channel.invokeMethod<int>('open', {'address': address}))!;
    } on PlatformException catch (e) {
      throw RcUnreachableException('Bluetooth', 0, e.code);
    }
  }
}

/// Bu cihaz Bluetooth'tan bağlanabiliyorsa köprüsü; PC'de null.
final bluetoothTunnelProvider = Provider<BluetoothTunnel?>((ref) => null);

/// Cihaza hangi yoldan bağlı olunduğu.
enum LinkPath { network, bluetooth }

class LinkPathNotifier extends Notifier<LinkPath> {
  LinkPathNotifier(this.deviceId);
  final String deviceId;

  @override
  LinkPath build() => LinkPath.network;

  void set(LinkPath p) => state = p;
}

final linkPathProvider = NotifierProvider.autoDispose
    .family<LinkPathNotifier, LinkPath, String>(LinkPathNotifier.new);

/// Bluetooth'tayken ağın yoklanma aralığı (testlerde değiştirilebilir).
final networkProbeIntervalProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 1),
);

/// [agent] bilgisayarının Bluetooth adresi: ajandan öğrenilen, yoksa telefonla aynı adla eşli
/// tek bilgisayar. Yanlış bilgisayar çıkarsa parmak izi tutmaz ve bağlanılmaz.
Future<String?> bluetoothAddressOf(Ref ref, PairedAgent agent) async {
  if (agent.platform == 'android') return null;
  if (agent.bluetoothAddress case final a?) return a;
  final hosts = await ref.read(btInputDeviceProvider)?.computers();
  return btComputerNamed(agent.name, hosts ?? const [])?.address;
}
