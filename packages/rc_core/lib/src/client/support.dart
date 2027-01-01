import '../protocol/message.dart';
import 'elevation.dart';
import 'errors.dart';
import 'pc_models.dart';

/// Görüşmede açılabilen ortamlar (ADR-0067, protocol/README.md §5.22). Adları protokoldeki
/// adlarıdır.
enum SupportMedium {
  /// Bilgisayarın mikrofonu ("Ses al").
  pcMic,

  /// Yöneticinin sesi; bilgisayarda çalınır ("Ses gönder").
  adminMic,

  /// Bilgisayarın kamerası ("Görüntü al").
  pcCam,

  /// Yöneticinin kamerası; bilgisayarda gösterilir ("Görüntü gönder").
  adminCam;

  bool get video => this == pcCam || this == adminCam;

  static Set<SupportMedium> parse(Object? list) => {
    if (list case final List<Object?> names)
      for (final m in values)
        if (names.contains(m.name)) m,
  };
}

enum SupportState {
  /// Bilgisayarda kabul bekleniyor.
  asking,

  /// Kabul edildi; gösterge ve masaüstü uygulaması açılıyor.
  opening,
  connecting,
  active,
}

/// Görüşmenin bitiş nedeni. Tanınmayan neden [error] sayılır.
enum SupportEnd {
  rejected,
  timeout,
  locked,
  userEnded('user_ended'),
  adminEnded('admin_ended'),
  indicatorFailed('indicator_failed'),
  indicatorLost('indicator_lost'),
  noApp('no_app'),
  appClosed('app_closed'),
  mediaFailed('media_failed'),
  connectFailed('connect_failed'),
  connection,
  adminRequired('admin_required'),
  stopped,
  error;

  const SupportEnd([this._wire]);
  final String? _wire;
  String get wire => _wire ?? name;

  static SupportEnd parse(Object? s) =>
      values.firstWhere((r) => r.wire == s, orElse: () => error);
}

sealed class SupportEvent {
  const SupportEvent(this.callId);
  final String callId;
}

final class SupportStateChanged extends SupportEvent {
  const SupportStateChanged(
    super.callId,
    this.state,
    this.media, {
    this.startsIn,
  });
  final SupportState state;
  final Set<SupportMedium> media;

  /// Sorulmadan başlıyor: ortamların açılmasına kalan saniye (ADR-0116).
  final int? startsIn;
}

/// Açık ortamlar değişti.
final class SupportMediaChanged extends SupportEvent {
  const SupportMediaChanged(
    super.callId,
    this.media, {
    this.failed,
    this.added = const {},
  });
  final Set<SupportMedium> media;

  /// Bilgisayarda yeni kabul edilenler.
  final Set<SupportMedium> added;

  /// Açılamadığı için kapanan ortam.
  final SupportMedium? failed;
}

/// Eklenmek istenen ortamların hiçbiri kabul edilmedi; görüşme sürer.
final class SupportAddDeclined extends SupportEvent {
  const SupportAddDeclined(super.callId, this.media, this.reason);
  final Set<SupportMedium> media;
  final SupportEnd reason;
}

/// Bilgisayarın teklifi (kumandaya) ya da kumandanın cevabı (bilgisayara).
final class SupportSdp extends SupportEvent {
  const SupportSdp(super.callId, this.sdp);
  final String sdp;
}

final class SupportEnded extends SupportEvent {
  const SupportEnded(super.callId, this.reason);
  final SupportEnd reason;
}

/// Masaüstü uygulamasının biletle katıldığı görüşme.
class SupportJoined {
  const SupportJoined({
    required this.callId,
    required this.name,
    required this.media,
  });
  final String callId;

  /// Yöneticinin cihazı.
  final String name;

  /// Kabul edilen ortamlar; başkası açılmaz.
  final Set<SupportMedium> media;
}

/// Görüşmenin iki ucunun da kullandığı işlemler.
abstract interface class SupportApi {
  Stream<SupportEvent> get events;

  /// Kapatılan ortam görüşme içinde kendiliğinden açılmaz; sonuncusu görüşmeyi bitirir.
  /// [failed]: açılamadığı için kapanıyor.
  Future<void> close(
    String callId,
    SupportMedium medium, {
    bool failed = false,
  });
}

/// Kumanda: görüşmeyi ister. Bilgisayarda kabul sorulur; Yönetici Modu açıksa ve bilgisayar izin
/// veriyorsa sorulmadan başlar (ADR-0116).
abstract interface class SupportAdminApi implements SupportApi {
  Future<String> request(Set<SupportMedium> media);

  /// Süren görüşmeye ortam ekler; sonucu olayla gelir. Bilgisayarda sorulur ve null döner ya da
  /// sorulmadan, dönen saniye kadar sonra açılır (ADR-0116).
  Future<int?> add(String callId, Set<SupportMedium> media);
  Future<void> answer(String callId, String sdp);
  Future<void> end(String callId);
}

/// Masaüstü uygulaması: servisin verdiği biletle katılır.
abstract interface class SupportPcApi implements SupportApi {
  Future<SupportJoined> join(String ticket);
  Future<void> offer(String callId, String sdp);
  Future<void> connected(String callId);

  /// [reason] yalnız uygulamanın kendi hatasında verilir.
  Future<void> end(String callId, {SupportEnd? reason});

  /// Bütün ortamlar kapandı; servis göstergeyi bundan sonra kaldırır.
  Future<void> left(String callId);
}

class SupportClient implements SupportAdminApi, SupportPcApi {
  SupportClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  static const _timeout = Duration(seconds: 10);

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> params,
  ) async => asObject(await _request(method, params, _timeout), method);

  @override
  Stream<SupportEvent> get events => _events.expand((e) {
    final d = e.data;
    final id = d['callId'];
    if (id is! String) return const [];
    return [
      ?switch (e.event) {
        'support.state' => switch (SupportState.values
            .asNameMap()[d['state']]) {
          final s? => SupportStateChanged(
            id,
            s,
            SupportMedium.parse(d['media']),
            startsIn: switch (d['seconds']) {
              final int n when n > 0 => n,
              _ => null,
            },
          ),
          null => null,
        },
        'support.media' => SupportMediaChanged(
          id,
          SupportMedium.parse(d['media']),
          failed: SupportMedium.values.asNameMap()[d['failed']],
          added: SupportMedium.parse(d['added']),
        ),
        'support.addDeclined' => SupportAddDeclined(
          id,
          SupportMedium.parse(d['media']),
          SupportEnd.parse(d['reason']),
        ),
        'support.offer' || 'support.answer' => switch (d['sdp']) {
          final String sdp => SupportSdp(id, sdp),
          _ => null,
        },
        'support.ended' => SupportEnded(id, SupportEnd.parse(d['reason'])),
        _ => null,
      },
    ];
  });

  @override
  Future<String> request(Set<SupportMedium> media) async =>
      switch ((await _call('support.request', {
        'media': [for (final m in media) m.name],
      }))['callId']) {
        final String id => id,
        _ => throw const RcProtocolMismatchException('support.request'),
      };

  @override
  Future<int?> add(String callId, Set<SupportMedium> media) async =>
      switch ((await _call('support.add', {
        'callId': callId,
        'media': [for (final m in media) m.name],
      }))['seconds']) {
        final int n when n > 0 => n,
        _ => null,
      };

  @override
  Future<SupportJoined> join(String ticket) async =>
      switch (await _call('support.join', {'ticket': ticket})) {
        {'callId': final String id, 'name': final String name} && final r =>
          SupportJoined(
            callId: id,
            name: name,
            media: SupportMedium.parse(r['media']),
          ),
        _ => throw const RcProtocolMismatchException('support.join'),
      };

  @override
  Future<void> offer(String callId, String sdp) =>
      _call('support.offer', {'callId': callId, 'sdp': sdp});
  @override
  Future<void> answer(String callId, String sdp) =>
      _call('support.answer', {'callId': callId, 'sdp': sdp});
  @override
  Future<void> connected(String callId) =>
      _call('support.connected', {'callId': callId});
  @override
  Future<void> close(
    String callId,
    SupportMedium medium, {
    bool failed = false,
  }) => _call('support.close', {
    'callId': callId,
    'medium': medium.name,
    if (failed) 'failed': true,
  });
  @override
  Future<void> end(String callId, {SupportEnd? reason}) =>
      _call('support.end', {'callId': callId, 'reason': ?reason?.wire});
  @override
  Future<void> left(String callId) => _call('support.left', {'callId': callId});
}
