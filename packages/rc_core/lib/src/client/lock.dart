import '../protocol/message.dart';
import 'elevation.dart' show RcRequestFn;
import 'pc_models.dart' show Cap, asObject;

enum LockPhase { off, pending, on }

/// Kilitlenebilen bir Windows hesabı.
class LockAccount {
  const LockAccount({
    required this.sid,
    required this.name,
    this.locked = false,
    this.own = false,
    this.admin = false,
  });
  final String sid;
  final String name;

  /// Kilit ya da bekleyen istek bu hesabı kapsıyor.
  final bool locked;

  /// "Birine ver" ile verilen hesap; yalnız başkasındayken kilitlenir (ADR-0106).
  final bool own;

  /// Verilen hesap Windows yöneticisi: kullanan kişi uzaktan kontrolü kaldırabilir.
  final bool admin;
}

/// Ayarlarla birlikte kilitlenebilen işlev (ADR-0109); [caps] kapanan yeteneklerdir.
enum LockFunction {
  screen({Cap.screenView, Cap.screenControl, Cap.screenRecord}),
  files({Cap.fsRead, Cap.fsSearch, Cap.fsWrite, Cap.fsRecycle}),
  messages({Cap.messageChat}),
  camera({Cap.cameraStream}),
  audio({
    Cap.audioVolume,
    Cap.audioMedia,
    Cap.audioStream,
    Cap.mediaNowPlaying,
    Cap.audioStreams,
    Cap.audioRinger,
  }),
  power({
    Cap.powerShutdown,
    Cap.powerRestart,
    Cap.powerSleep,
    Cap.powerHibernate,
    Cap.powerLogoff,
    Cap.powerLock,
  }),

  /// Uygulamanın tamamı: kilitli cihazda yalnız kilit ekranı kalır (ADR-0110).
  app({});

  const LockFunction(this.caps);
  final Set<String> caps;
}

/// Kilidi yöneten ya da yönetebilecek eşleşmiş cihaz.
class LockDevice {
  const LockDevice({required this.id, required this.name, this.self = false});
  final String id;
  final String name;

  /// Bu cihaz.
  final bool self;
}

/// Bir bilgisayarın ayar kilidi (protokol §5.25, ADR-0105).
class DeviceLock {
  const DeviceLock({
    this.state = LockPhase.off,
    this.effective = false,
    this.mine = false,
    this.manager = '',
    this.managerGone = false,
    this.parentPassword = false,
    this.until,
    this.accounts = const [],
    this.phone = false,
    this.asking = false,
    this.permit = Duration.zero,
    this.recovery = false,
    this.managers = const [],
    this.devices = const [],
    this.functions,
    this.known = const {},
    this.closed = const {},
  });
  final LockPhase state;

  /// Kilit şu an ekrandaki hesapta geçerli.
  final bool effective;

  /// Kilidi ya da isteği bu cihaz yönetiyor; bilgisayarın kendisinde hep false.
  final bool mine;

  /// Kilitleyen ya da kilitlemek isteyen cihazın adı.
  final String manager;

  /// Kilitleyen cihazın eşleşmesi kaldırılmış.
  final bool managerGone;

  /// Bilgisayarda ebeveyn parolası konmuş.
  final bool parentPassword;

  /// Bekleyen isteğin sonu.
  final DateTime? until;
  final List<LockAccount> accounts;

  /// Kilitlenen bir telefon: hesap ve ebeveyn parolası yoktur (ADR-0108).
  final bool phone;

  /// Cihazın başındaki izin istiyor (ADR-0107).
  final bool asking;

  /// Verilen iznin kalan süresi; yoksa sıfır.
  final Duration permit;

  /// Kurtarma kodu alınmış.
  final bool recovery;

  /// Yönetenler ve yedek yapılabilecekler; yalnız [mine] iken dolu.
  final List<LockDevice> managers;
  final List<LockDevice> devices;

  /// Ayarlarla birlikte kilitlenen işlevler; null: 7.4.3 ve öncesi, seçilemez.
  final Set<LockFunction>? functions;

  /// Karşı tarafın kilitleyebildiği işlevler.
  final Set<LockFunction> known;

  /// Bu cihazın uygulamasında şu an kapalı işlevler.
  final Set<LockFunction> closed;

  Set<String> get lockedSids => {
    for (final a in accounts)
      if (a.locked) a.sid,
  };
  String get lockedNames => [
    for (final a in accounts)
      if (a.locked) a.name,
  ].join(', ');

  factory DeviceLock.fromJson(Object? json) {
    final m = asObject(json, 'lock.get');
    String text(Object? v) => v is String ? v : '';
    List<LockDevice> list(Object? v) => [
      if (v is List<Object?>)
        for (final x in v)
          if (x case {'id': final String id, 'name': final String name})
            LockDevice(id: id, name: name, self: x['self'] == true),
    ];
    Set<LockFunction>? functions(Object? v) => v is List<Object?>
        ? {
            for (final f in LockFunction.values)
              if (v.contains(f.name)) f,
          }
        : null;
    return DeviceLock(
      functions: functions(m['functions']),
      known:
          functions(m['known']) ?? // 7.4.4 bildirmez
          LockFunction.values.toSet().difference({LockFunction.app}),
      closed: functions(m['closed']) ?? const {},
      state: LockPhase.values.firstWhere(
        (s) => s.name == m['state'],
        orElse: () => LockPhase.off,
      ),
      effective: m['effective'] == true,
      mine: m['mine'] == true,
      manager: text(m['manager']),
      managerGone: m['managerGone'] == true,
      parentPassword: m['parentPassword'] == true,
      phone: m['phone'] == true,
      asking: m['asking'] == true,
      permit: Duration(
        seconds: switch (m['permitSeconds']) {
          final int s when s > 0 => s,
          _ => 0,
        },
      ),
      recovery: m['recovery'] == true,
      managers: list(m['managers']),
      devices: list(m['devices']),
      until: DateTime.tryParse(text(m['until'])),
      accounts: [
        if (m['accounts'] case final List<Object?> l)
          for (final x in l)
            if (x case {'sid': final String sid, 'name': final String name})
              LockAccount(
                sid: sid,
                name: name,
                locked: x['locked'] == true,
                own: x['own'] == true,
                admin: x['admin'] == true,
              ),
      ],
    );
  }
}

/// Kilidin iki kanalda ortak işlemleri.
abstract interface class LockApi {
  Future<DeviceLock> get();
  Future<DeviceLock> remove();

  /// `lock.changed`: kilit, istek ya da ekrandaki hesap değişti.
  Stream<void> get changes;
}

/// Kilidi isteyen ve yöneten cihaz.
abstract interface class RemoteLockApi implements LockApi {
  /// Kilit yoksa karşıdan onay ister; varsa hesapları ve işlevleri değiştirir. [functions] null ise
  /// işlevler değişmez.
  Future<DeviceLock> set(Set<String> sids, {Set<LockFunction>? functions});

  /// Bekleyen isteği geri alır.
  Future<DeviceLock> cancel();

  /// 10 dakikalık izin verir; false isteği reddeder ya da süren izni bitirir.
  Future<DeviceLock> permit(bool allow);

  /// Yeni kurtarma kodu; eskisi geçersiz olur. Kod yalnız bu yanıtta gelir.
  Future<(DeviceLock, String)> code();

  /// Yedek yönetici ekler ya da bir yöneticiyi çıkarır.
  Future<DeviceLock> manager(String id, bool on);
}

/// Kilitlenen bilgisayarın kendisi.
abstract interface class LocalLockApi implements LockApi {
  /// Onay ebeveyn parolası ister.
  Future<DeviceLock> answer(bool approve, {String? password});

  /// Yöneten cihazdan 10 dakikalık izin ister.
  Future<DeviceLock> ask();

  /// Kurtarma koduyla kilidi kaldırır.
  Future<DeviceLock> recover(String code);

  /// İlk ebeveyn parolasını bir Windows yöneticisiyle koyar.
  Future<void> setParentPassword(
    String password, {
    required String account,
    required String windowsPassword,
  });
}

class LockClient implements RemoteLockApi, LocalLockApi {
  LockClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  static const _timeout = Duration(seconds: 15);

  Future<DeviceLock> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async => DeviceLock.fromJson(await _request(method, params, _timeout));

  @override
  Future<DeviceLock> get() => _call('lock.get');
  @override
  Future<DeviceLock> set(Set<String> sids, {Set<LockFunction>? functions}) =>
      _call('lock.set', {
        'accounts': sids.toList(),
        if (functions != null) 'functions': [for (final f in functions) f.name],
      });
  @override
  Future<DeviceLock> cancel() => _call('lock.cancel');
  @override
  Future<DeviceLock> permit(bool allow) =>
      _call('lock.permit', {'allow': allow});
  @override
  Future<(DeviceLock, String)> code() async {
    final json = asObject(
      await _request('lock.code', const {}, _timeout),
      'lock.code',
    );
    final code = json['code'];
    if (code is! String) throw const FormatException('lock.code: kod yok');
    return (DeviceLock.fromJson(json), code);
  }

  @override
  Future<DeviceLock> manager(String id, bool on) =>
      _call('lock.manager', {'id': id, 'on': on});
  @override
  Future<DeviceLock> ask() => _call('lock.ask');
  @override
  Future<DeviceLock> recover(String code) =>
      _call('lock.recover', {'code': code});
  @override
  Future<DeviceLock> remove() => _call('lock.remove');
  @override
  Future<DeviceLock> answer(bool approve, {String? password}) =>
      _call('lock.answer', {'approve': approve, 'password': ?password});
  @override
  Future<void> setParentPassword(
    String password, {
    required String account,
    required String windowsPassword,
  }) => _request('balance.password', {
    'password': password,
    'account': account,
    'windowsPassword': windowsPassword,
  }, _timeout);

  @override
  Stream<void> get changes =>
      _events.where((e) => e.event == 'lock.changed').map<void>((_) {});
}
