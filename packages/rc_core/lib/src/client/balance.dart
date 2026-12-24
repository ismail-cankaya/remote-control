import '../protocol/message.dart';
import 'app_models.dart';
import 'elevation.dart';
import 'pc_models.dart';

/// Süre dolunca yapılacak eylem (§5.23).
enum BalanceAction {
  warn,
  lock,

  /// Ekran karartılır (5.2).
  dim,

  /// Bilgisayar uyur (5.2).
  sleep;

  static BalanceAction parse(Object? v) =>
      values.where((a) => a.name == v).firstOrNull ?? warn;
}

/// Günlük süre sınırı ve bugünkü sonucu.
class BalanceRule {
  const BalanceRule({
    required this.id,
    required this.minutes,
    required this.action,
    this.skipped = false,
    this.over = false,
    this.remaining = Duration.zero,
    this.app,
    this.extra = Duration.zero,
    this.request,
  });
  final int id;

  /// null: bilgisayarın tamamı.
  final BalanceApp? app;
  final int minutes;
  final BalanceAction action;

  /// "Bugün uygulama" dendi; yarın kendiliğinden döner.
  final bool skipped;
  final bool over;
  final Duration remaining;

  /// Yalnız bugün için eklenen süre.
  final Duration extra;

  /// Bugünkü son ek süre isteği.
  final BalanceRequest? request;
  bool get asking => request?.state == BalanceRequestState.pending;

  static BalanceRule? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], minutes = json['minutes'];
    if (id is! int || minutes is! int) return null;
    return BalanceRule(
      id: id,
      minutes: minutes,
      action: BalanceAction.parse(json['action']),
      skipped: json['skipped'] == true,
      over: json['over'] == true,
      remaining: _seconds(json['remainingSeconds']),
      app: BalanceApp.fromJson(json['app']),
      extra: _seconds(json['extraSeconds']),
      request: BalanceRequest.fromJson(json['request']),
    );
  }
}

enum BalanceRequestState { pending, granted, denied }

/// Ek süre isteği.
class BalanceRequest {
  const BalanceRequest({required this.id, required this.state, this.at});
  final int id;
  final BalanceRequestState state;
  final DateTime? at;

  static BalanceRequest? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], at = json['at'];
    final state = BalanceRequestState.values
        .where((s) => s.name == json['state'])
        .firstOrNull;
    if (id is! int || state == null) return null;
    return BalanceRequest(
      id: id,
      state: state,
      at: at is String ? DateTime.tryParse(at) : null,
    );
  }
}

/// Sınır konabilen uygulama ve bugünkü süresi.
class BalanceApp {
  const BalanceApp({
    required this.id,
    required this.name,
    this.used = Duration.zero,
  });
  final String id;
  final String name;
  final Duration used;

  static BalanceApp? fromJson(Object? json) => switch (json) {
    {'id': final String id, 'name': final String name} => BalanceApp(
      id: id,
      name: name,
      used: _seconds(json['usedSeconds']),
    ),
    _ => null,
  };
}

Duration _seconds(Object? v) =>
    v is int && v > 0 ? Duration(seconds: v) : Duration.zero;

/// Bilgisayardaki bir Windows hesabı ve bugünkü kullanımı.
class BalanceAccount {
  const BalanceAccount({
    required this.sid,
    required this.name,
    this.admin = false,
    this.current = false,
    this.day = '',
    this.used = Duration.zero,
    this.rules = const [],
    this.zone,
    this.clockBehind = false,
    this.apps,
  });
  final String sid;

  /// `BILGISAYAR\ad`.
  final String name;
  final bool admin;

  /// Şu an ekranda oturumu olan hesap.
  final bool current;
  final String day;
  final Duration used;
  final List<BalanceRule> rules;

  /// Bugün önde duran uygulamalar, çoktan aza; null: 5.1 öncesi bilgisayar.
  final List<BalanceApp>? apps;

  /// Günün hangi saat diliminde döndüğü; yalnız sınırı olan hesapta.
  final String? zone;

  /// Bilgisayarın saati geri alınmış; sayılan gün ilerlemeyi bekliyor.
  final bool clockBehind;

  String get shortName => name.split(r'\').last;

  /// Bilgisayarın tamamına konan sınır.
  BalanceRule? get limit => rules.where((r) => r.app == null).firstOrNull;
  Iterable<BalanceRule> get appRules => rules.where((r) => r.app != null);

  static List<BalanceAccount> listFromResult(Object? json) {
    final list = asObject(json, 'balance.get')['accounts'];
    return [
      if (list is List)
        for (final a in list)
          if (a case {'sid': final String sid, 'name': final String name})
            BalanceAccount(
              sid: sid,
              name: name,
              admin: a['admin'] == true,
              current: a['current'] == true,
              day: a['day'] is String ? a['day'] as String : '',
              used: _seconds(a['usedSeconds']),
              rules: [
                if (a['rules'] case final List<Object?> rules)
                  for (final r in rules) ?BalanceRule.fromJson(r),
              ],
              zone: a['zone'] is String ? a['zone'] as String : null,
              clockBehind: a['clockBehind'] == true,
              apps: a['apps'] is List
                  ? [for (final x in a['apps'] as List) ?BalanceApp.fromJson(x)]
                  : null,
            ),
    ];
  }
}

/// Dijital denge (§5.23, ADR-0068); karşı bilgisayarda ve bu bilgisayarda aynıdır. Okumak
/// dışındakiler Yönetici Modu ister. Her işlem güncel listeyi döner.
abstract interface class BalanceApi {
  Future<List<BalanceAccount>> get();

  /// Sınır konabilecek yüklü uygulamalar.
  Future<AppList> apps();

  /// [app] null: bilgisayarın tamamı.
  Future<List<BalanceAccount>> save(
    String sid, {
    String? app,
    required int minutes,
    required BalanceAction action,
  });
  Future<List<BalanceAccount>> remove(String sid, int id);

  /// Kuralı bugünlük durdurur ya da yeniden başlatır.
  Future<List<BalanceAccount>> skip(String sid, int id, bool on);

  /// Saat düzeltildikten sonra sayılan günü ve saat dilimini bilgisayarınkine getirir.
  Future<List<BalanceAccount>> align(String sid);

  /// Ekrandaki kişi [id] sınırı için ek süre ister; yalnız bilgisayarın kendisinden.
  Future<List<BalanceAccount>> ask(int id);

  /// İsteği yanıtlar; [minutes] 0 reddeder. İkinci yanıt `answered` hatası alır.
  Future<List<BalanceAccount>> answer(
    String sid,
    int id, {
    required int request,
    required int minutes,
  });

  /// Bir şey değişti; [get] ile okunur.
  Stream<void> get changes;
}

class BalanceClient implements BalanceApi {
  BalanceClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  Future<List<BalanceAccount>> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async => BalanceAccount.listFromResult(
    await _request(method, params, const Duration(seconds: 15)),
  );

  @override
  Future<List<BalanceAccount>> get() => _call('balance.get');
  @override
  Future<AppList> apps() async => AppList.fromJson(
    await _request(
      'balance.apps',
      const <String, Object?>{},
      const Duration(seconds: 15),
    ),
  );
  @override
  Future<List<BalanceAccount>> save(
    String sid, {
    String? app,
    required int minutes,
    required BalanceAction action,
  }) => _call('balance.save', {
    'sid': sid,
    'app': ?app,
    'minutes': minutes,
    'action': action.name,
  });
  @override
  Future<List<BalanceAccount>> remove(String sid, int id) =>
      _call('balance.remove', {'sid': sid, 'id': id});
  @override
  Future<List<BalanceAccount>> skip(String sid, int id, bool on) =>
      _call('balance.skip', {'sid': sid, 'id': id, 'skip': on});
  @override
  Future<List<BalanceAccount>> align(String sid) =>
      _call('balance.align', {'sid': sid});
  @override
  Future<List<BalanceAccount>> ask(int id) => _call('balance.ask', {'id': id});
  @override
  Future<List<BalanceAccount>> answer(
    String sid,
    int id, {
    required int request,
    required int minutes,
  }) => _call('balance.answer', {
    'sid': sid,
    'id': id,
    'request': request,
    'minutes': minutes,
  });
  @override
  Stream<void> get changes =>
      _events.where((e) => e.event == 'balance.changed').map((_) {});
}
