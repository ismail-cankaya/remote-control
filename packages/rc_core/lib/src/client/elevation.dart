import '../protocol/message.dart';
import 'pc_models.dart';
import 'screen_models.dart';

/// Yönetici Modu'nun durumu (`elevation.status`, §5.18).
class ElevationStatus {
  const ElevationStatus({
    required this.active,
    this.method = ElevationMethod.password,
    this.idle = Duration.zero,
    this.remaining = Duration.zero,
    this.reason,
    this.strict = false,
    this.accountRequired = false,
    this.parentPassword = false,
    this.notice,
    this.lockedBy,
    this.permit = false,
    this.key,
  });
  final bool active;
  final ElevationMethod method;

  /// Bu kadar süre işlem yapılmazsa biter.
  final Duration idle;
  final Duration remaining;

  /// Yalnız `elevation.changed` olayında: değişikliğin nedeni.
  final String? reason;

  /// Sıkı mod: uzaktan her işlem Yönetici Modu ister (ADR-0065).
  final bool strict;

  /// Bilgisayarda süre sınırı var: bir Windows yönetici hesabının adı ve parolası gerekir;
  /// kendi parolası ve bilgisayardaki onay yetmez (ADR-0068).
  final bool accountRequired;

  /// [accountRequired] iken hesap adı olmadan ebeveyn parolası da geçer (ADR-0070).
  final bool parentPassword;

  /// [accountRequired] iken nedeni; 6.6.2 öncesi bilgisayarda ve açıkken null.
  final LimitNotice? notice;

  /// Ayarları kilitleyen cihaz (ADR-0105); o zaman yalnız ebeveyn parolası geçer. Yoksa null.
  final String? lockedBy;

  /// Kilidi yöneten süreli izin verdi: Yönetici Modu parolasız açılır (ADR-0107).
  final bool permit;

  /// Bu telefonun onay anahtarı parolanın yerine geçiyor (ADR-0114). null: bilgisayar 7.6.0 öncesi.
  final bool? key;

  ElevationStatus withRemaining(Duration d) => ElevationStatus(
    active: active,
    method: method,
    idle: idle,
    remaining: d,
    reason: reason,
    strict: strict,
    accountRequired: accountRequired,
    parentPassword: parentPassword,
    notice: notice,
    lockedBy: lockedBy,
    permit: permit,
    key: key,
  );

  factory ElevationStatus.fromJson(Object? json) {
    final m = asObject(json, 'elevation.status');
    Duration s(Object? v) =>
        v is int && v > 0 ? Duration(seconds: v) : Duration.zero;
    return ElevationStatus(
      active: m['active'] == true,
      method: ElevationMethod.parse(m['method']),
      strict: m['strict'] == true,
      accountRequired: m['accountRequired'] == true,
      parentPassword: m['parentPassword'] == true,
      notice: LimitNotice.fromJson(m),
      lockedBy: switch (m['lockedBy']) {
        final String s => s,
        _ => null,
      },
      permit: m['permit'] == true,
      key: switch (m['key']) {
        final bool k => k,
        _ => null,
      },
      idle: s(m['idleSeconds']),
      remaining: s(m['remainingSeconds']),
      reason: switch (m['reason']) {
        final String r => r,
        _ => null,
      },
    );
  }
}

/// Yönetici hesabı neden isteniyor: kimin süre sınırı var, kim onaylayabilir.
class LimitNotice {
  const LimitNotice({
    this.user = '',
    this.userLimited = false,
    this.limited = const [],
    this.admins = const [],
  });

  /// Bilgisayarın ekranındaki hesap; kimse yoksa boş.
  final String user;

  /// Sınır [user] hesabında da var.
  final bool userLimited;

  /// Sınırı olan hesaplar.
  final List<String> limited;

  /// Onaylayabilecek Windows yöneticileri.
  final List<String> admins;

  static LimitNotice? fromJson(Map<String, Object?> m) {
    List<String> names(Object? v) => [
      if (v is List)
        for (final x in v)
          if (x is String && x.isNotEmpty) x,
    ];
    final limited = names(m['limitedAccounts']);
    final admins = names(m['adminAccounts']);
    if (limited.isEmpty && admins.isEmpty) return null;
    return LimitNotice(
      user: switch (m['user']) {
        final String u => u,
        _ => '',
      },
      userLimited: m['userLimited'] == true,
      limited: limited,
      admins: admins,
    );
  }
}

/// Yönetici Modu işlemleri; karşı cihazda ve bu bilgisayarda aynıdır.
abstract interface class ElevationApi {
  Future<ElevationStatus> status();

  /// [password] null: bilgisayarda onay sorulur (60 sn). [account]: Windows yönetici hesabı,
  /// yalnız [ElevationStatus.accountRequired] iken; null ise [password] ebeveyn parolasıdır.
  Future<ElevationStatus> begin({String? password, String? account});

  /// Kullanıcı bir şey yaptı: süre baştan başlar.
  Future<ElevationStatus> touch();
  Future<ElevationStatus> end();
  Stream<ElevationStatus> get changes;
}

/// Yönetici Modu'nu telefonun parmak iziyle açma (ADR-0114); yalnız uzaktaki bilgisayarda.
abstract interface class ElevationKeyApi implements ElevationApi {
  /// Bir kez geçerli sayı; 2 dakika yaşar.
  Future<String> nonce();

  /// [signature]: [elevationSignText]'in imzası, [task] onaylanan iş.
  Future<ElevationStatus> beginSigned(String signature, String task);

  /// Telefonun açık anahtarını ([key], base64 SPKI) parolayla tanıtır; boş [key] kaldırır.
  Future<ElevationStatus> setKey(
    String key, {
    String? password,
    String? account,
  });
}

/// Telefonun imzaladığı metin.
String elevationSignText(String deviceId, String nonce, String task) =>
    'rc-elevation\n$deviceId\n$nonce\n$task';

typedef RcRequestFn = Future<Object?> Function(
  String method,
  Map<String, Object?> params,
  Duration timeout,
);

/// [ElevationApi]'nin kanal üzerindeki uygulaması.
class ElevationClient implements ElevationKeyApi {
  ElevationClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  static const _timeout = Duration(seconds: 10);

  /// Bilgisayardaki soru 60 sn açık kalır.
  static const _promptTimeout = Duration(seconds: 70);

  Future<ElevationStatus> _call(
    String method, [
    Map<String, Object?> params = const {},
    Duration timeout = _timeout,
  ]) async => ElevationStatus.fromJson(await _request(method, params, timeout));

  @override
  Future<ElevationStatus> status() => _call('elevation.status');
  @override
  Future<ElevationStatus> begin({String? password, String? account}) => _call(
    'elevation.begin',
    {'account': ?account, 'password': ?password},
    _promptTimeout,
  );
  @override
  Future<String> nonce() async {
    final m = asObject(
      await _request('elevation.nonce', const {}, _timeout),
      'elevation.nonce',
    );
    return switch (m['nonce']) {
      final String s when s.isNotEmpty => s,
      _ => throw const FormatException('elevation.nonce'),
    };
  }

  @override
  Future<ElevationStatus> beginSigned(String signature, String task) =>
      _call('elevation.begin', {'signature': signature, 'task': task});
  @override
  Future<ElevationStatus> setKey(
    String key, {
    String? password,
    String? account,
  }) => _call('elevation.key', {
    'key': key,
    'account': ?account,
    'password': ?password,
  });
  @override
  Future<ElevationStatus> touch() => _call('elevation.touch');
  @override
  Future<ElevationStatus> end() => _call('elevation.end');
  @override
  Stream<ElevationStatus> get changes => _events
      .where((e) => e.event == 'elevation.changed')
      .map((e) => ElevationStatus.fromJson(e.data));
}
