import 'dart:collection';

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
    this.off = false,
    this.offDays = const [],
    this.exempt = false,
    this.windows = const [],
    this.until,
    this.dayMinutes = const [],
    this.todayMinutes,
    this.category,
    this.used,
  });
  final int id;

  /// Doluysa sınır kategorinindir; [app] onun adıdır.
  final BalanceCategory? category;

  /// Uygulama ya da kategori sınırının bugün saydığı; null: 5.6.10 öncesi bilgisayar.
  final Duration? used;

  /// Pazartesiden başlayarak günlerin kendi süresi, 0 ise [minutes] geçer; boş: bütün günler aynı
  /// (5.6.3).
  final List<int> dayMinutes;

  /// Bugünün sınırı, ek süresiz; null: 5.6.3 öncesi bilgisayar.
  final int? todayMinutes;

  /// [day] gününün (1 pazartesi) sınırı.
  int minutesOn(int day) => switch (dayMinutes.elementAtOrNull(day - 1)) {
    final m? when m > 0 => m,
    _ => minutes,
  };

  /// null: bilgisayarın tamamı.
  final BalanceApp? app;
  final int minutes;
  final BalanceAction action;

  /// Doluysa kural günlük sınır değil, kullanım saatleridir (5.4); [minutes] 0'dır.
  final List<BalanceWindow> windows;
  bool get isHours => windows.isNotEmpty;

  /// Kullanım saatinin bitişi, [over] ise yeniden başlaması; bilgisayarın saatiyle. null: yok.
  final DateTime? until;

  /// Sınırın uygulanmadığı günler (1 pazartesi); [off]: bugün onlardan biri.
  final List<int> offDays;
  final bool off;

  /// Uygulama sınıra sayılmıyor; sınırı da uygulanmaz.
  final bool exempt;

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
    final windows = [
      if (json['windows'] case final List<Object?> list)
        for (final w in list) ?BalanceWindow.fromJson(w),
    ];
    final id = json['id'], minutes = windows.isEmpty ? json['minutes'] : 0;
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
      off: json['off'] == true,
      offDays: _days(json['offDays']),
      exempt: json['exempt'] == true,
      windows: windows,
      until: _date(json['until']),
      dayMinutes: switch (json['dayMinutes']) {
        final List<Object?> l when l.length == 7 && l.every((m) => m is int) =>
          l.cast<int>().toList(),
        _ => const [],
      },
      todayMinutes: json['todayMinutes'] is int
          ? json['todayMinutes'] as int
          : null,
      category: BalanceCategory.of(json['category']),
      used: json['usedSeconds'] is int ? _seconds(json['usedSeconds']) : null,
    );
  }
}

/// Tatil; [first] ve [last] dahil. O günlerde hafta sonunun kuralları geçer (5.6.3, ADR-0072).
class BalanceHoliday {
  const BalanceHoliday(this.first, this.last);
  final DateTime first, last;

  /// Sunucunun kabul ettiği en uzun tatil.
  static const maxDays = 120;
  int get days =>
      DateTime.utc(
        last.year,
        last.month,
        last.day,
      ).difference(DateTime.utc(first.year, first.month, first.day)).inDays +
      1;
  bool overlaps(BalanceHoliday o) =>
      !first.isAfter(o.last) && !o.first.isAfter(last);

  static BalanceHoliday? fromJson(Object? json) => switch (json) {
    {'first': final String a, 'last': final String b} => switch ((
      DateTime.tryParse(a),
      DateTime.tryParse(b),
    )) {
      (final first?, final last?) => BalanceHoliday(first, last),
      _ => null,
    },
    _ => null,
  };
  Map<String, Object?> toJson() => {
    'first': first.toIso8601String().substring(0, 10),
    'last': last.toIso8601String().substring(0, 10),
  };
}

List<int> _days(Object? v) => [
  if (v is List)
    for (final d in v)
      if (d is int && d >= 1 && d <= 7) d,
];

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Seçilen günlerde kullanımın serbest olduğu saatler. [to] [from]'dan küçükse ertesi gündür.
class BalanceWindow {
  const BalanceWindow({
    required this.days,
    required this.from,
    required this.to,
  });
  final List<int> days;

  /// "09:00".
  final String from, to;

  static BalanceWindow? fromJson(Object? json) => switch (json) {
    {'from': final String from, 'to': final String to} => BalanceWindow(
      days: _days(json['days']),
      from: from,
      to: to,
    ),
    _ => null,
  };
  Map<String, Object?> toJson() => {'days': days, 'from': from, 'to': to};
}

enum BalanceReason {
  none,

  /// Öndeki uygulama sınıra sayılmıyor.
  exempt,
  dayOff,
  skipped,

  /// Kararan ekranda "Ben kullanıyorum" dendi (5.6.1).
  parent,

  /// Telefondan ara verildi (5.6.7).
  paused,

  /// Öndeki uygulama hesapta kapalı (5.6.8).
  blocked,

  /// Ödev saati; öndeki uygulama ders değil (5.6.11).
  homework,

  /// Zorunlu mola sürüyor (5.6.13).
  rest,
  hours,
  limit,
}

/// Bilgisayarda şu an geçerli olan kural (5.4); uygulanan da odur.
class BalanceNow {
  const BalanceNow({
    required this.reason,
    this.rule,
    this.app,
    this.over = false,
    this.remaining = Duration.zero,
    this.until,
  });
  final BalanceReason reason;
  final int? rule;

  /// İstisna ya da uygulama sınırı ise uygulamanın adı.
  final String? app;
  final bool over;
  final Duration remaining;
  final DateTime? until;

  static BalanceNow? fromJson(Object? json) {
    if (json is! Map) return null;
    final reason = BalanceReason.values
        .where((r) => r.name == json['reason'])
        .firstOrNull;
    if (reason == null) return null;
    return BalanceNow(
      reason: reason,
      rule: json['rule'] is int ? json['rule'] as int : null,
      app: json['app'] is String ? json['app'] as String : null,
      over: json['over'] == true,
      remaining: _seconds(json['remainingSeconds']),
      until: _date(json['until']),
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
/// Uygulama kategorisi (5.6.10, ADR-0079); süresi ortak olabilir.
enum BalanceCategory {
  game,
  video,
  chat,
  study;

  static BalanceCategory? of(Object? v) =>
      values.where((c) => c.name == v).firstOrNull;

  /// Kategori sınırının uygulama kimliği.
  String get appId => 'cat:$name';
}

class BalanceApp {
  const BalanceApp({
    required this.id,
    required this.name,
    this.used = Duration.zero,
    this.category,
  });
  final String id;
  final String name;
  final Duration used;

  /// null: kategorisi yok ya da 5.6.10 öncesi bilgisayar.
  final BalanceCategory? category;

  static BalanceApp? fromJson(Object? json) => switch (json) {
    {'id': final String id, 'name': final String name} => BalanceApp(
      id: id,
      name: name,
      used: _seconds(json['usedSeconds']),
      category: BalanceCategory.of(json['category']),
    ),
    _ => null,
  };
}

Duration _seconds(Object? v) =>
    v is int && v > 0 ? Duration(seconds: v) : Duration.zero;

/// Uygulamanın listedeki yeri (5.6.8).
enum BalanceAppRule { allow, block }

/// Listede olmayan uygulama açılır mı; engellenenler hep kapalıdır.
enum BalanceGateMode {
  open,

  /// Açılmaz.
  allow,

  /// Yalnız bu seçilmeden önce bilgisayarda olanlar açılır (5.6.9, ADR-0078).
  approve,
}

/// Bir uygulama için bekleyen izin isteği (5.6.9).
class BalanceAppRequest {
  const BalanceAppRequest({required this.id, required this.app});
  final int id;
  final BalanceApp app;
}

/// Yalnız ders uygulamalarının açıldığı saatler (5.6.11, ADR-0080).
class BalanceHomework {
  const BalanceHomework({
    this.windows = const [],
    this.until,
    this.skipped = false,
  });
  final List<BalanceWindow> windows;

  /// Şu an sürüyorsa biteceği an, bilgisayarın saatiyle; null: şu an ödev saati değil.
  final DateTime? until;

  /// Bugün uygulanmıyor.
  final bool skipped;

  static BalanceHomework? fromJson(Object? json) => json is! Map
      ? null
      : BalanceHomework(
          windows: [
            if (json['windows'] case final List<Object?> l)
              for (final w in l) ?BalanceWindow.fromJson(w),
          ],
          until: json['on'] == true ? _date(json['until']) : null,
          skipped: json['skipped'] == true,
        );
}

/// Görevin bugünkü durumu; null: yapılmadı.
enum BalanceTaskState { waiting, done, denied }

/// Bitince süre kazandıran görev (5.6.14, ADR-0083).
class BalanceTask {
  const BalanceTask({
    this.id = 0,
    required this.name,
    required this.minutes,
    this.daily = false,
    this.app,
    this.state,
  });

  /// 0: yeni.
  final int id;
  final String name;
  final int minutes;

  /// Her gün yeniden yapılabilir; değilse onaylanınca silinir.
  final bool daily;

  /// Sürenin eklendiği uygulama ya da kategori; null: bilgisayarın günlük süresi.
  final String? app;
  final BalanceTaskState? state;

  static List<BalanceTask>? listFrom(Object? json) => json is! List
      ? null
      : [
          for (final t in json)
            if (t case {
              'id': final int id,
              'name': final String name,
              'minutes': final int minutes,
            })
              BalanceTask(
                id: id,
                name: name,
                minutes: minutes,
                daily: t['daily'] == true,
                app: t['app'] is String ? t['app'] as String : null,
                state: BalanceTaskState.values.asNameMap()[t['state']],
              ),
        ];
}

/// Mola ve göz dinlendirme (5.6.13, ADR-0082).
class BalanceBreaks {
  const BalanceBreaks({
    this.eyes = false,
    this.every = 0,
    this.length = 0,
    this.force = false,
  });

  /// 20 dakikada bir uzağa bakma hatırlatması.
  final bool eyes;

  /// Kaç dakikada bir, kaç dakika; [every] 0: mola yok.
  final int every, length;

  /// Mola boyunca ekran kararır; değilse yalnız hatırlatılır.
  final bool force;
  bool get isOff => !eyes && every == 0;

  static BalanceBreaks? fromJson(Object? json) => json is! Map
      ? null
      : BalanceBreaks(
          eyes: json['eyes'] == true,
          every: json['every'] is int ? json['every'] as int : 0,
          length: json['length'] is int ? json['length'] as int : 0,
          force: json['force'] == true,
        );
  Map<String, Object?> toJson() => {
    'eyes': eyes,
    'every': every,
    'length': length,
    'force': force,
  };
}

/// Hesapta açılabilen uygulamalar (5.6.8, ADR-0077).
class BalanceGate {
  const BalanceGate({
    this.mode = BalanceGateMode.open,
    this.apps = const [],
    this.requests,
  });
  final BalanceGateMode mode;

  /// null: 5.6.9 öncesi bilgisayar; yeni uygulama onayı yoktur.
  final List<BalanceAppRequest>? requests;

  /// Yalnız izin verilenler açılır.
  bool get allowOnly => mode == BalanceGateMode.allow;
  final List<({BalanceApp app, BalanceAppRule rule})> apps;

  List<BalanceApp> _of(BalanceAppRule rule) => [
    for (final x in apps)
      if (x.rule == rule) x.app,
  ];
  List<BalanceApp> get allowed => _of(BalanceAppRule.allow);
  List<BalanceApp> get blocked => _of(BalanceAppRule.block);

  static BalanceGate? fromJson(Object? json) => json is! Map
      ? null
      : BalanceGate(
          mode:
              BalanceGateMode.values
                  .where((m) => m.name == json['mode'])
                  .firstOrNull ??
              BalanceGateMode.open,
          requests: switch (json['requests']) {
            final List<Object?> list => [
              for (final q in list)
                if (q case {'id': final int id, 'app': final Object app})
                  if (BalanceApp.fromJson(app) case final a?)
                    BalanceAppRequest(id: id, app: a),
            ],
            _ => null,
          },
          apps: [
            if (json['apps'] case final List<Object?> list)
              for (final x in list)
                if ((
                      BalanceApp.fromJson(x),
                      BalanceAppRule.values
                          .where((r) => x is Map && r.name == x['rule'])
                          .firstOrNull,
                    )
                    case (final app?, final rule?))
                  (app: app, rule: rule),
          ],
        );
}

/// Ortak hesapta süre ne zaman işler (5.6.2, ADR-0071).
enum BalanceChild {
  /// Kim kullanırsa kullansın.
  always,

  /// Ebeveyn kullanıyor: süre işlemez, sınırlar uygulanmaz.
  off,

  /// Çocuk kullanıyor.
  on,
}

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
    this.hours,
    this.exempt = const [],
    this.now,
    this.shared = false,
    this.child,
    this.kid = false,
    this.age = '',
    this.profile,
    this.private = false,
    this.paused = false,
    this.gate,
    this.homework,
    this.breaks,
    this.tasks,
    this._limited = false,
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

  /// Bilgisayarın kullanım saatleri; null: yok.
  final BalanceRule? hours;

  /// Sınıra sayılmayan uygulamalar.
  final List<BalanceApp> exempt;

  /// null: 5.4 öncesi bilgisayar; kullanım saati ve istisna yoktur.
  final BalanceNow? now;

  /// Ortak hesap: ebeveyn de kullanır, kararan ekran parolayla açılır (ADR-0070).
  final bool shared;

  /// null: hesap ortak değil ya da 5.6.2 öncesi bilgisayar.
  final BalanceChild? child;

  /// Çocuk profili (5.6.4, ADR-0073); Windows hesabı değildir, [name] çocuğun adıdır.
  final bool kid;

  /// Profilin yaş aralığı ("5-7"); boş: belirtilmedi.
  final String age;

  /// Windows hesabının bağlı olduğu profil, boş: yok; null: 5.6.4 öncesi bilgisayar. Bağlıyken
  /// hesabın kendi sınırları uygulanmaz.
  final String? profile;
  bool get hasProfile => profile?.isNotEmpty ?? false;

  /// Başkasının hesabı (5.6.5, ADR-0074): bilgisayarda Yönetici Modu kapalıyken yalnız adı ve
  /// türü gelir; kullanımı ve kuralları gelmez.
  final bool private;

  /// Telefondan ara verildi: ekran kararık, süre işlemiyor (5.6.7).
  final bool paused;

  /// null: 5.6.8 öncesi bilgisayar.
  final BalanceGate? gate;

  /// null: 5.6.11 öncesi bilgisayar.
  final BalanceHomework? homework;

  /// null: 5.6.13 öncesi bilgisayar.
  final BalanceBreaks? breaks;

  /// null: 5.6.14 öncesi bilgisayar.
  final List<BalanceTask>? tasks;
  final bool _limited;

  /// Yönetici Modu'nu Windows parolasıyla açabilen hesap.
  bool get canAdmin => admin && (!limited && !hasProfile || shared);

  Iterable<BalanceRule> get allRules => [?hours, ...rules];
  bool get limited =>
      _limited ||
      rules.isNotEmpty ||
      hours != null ||
      (breaks?.force ?? false) ||
      (homework?.windows.isNotEmpty ?? false) ||
      (gate?.mode ?? BalanceGateMode.open) != BalanceGateMode.open ||
      (gate?.blocked.isNotEmpty ?? false);

  /// Günün hangi saat diliminde döndüğü; yalnız sınırı olan hesapta.
  final String? zone;

  /// Bilgisayarın saati geri alınmış; sayılan gün ilerlemeyi bekliyor.
  final bool clockBehind;

  String get shortName => name.split(r'\').last;

  /// Bilgisayarın tamamına konan sınır.
  BalanceRule? get limit => rules.where((r) => r.app == null).firstOrNull;
  Iterable<BalanceRule> get appRules => rules.where((r) => r.app != null);

  static BalanceAccount? fromJson(Object? a) => switch (a) {
    {'sid': final String sid, 'name': final String name} => BalanceAccount(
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
      hours: BalanceRule.fromJson(a['hours']),
      exempt: [
        if (a['exempt'] case final List<Object?> list)
          for (final x in list) ?BalanceApp.fromJson(x),
      ],
      now: BalanceNow.fromJson(a['now']),
      shared: a['shared'] == true,
      child: BalanceChild.values.where((c) => c.name == a['child']).firstOrNull,
      kid: a['kid'] == true,
      age: a['age'] is String ? a['age'] as String : '',
      profile: a['profile'] is String ? a['profile'] as String : null,
      private: a['private'] == true,
      paused: a['paused'] == true,
      gate: BalanceGate.fromJson(a['gate']),
      homework: BalanceHomework.fromJson(a['homework']),
      breaks: BalanceBreaks.fromJson(a['breaks']),
      tasks: BalanceTask.listFrom(a['tasks']),
      limited: a['limited'] == true,
    ),
    _ => null,
  };
}

/// Ebeveyn parolasının durumu (5.6.1, ADR-0070).
class BalanceParent {
  const BalanceParent({
    this.set = false,
    this.account,
    this.resetRemote = false,
  });
  final bool set;

  /// Parola konmamışken kararan ekranı açan Windows hesabı; henüz seçilmediyse null.
  final String? account;

  /// Unutulan parola yalnız eşleşmiş telefondan sıfırlanır.
  final bool resetRemote;

  static BalanceParent? fromJson(Object? json) => json is! Map
      ? null
      : BalanceParent(
          set: json['set'] == true,
          account: switch (json['account']) {
            final String s when s.isNotEmpty => s,
            _ => null,
          },
          resetRemote: json['resetRemote'] == true,
        );
}

/// Sınırın aşılabileceği bir yol (5.6.6, ADR-0075); [kind]: `admin`, `uac` ya da `unlimited`.
class BalanceDoor {
  const BalanceDoor(this.kind, [this.account]);
  final String kind;
  final String? account;
}

/// Bilgisayardaki hesaplar ve hepsine ortak ebeveyn parolası.
/// Haftalık özetin bir günü (5.6.12).
class BalanceDay {
  const BalanceDay({
    required this.day,
    this.used = Duration.zero,
    this.extra = Duration.zero,
    this.off = Duration.zero,
  });
  final DateTime day;
  final Duration used;

  /// O gün verilen ek süreler.
  final Duration extra;

  /// Hizmet kapalıydı: kullanım eksik olabilir.
  final Duration off;

  static BalanceDay? fromJson(Object? json) => switch (json) {
    {'day': final String day} when DateTime.tryParse(day) != null => BalanceDay(
      day: DateTime.parse(day),
      used: _seconds(json['usedSeconds']),
      extra: _seconds(json['extraSeconds']),
      off: _seconds(json['offSeconds']),
    ),
    _ => null,
  };
}

/// Yedi günün özeti (5.6.12, ADR-0081).
class BalanceWeek {
  const BalanceWeek({
    required this.days,
    this.apps = const [],
    this.categories = const {},
    this.previous = Duration.zero,
    this.weeksBack = 0,
  });
  final List<BalanceDay> days;

  /// En çok kullanılanlar, çoktan aza.
  final List<BalanceApp> apps;
  final Map<BalanceCategory, Duration> categories;

  /// Önceki yedi günün toplamı.
  final Duration previous;

  /// Geriye bakılabilen hafta.
  final int weeksBack;

  Duration _sum(Duration Function(BalanceDay d) f) =>
      days.fold(Duration.zero, (s, d) => s + f(d));
  Duration get total => _sum((d) => d.used);
  Duration get extra => _sum((d) => d.extra);
  Duration get off => _sum((d) => d.off);

  factory BalanceWeek.fromResult(Object? json) {
    final m = asObject(json, 'balance.week');
    return BalanceWeek(
      days: [
        if (m['days'] case final List<Object?> l)
          for (final d in l) ?BalanceDay.fromJson(d),
      ],
      apps: [
        if (m['apps'] case final List<Object?> l)
          for (final a in l) ?BalanceApp.fromJson(a),
      ],
      categories: {
        if (m['categories'] case final Map<Object?, Object?> c)
          for (final e in c.entries)
            ?BalanceCategory.of(e.key): _seconds(e.value),
      },
      previous: _seconds(m['previousSeconds']),
      weeksBack: m['weeksBack'] is int ? m['weeksBack'] as int : 0,
    );
  }
}

class BalanceList extends UnmodifiableListView<BalanceAccount> {
  BalanceList(
    super.accounts, {
    this.parent,
    this.holidays,
    this.doors,
    this.quickKey,
    this.categorized,
    this.hasWeek = false,
  });

  /// Bilgisayar haftalık özet verebiliyor (5.6.12).
  final bool hasWeek;

  /// Kategorisi elle seçilen uygulamalar; kategorisi null olan: hiçbiri. null: 5.6.10 öncesi
  /// bilgisayar, kategori yok.
  final List<BalanceApp>? categorized;

  /// Bu kumandanın hızlı işlem anahtarı bilgisayarda kayıtlı (5.6.7); null: hızlı işlem yok.
  final bool? quickKey;

  /// Sınırın aşılabileceği açık kapılar; null: 5.6.6 öncesi bilgisayar ya da Yönetici Modu kapalı.
  final List<BalanceDoor>? doors;

  /// Bütün hesaplara ortak tatiller; null: 5.6.3 öncesi bilgisayar, günlere ayrı süre de konmaz.
  final List<BalanceHoliday>? holidays;

  /// Çocuk profilleri; null: 5.6.4 öncesi bilgisayar.
  List<BalanceAccount>? get kids => any((a) => a.profile != null)
      ? [
          for (final a in this)
            if (a.kid) a,
        ]
      : null;

  /// null: 5.6.1 öncesi bilgisayar; ortak hesap ve ebeveyn parolası yoktur.
  final BalanceParent? parent;

  factory BalanceList.fromResult(Object? json) {
    final m = asObject(json, 'balance.get');
    return BalanceList(
      [
        if (m['accounts'] case final List<Object?> list)
          for (final a in list) ?BalanceAccount.fromJson(a),
      ],
      parent: BalanceParent.fromJson(m['parent']),
      quickKey: switch (m['quick']) {
        final Map<Object?, Object?> q => q['key'] == true,
        _ => null,
      },
      hasWeek: m['week'] == true,
      categorized: switch (m['categories']) {
        final List<Object?> l => [for (final x in l) ?BalanceApp.fromJson(x)],
        _ => null,
      },
      doors: switch (m['doors']) {
        final List<Object?> l => [
          for (final d in l)
            if (d case {'kind': final String kind})
              BalanceDoor(
                kind,
                d['account'] is String ? d['account'] as String : null,
              ),
        ],
        _ => null,
      },
      holidays: switch (m['holidays']) {
        final List<Object?> l => [
          for (final h in l) ?BalanceHoliday.fromJson(h),
        ],
        _ => null,
      },
    );
  }
}

/// Telefondan hızlı işlem (5.6.7, ADR-0076).
class BalanceQuick {
  const BalanceQuick._(this.op, this.sid, this.minutes);
  const BalanceQuick.pause(String sid, bool on)
    : this._(on ? 'pause' : 'resume', sid, 0);

  /// Bilgisayarın süresine [minutes] (15, 30, 60) ekler; kapalıysa kullanım saatine de.
  const BalanceQuick.give(String sid, int minutes)
    : this._('give', sid, minutes);
  final String op, sid;
  final int minutes;

  /// Telefonun imzaladığı metin; protokoldekiyle birebir aynı olmalıdır.
  String signedText(String deviceId, String nonce) =>
      'rc-balance-quick\n$deviceId\n$nonce\n$op\n$sid\n0\n$minutes';
}

/// Dijital denge (§5.23, ADR-0068); karşı bilgisayarda ve bu bilgisayarda aynıdır. Okumak
/// dışındakiler Yönetici Modu ister. Her işlem güncel listeyi döner.
abstract interface class BalanceApi {
  Future<BalanceList> get();

  /// Sınır konabilecek yüklü uygulamalar.
  Future<AppList> apps();

  /// [app] null: bilgisayarın tamamı. [offDays] sınırın uygulanmadığı günler, [dayMinutes]
  /// günlerin kendi süresi (7 sayı, 0: [minutes]); null: değişmez.
  Future<BalanceList> save(
    String sid, {
    String? app,
    required int minutes,
    required BalanceAction action,
    List<int>? offDays,
    List<int>? dayMinutes,
  });

  /// Tatilleri değiştirir.
  Future<BalanceList> holidays(List<BalanceHoliday> list);

  /// Bilgisayarın kullanım saatlerini koyar ya da değiştirir; [remove] ile kalkar.
  Future<BalanceList> hours(
    String sid,
    List<BalanceWindow> windows,
    BalanceAction action,
  );

  /// Uygulamayı sınıra sayılmayanlara ekler ya da çıkarır.
  Future<BalanceList> exempt(String sid, String app, bool on);

  /// Listede olmayan uygulamaların durumunu seçer.
  Future<BalanceList> gate(String sid, BalanceGateMode mode);

  /// Görevi ekler (id 0) ya da değiştirir.
  Future<BalanceList> taskSave(String sid, BalanceTask task);
  Future<BalanceList> taskRemove(String sid, int id);

  /// "Bitirdim": yalnız bilgisayarın başındaki hesap için.
  Future<BalanceList> taskDone(int id);

  /// Görevi onaylar (süre eklenir) ya da reddeder.
  Future<BalanceList> taskAnswer(String sid, int id, {required bool allow});

  /// Mola ayarını değiştirir.
  Future<BalanceList> breaks(String sid, BalanceBreaks value);

  /// Hesabın [back] hafta önceki yedi günü; 0: bugün biten.
  Future<BalanceWeek> week(String sid, int back);

  /// Ödev saatlerini değiştirir; boş liste kaldırır.
  Future<BalanceList> homework(String sid, List<BalanceWindow> windows);

  /// Ödev saatini yalnız bugün için kapatır ya da yeniden açar.
  Future<BalanceList> homeworkSkip(String sid, bool on);

  /// Uygulamanın kategorisini bütün hesaplar için seçer. [category] null ise [auto] seçimi
  /// siler, değilse kategorisiz yapar.
  Future<BalanceList> category(
    String app,
    BalanceCategory? category, {
    bool auto = false,
  });

  /// Uygulama izni isteğini yanıtlar; uygulama izinlilere ya da engellilere girer.
  Future<BalanceList> appAnswer(String sid, int request, {required bool allow});

  /// Uygulamayı izinlilere ya da engellilere koyar; null listeden çıkarır.
  Future<BalanceList> gateApp(String sid, String app, BalanceAppRule? rule);
  Future<BalanceList> remove(String sid, int id);

  /// Kuralı bugünlük durdurur ya da yeniden başlatır.
  Future<BalanceList> skip(String sid, int id, bool on);

  /// Saat düzeltildikten sonra sayılan günü ve saat dilimini bilgisayarınkine getirir.
  Future<BalanceList> align(String sid);

  /// Ekrandaki kişi [id] sınırı için ek süre ister; yalnız bilgisayarın kendisinden.
  Future<BalanceList> ask(int id);

  /// İsteği yanıtlar; [minutes] 0 reddeder. İkinci yanıt `answered` hatası alır.
  Future<BalanceList> answer(
    String sid,
    int id, {
    required int request,
    required int minutes,
  });

  /// Hesabı ortak yapar ya da ayırır. Açarken [password] bir kez doğrulanır: ebeveyn parolası,
  /// konmamışsa [account] Windows yönetici hesabınınki.
  Future<BalanceList> share(
    String sid,
    bool on, {
    String? account,
    String? password,
  });

  /// Ortak hesapta süre yalnız çocuk kullanırken işlesin.
  Future<BalanceList> childOnly(String sid, bool on);

  /// "Şimdi çocuk kullanıyor". Açmak Yönetici Modu istemez; [kid] kullanan çocuktur, null: son
  /// seçilen. Açıkken başka çocuğa geçmek Yönetici Modu ister.
  Future<BalanceList> child(String sid, bool on, {String? kid});

  /// Çocuk profili ekler ([sid] null) ya da adını ve yaşını değiştirir.
  Future<BalanceList> kid(String? sid, String name, String age);

  /// Profili, sınırlarını ve kullanım kaydını siler.
  Future<BalanceList> removeKid(String sid);

  /// Windows hesabını çocuğa bağlar; boş [kid] ayırır.
  Future<BalanceList> profile(String sid, String kid);

  /// Ebeveyn parolasını koyar, değiştirir, boş [password] ile kaldırır; null: değişmez. Yönetici
  /// Modu istemez: kanıt [current] ya da [account] ile [windowsPassword].
  Future<BalanceList> password({
    String? password,
    String? current,
    String? account,
    String? windowsPassword,
    bool? resetRemote,
  });

  /// İmzaya girecek, bir kez kullanılan sayı.
  Future<String> quickNonce();

  /// Kumandanın onay anahtarını (base64 SPKI) koyar; boş metin kaldırır. Yönetici Modu ister.
  Future<BalanceList> quickKey(String key);

  /// Hızlı işlem; açık Yönetici Modu yetmez. Kanıt [signature] ya da [password]: ebeveyn
  /// parolası, konmamışsa [account] hesabının Windows parolası.
  Future<BalanceList> quick(
    BalanceQuick q, {
    String? signature,
    String? account,
    String? password,
  });

  /// Bir şey değişti; [get] ile okunur.
  Stream<void> get changes;
}

class BalanceClient implements BalanceApi {
  BalanceClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  Future<BalanceList> _call(
    String method, [
    Map<String, Object?> params = const {},
    Duration timeout = const Duration(seconds: 15),
  ]) async => BalanceList.fromResult(await _request(method, params, timeout));

  @override
  Future<BalanceList> get() => _call('balance.get');
  @override
  Future<AppList> apps() async => AppList.fromJson(
    await _request(
      'balance.apps',
      const <String, Object?>{},
      const Duration(seconds: 15),
    ),
  );
  @override
  Future<BalanceList> save(
    String sid, {
    String? app,
    required int minutes,
    required BalanceAction action,
    List<int>? offDays,
    List<int>? dayMinutes,
  }) => _call('balance.save', {
    'sid': sid,
    'app': ?app,
    'minutes': minutes,
    'action': action.name,
    'offDays': ?offDays,
    'dayMinutes': ?dayMinutes,
  });
  @override
  Future<BalanceList> holidays(List<BalanceHoliday> list) =>
      _call('balance.holidays', {
        'holidays': [for (final h in list) h.toJson()],
      });
  @override
  Future<BalanceList> hours(
    String sid,
    List<BalanceWindow> windows,
    BalanceAction action,
  ) => _call('balance.hours', {
    'sid': sid,
    'windows': [for (final w in windows) w.toJson()],
    'action': action.name,
  });
  @override
  Future<BalanceList> exempt(String sid, String app, bool on) =>
      _call('balance.exempt', {'sid': sid, 'app': app, 'exempt': on});
  @override
  Future<BalanceList> gate(String sid, BalanceGateMode mode) => _call(
    'balance.gate',
    {'sid': sid, 'mode': mode.name},
    const Duration(seconds: 30), // uygulama listesi okunur
  );
  @override
  Future<BalanceList> taskSave(String sid, BalanceTask task) =>
      _call('balance.taskSave', {
        'sid': sid,
        if (task.id != 0) 'id': task.id,
        'name': task.name,
        'minutes': task.minutes,
        'daily': task.daily,
        'app': ?task.app,
      });
  @override
  Future<BalanceList> taskRemove(String sid, int id) =>
      _call('balance.taskRemove', {'sid': sid, 'id': id});
  @override
  Future<BalanceList> taskDone(int id) => _call('balance.taskDone', {'id': id});
  @override
  Future<BalanceList> taskAnswer(String sid, int id, {required bool allow}) =>
      _call('balance.taskAnswer', {'sid': sid, 'id': id, 'allow': allow});
  @override
  Future<BalanceList> breaks(String sid, BalanceBreaks value) =>
      _call('balance.breaks', {'sid': sid, 'breaks': value.toJson()});
  @override
  Future<BalanceWeek> week(String sid, int back) async =>
      BalanceWeek.fromResult(
        await _request('balance.week', {
          'sid': sid,
          'back': back,
        }, const Duration(seconds: 15)),
      );
  @override
  Future<BalanceList> homework(String sid, List<BalanceWindow> windows) =>
      _call('balance.homework', {
        'sid': sid,
        'windows': [for (final w in windows) w.toJson()],
      });
  @override
  Future<BalanceList> homeworkSkip(String sid, bool on) =>
      _call('balance.homework', {'sid': sid, 'skip': on});
  @override
  Future<BalanceList> category(
    String app,
    BalanceCategory? category, {
    bool auto = false,
  }) => _call('balance.category', {
    'app': app,
    'category': category?.name ?? (auto ? '' : 'none'),
  });
  @override
  Future<BalanceList> appAnswer(
    String sid,
    int request, {
    required bool allow,
  }) => _call('balance.appAnswer', {
    'sid': sid,
    'request': request,
    'allow': allow,
  });
  @override
  Future<BalanceList> gateApp(String sid, String app, BalanceAppRule? rule) =>
      _call('balance.gateApp', {
        'sid': sid,
        'app': app,
        'rule': rule?.name ?? '',
      });
  @override
  Future<BalanceList> remove(String sid, int id) =>
      _call('balance.remove', {'sid': sid, 'id': id});
  @override
  Future<BalanceList> skip(String sid, int id, bool on) =>
      _call('balance.skip', {'sid': sid, 'id': id, 'skip': on});
  @override
  Future<BalanceList> align(String sid) => _call('balance.align', {'sid': sid});
  @override
  Future<BalanceList> ask(int id) => _call('balance.ask', {'id': id});
  @override
  Future<BalanceList> answer(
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
  Future<BalanceList> share(
    String sid,
    bool on, {
    String? account,
    String? password,
  }) => _call('balance.share', {
    'sid': sid,
    'shared': on,
    'account': ?account,
    'password': ?password,
  });
  @override
  Future<BalanceList> childOnly(String sid, bool on) =>
      _call('balance.childOnly', {'sid': sid, 'on': on});
  @override
  Future<BalanceList> child(String sid, bool on, {String? kid}) => _call(
    on ? 'balance.childOn' : 'balance.childOff',
    {'sid': sid, 'profile': ?kid},
  );
  @override
  Future<BalanceList> kid(String? sid, String name, String age) =>
      _call('balance.kidSave', {'sid': ?sid, 'name': name, 'age': age});
  @override
  Future<BalanceList> removeKid(String sid) =>
      _call('balance.kidRemove', {'sid': sid});
  @override
  Future<BalanceList> profile(String sid, String kid) =>
      _call('balance.profile', {'sid': sid, 'profile': kid});
  @override
  Future<BalanceList> password({
    String? password,
    String? current,
    String? account,
    String? windowsPassword,
    bool? resetRemote,
  }) => _call('balance.password', {
    'password': ?password,
    'current': ?current,
    'account': ?account,
    'windowsPassword': ?windowsPassword,
    'resetRemote': ?resetRemote,
  });
  @override
  Future<String> quickNonce() async =>
      asObject(
            await _request(
              'balance.quickNonce',
              const <String, Object?>{},
              const Duration(seconds: 15),
            ),
            'balance.quickNonce',
          )['nonce']!
          as String;
  @override
  Future<BalanceList> quickKey(String key) =>
      _call('balance.quickKey', {'key': key});
  @override
  Future<BalanceList> quick(
    BalanceQuick q, {
    String? signature,
    String? account,
    String? password,
  }) => _call('balance.quick', {
    'op': q.op,
    'sid': q.sid,
    if (q.minutes > 0) 'minutes': q.minutes,
    'signature': ?signature,
    'account': ?account,
    'password': ?password,
  });
  @override
  Stream<void> get changes =>
      _events.where((e) => e.event == 'balance.changed').map((_) {});
}
