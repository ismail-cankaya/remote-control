import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'hid_reports.dart';

/// Android tarafındaki durum (`HidMachine`); adlar kanalda aynıdır.
enum BtPhase {
  starting,

  /// Telefon Bluetooth klavye olmayı (HID Device profili) desteklemiyor.
  unsupported,

  /// Bluetooth izni yok.
  permission,

  /// Bluetooth kapalı.
  off,

  /// Kayıt olunamadı; başka bir uygulama kullanıyor olabilir.
  failed,

  /// Kayıtlı, bağlı değil.
  ready,
  connecting,
  connected,
}

/// Son bağlantının nasıl bittiği.
enum BtNotice {
  connectFailed,

  /// Bilgisayara ulaşıldı ama telefonu klavye olarak tanımıyor: eşleme yenilenmeli.
  refused,
  lost,
}

/// Telefonla eşlenmiş aygıt.
@immutable
class BtHost {
  const BtHost(this.address, this.name, {this.computer = false});
  final String address, name;
  final bool computer;

  static BtHost? tryParse(Object? e) => switch (e) {
    {'address': final String a, 'name': final String n} => BtHost(
      a,
      n,
      computer: e['computer'] == true,
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is BtHost &&
      other.address == address &&
      other.name == name &&
      other.computer == computer;

  @override
  int get hashCode => Object.hash(address, name, computer);
}

/// Windows adı [name] olan tek eşli bilgisayar; yoksa ya da birden çoksa null.
BtHost? btComputerNamed(String name, List<BtHost> hosts) {
  final n = name.trim().toLowerCase();
  final found = [
    for (final h in hosts)
      if (h.computer && h.name.trim().toLowerCase() == n) h,
  ];
  return found.length == 1 ? found.single : null;
}

@immutable
class BtInputState {
  const BtInputState({
    this.phase = BtPhase.starting,
    this.hosts = const [],
    this.host,
    this.pending,
    this.notice,
    this.capsLock = false,
  });

  final BtPhase phase;
  final List<BtHost> hosts;

  /// Kullanıcının seçtiği bilgisayar.
  final BtHost? host;

  /// Kendiliğinden bağlanan, kullanıcının henüz onaylamadığı bilgisayar. Ona girdi gitmez.
  final BtHost? pending;
  final BtNotice? notice;

  /// Bilgisayarda Caps Lock açık.
  final bool capsLock;

  static BtInputState parse(Object? e) {
    if (e is! Map) return const BtInputState();
    return BtInputState(
      phase:
          BtPhase.values.where((p) => p.name == e['phase']).firstOrNull ??
          BtPhase.failed,
      hosts: [
        if (e['hosts'] case final List<Object?> l)
          for (final h in l) ?BtHost.tryParse(h),
      ],
      host: BtHost.tryParse(e['host']),
      pending: BtHost.tryParse(e['pending']),
      notice: BtNotice.values.where((n) => n.name == e['notice']).firstOrNull,
      capsLock: e['capsLock'] == true,
    );
  }
}

/// Telefonun Bluetooth klavye, fare ve kol olması (ADR-0041).
abstract class BtInputDevice {
  Stream<BtInputState> get states;

  /// Telefonla eşli bilgisayarlar; Bluetooth kapalıysa ya da izin yoksa null. İzin istemez.
  Future<List<BtHost>?> computers();

  /// Kaydı açar; izin yoksa bir kez ister. [host] son seçilen bilgisayardır: o bağlanırsa
  /// yeniden sorulmaz.
  Future<void> open({String? host});

  /// Bağlıyken uygulama arkaya geçince bağlantı sürsün mü (ADR-0092).
  Future<void> setBackground(bool on);

  /// Tuşları bırakır, bağlantıyı ve kaydı bitirir.
  Future<void> close();
  Future<void> requestPermission();
  Future<void> openSettings();
  Future<void> enableBluetooth();
  Future<void> discoverable();
  Future<void> retry();
  Future<void> connect(String address);
  Future<void> disconnect();

  /// Kendiliğinden bağlanan bilgisayar kullanılsın mı?
  Future<void> answer(bool accept);

  /// Gönderilemediyse false.
  Future<bool> send(int id, Uint8List report);
}

/// Android `BluetoothInputChannel` (`rc/btinput`, `rc/btinput/state`).
class ChannelBtInputDevice implements BtInputDevice {
  const ChannelBtInputDevice([
    this._methods = const MethodChannel('rc/btinput'),
    this._events = const EventChannel('rc/btinput/state'),
  ]);
  final MethodChannel _methods;
  final EventChannel _events;

  Future<T?> _call<T>(String m, [Object? args]) async {
    try {
      return await _methods.invokeMethod<T>(m, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Stream<BtInputState> get states =>
      _events.receiveBroadcastStream().map(BtInputState.parse);

  @override
  Future<List<BtHost>?> computers() async {
    final l = await _call<List<Object?>>('computers');
    return l == null ? null : [for (final h in l) ?BtHost.tryParse(h)];
  }

  @override
  Future<void> open({String? host}) => _call<void>('open', {
    'descriptor': hidDescriptor,
    'idle': hidIdle,
    'host': host,
  });

  @override
  Future<void> setBackground(bool on) => _call<void>('background', {
    'on': on,
    // Bildirimdeki düğmeler: Page Up ve Page Down.
    'taps': {
      'previous': keyboardReport(0, const [0x4B]),
      'next': keyboardReport(0, const [0x4E]),
    },
  });

  @override
  Future<void> close() => _call<void>('close');
  @override
  Future<void> requestPermission() => _call<void>('requestPermission');
  @override
  Future<void> openSettings() => _call<void>('openSettings');
  @override
  Future<void> enableBluetooth() => _call<void>('enableBluetooth');
  @override
  Future<void> discoverable() => _call<void>('discoverable');
  @override
  Future<void> retry() => _call<void>('retry');
  @override
  Future<void> connect(String address) =>
      _call<void>('connect', {'address': address});
  @override
  Future<void> disconnect() => _call<void>('disconnect');
  @override
  Future<void> answer(bool accept) => _call<void>('answer', {'accept': accept});
  @override
  Future<bool> send(int id, Uint8List report) async =>
      await _call<bool>('send', {'id': id, 'data': report}) ?? false;
}

/// Telefon uygulaması verir; PC'de null'dır ve giriş görünmez.
final btInputDeviceProvider = Provider<BtInputDevice?>((_) => null);
