import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_device.dart';
import 'agent_gateway.dart';

/// Eşli bilgisayara Bluetooth bağlantısı açan yerel köprü (ADR-0042).
abstract class BluetoothTunnel {
  /// Bağlantıyı açar ve 127.0.0.1'deki kapısını verir; açılamazsa [RcUnreachableException].
  Future<int> open(String address);

  /// Bu yoldan [platform] cihazına bağlanılabilir mi: telefon bilgisayara, bilgisayar telefona.
  bool reaches(String? platform);

  /// Windows'la eşli telefonlar; telefonda boş (bilgisayarları [BtInputDevice] verir).
  Future<List<String>> phones();
}

/// Android (`BluetoothTunnelChannel.kt`) ve Windows (`bluetooth_tunnel.cpp`) köprüsü.
class ChannelBluetoothTunnel implements BluetoothTunnel {
  const ChannelBluetoothTunnel({this.toPhones = false});

  /// Bilgisayardaki köprü: telefonlara bağlanır.
  final bool toPhones;
  static const _channel = MethodChannel('rc/bttunnel');

  @override
  Future<int> open(String address) async {
    try {
      return (await _channel.invokeMethod<int>('open', {'address': address}))!;
    } on PlatformException catch (e) {
      throw RcUnreachableException('Bluetooth', 0, e.code);
    }
  }

  @override
  bool reaches(String? platform) => (platform == 'android') == toPhones;

  @override
  Future<List<String>> phones() async => toPhones
      ? await _channel.invokeListMethod<String>('phones') ?? const []
      : const [];
}

/// Bu cihaz Bluetooth'tan bağlanabiliyorsa köprüsü.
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

/// Kullanıcının bağlantı seçimi (ADR-0042 §8): cihaz başına, yalnız oturum açıkken geçerli.
enum LinkChoice { auto, network, bluetooth }

/// [fellBack]: elle seçilen yol koptu, seçim Otomatik'e döndü.
typedef LinkChoiceState = ({LinkChoice choice, bool fellBack});

class LinkChoiceNotifier extends Notifier<LinkChoiceState> {
  LinkChoiceNotifier(this.deviceId);
  final String deviceId;

  @override
  LinkChoiceState build() => (choice: LinkChoice.auto, fellBack: false);

  void set(LinkChoice c, {bool fellBack = false}) =>
      state = (choice: c, fellBack: fellBack);
}

final linkChoiceProvider = NotifierProvider.autoDispose
    .family<LinkChoiceNotifier, LinkChoiceState, String>(
      LinkChoiceNotifier.new,
    );

/// Bluetooth'tayken ağın yoklanma aralığı (testlerde değiştirilebilir).
final networkProbeIntervalProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 1),
);

/// Bluetooth'tan yapılan ilk eşleşmenin kaydı: köprünün geçici kapısı yerine bilgisayarın kendi
/// adresleri yazılır, böylece Wi-Fi'de yeniden eşleşmek gerekmez (ADR-0042 §4). Bilgisayarın ağı
/// yoksa adı yazılır; ağ adresi sonraki bağlantıda öğrenilir.
Future<PairedAgent> bluetoothPaired(
  AgentGateway gateway,
  BluetoothTunnel tunnel,
  PairedAgent paired,
  String address,
) async {
  DeviceInfo? info;
  try {
    final s = await gateway.openBluetooth(paired, await tunnel.open(address));
    info = s.info;
    await s.close();
  } catch (e) {
    if (e is RcPinMismatchException) rethrow;
  }
  final lan = info?.lanAddress ?? (host: paired.name, port: 47800);
  return paired.copyWith(
    host: lan.host,
    port: lan.port,
    altAddresses: const [],
    platform: info?.platform ?? 'windows',
    osVersion: info?.osVersion,
    bluetoothAddress: info?.bluetoothAddress ?? address,
  );
}

/// [agent] cihazının denenecek Bluetooth adresleri: bilinen adres; yoksa telefonda aynı adla eşli
/// tek bilgisayar, bilgisayarda eşli telefonlar (Android kendi adresini veremez). Yanlış cihaz
/// çıkarsa parmak izi tutmaz ve bağlanılmaz.
Future<List<String>> bluetoothAddressesOf(
  Ref ref,
  BluetoothTunnel tunnel,
  PairedAgent agent,
) async {
  if (!tunnel.reaches(agent.platform)) return const [];
  if (agent.bluetoothAddress case final a?) return [a];
  if (agent.platform == 'android') return tunnel.phones();
  final hosts = await ref.read(btInputDeviceProvider)?.computers();
  return [?btComputerNamed(agent.name, hosts ?? const [])?.address];
}
