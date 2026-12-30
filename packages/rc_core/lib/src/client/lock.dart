import '../protocol/message.dart';
import 'elevation.dart' show RcRequestFn;
import 'pc_models.dart' show asObject;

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
    return DeviceLock(
      state: LockPhase.values.firstWhere(
        (s) => s.name == m['state'],
        orElse: () => LockPhase.off,
      ),
      effective: m['effective'] == true,
      mine: m['mine'] == true,
      manager: text(m['manager']),
      managerGone: m['managerGone'] == true,
      parentPassword: m['parentPassword'] == true,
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
  /// Kilit yoksa bilgisayardan onay ister; varsa hesapları değiştirir.
  Future<DeviceLock> set(Set<String> sids);

  /// Bekleyen isteği geri alır.
  Future<DeviceLock> cancel();
}

/// Kilitlenen bilgisayarın kendisi.
abstract interface class LocalLockApi implements LockApi {
  /// Onay ebeveyn parolası ister.
  Future<DeviceLock> answer(bool approve, {String? password});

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
  Future<DeviceLock> set(Set<String> sids) =>
      _call('lock.set', {'accounts': sids.toList()});
  @override
  Future<DeviceLock> cancel() => _call('lock.cancel');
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
