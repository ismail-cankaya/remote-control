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

  ElevationStatus withRemaining(Duration d) => ElevationStatus(
    active: active,
    method: method,
    idle: idle,
    remaining: d,
    reason: reason,
    strict: strict,
  );

  factory ElevationStatus.fromJson(Object? json) {
    final m = asObject(json, 'elevation.status');
    Duration s(Object? v) =>
        v is int && v > 0 ? Duration(seconds: v) : Duration.zero;
    return ElevationStatus(
      active: m['active'] == true,
      method: ElevationMethod.parse(m['method']),
      strict: m['strict'] == true,
      idle: s(m['idleSeconds']),
      remaining: s(m['remainingSeconds']),
      reason: switch (m['reason']) {
        final String r => r,
        _ => null,
      },
    );
  }
}

/// Yönetici Modu işlemleri; karşı cihazda ve bu bilgisayarda aynıdır.
abstract interface class ElevationApi {
  Future<ElevationStatus> status();

  /// [password] null: bilgisayarda onay sorulur (60 sn).
  Future<ElevationStatus> begin({String? password});

  /// Kullanıcı bir şey yaptı: süre baştan başlar.
  Future<ElevationStatus> touch();
  Future<ElevationStatus> end();
  Stream<ElevationStatus> get changes;
}

typedef RcRequestFn = Future<Object?> Function(
  String method,
  Map<String, Object?> params,
  Duration timeout,
);

/// [ElevationApi]'nin kanal üzerindeki uygulaması.
class ElevationClient implements ElevationApi {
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
  Future<ElevationStatus> begin({String? password}) =>
      _call('elevation.begin', {'password': ?password}, _promptTimeout);
  @override
  Future<ElevationStatus> touch() => _call('elevation.touch');
  @override
  Future<ElevationStatus> end() => _call('elevation.end');
  @override
  Stream<ElevationStatus> get changes => _events
      .where((e) => e.event == 'elevation.changed')
      .map((e) => ElevationStatus.fromJson(e.data));
}
