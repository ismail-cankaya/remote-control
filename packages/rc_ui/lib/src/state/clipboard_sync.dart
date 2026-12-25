import 'dart:async';

import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, WidgetsBinding, immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import 'agent_session.dart';
import 'app_prefs.dart';
import 'desktop_tray.dart';
import 'local_clipboard.dart';
import 'panel_providers.dart';
import 'providers.dart';
import 'reconnect.dart';

/// Bağlantı kurulunca bundan eski kopyalamalar aktarılmaz: dünden kalan metin karşı panoyu ezmez.
const kClipboardFresh = Duration(minutes: 5);

/// Pano başka programda açıkken yeniden deneme aralığı.
const kClipboardRetry = Duration(milliseconds: 400);

/// Son aktarımın sonucu; metin tutulmaz.
enum ClipboardOutcome {
  sent,
  received,
  sensitive,
  tooLarge,
  imageTooLarge,
  failed,
}

@immutable
class ClipboardSyncStatus {
  const ClipboardSyncStatus(this.outcome, this.at);
  final ClipboardOutcome outcome;
  final DateTime at;
}

/// Cihazdaki son aktarım (Pano kutusunda görünür).
class ClipboardSyncStatuses extends Notifier<Map<String, ClipboardSyncStatus>> {
  @override
  Map<String, ClipboardSyncStatus> build() => const {};

  void set(String deviceId, ClipboardOutcome o) =>
      state = {...state, deviceId: ClipboardSyncStatus(o, DateTime.now())};
}

final clipboardSyncStatusProvider =
    NotifierProvider<ClipboardSyncStatuses, Map<String, ClipboardSyncStatus>>(
      ClipboardSyncStatuses.new,
    );

/// Panosu eşitlenen, hâlâ eşleşmiş cihazlar.
final clipboardDevicesProvider = Provider<List<String>>((ref) {
  final off = ref.watch(appPrefsProvider.select((p) => p.clipboardOff));
  final agents = ownAgents(ref.watch(pairedAgentsProvider).value ?? const []);
  return [
    for (final a in agents)
      if (!off.contains(a.deviceId)) a.deviceId,
  ];
});

/// Bir cihazla eşitlemenin durumu.
class _Link {
  AgentSession? session;
  var canPush = false;
  var canPushImage = false;
  var canPullImage = false;
  var watching = false;

  /// Bağlantı koptu; sağlayıcı yeniden bağlanmayı deniyor.
  var down = false;

  /// Bu oturumda karşılaştırma yapıldı; öncesinde kopyalamalar bekler.
  var ready = false;
  String? sentMark;
  String? receivedId;
  Timer? reopen;
  var attempt = 0;
  final subs = <StreamSubscription<Object?>>[];
  ProviderSubscription<AsyncValue<AgentSession>>? listener;

  void detach() {
    session = null;
    canPush = watching = ready = canPushImage = canPullImage = false;
    for (final s in subs) {
      s.cancel();
    }
    subs.clear();
  }

  void close() {
    detach();
    reopen?.cancel();
    listener?.close();
  }
}

/// Panoyu eşleşmiş cihazlarla kendiliğinden iki yönlü eşitler (ADR-0043). Karşı cihazda kopyalanan
/// metin buraya, burada kopyalanan oraya yazılır; gizli işaretli içerik aktarılmaz. Bir cihazdan
/// alınıp yazılan metin yeni kopyalama sayılmaz (yazan taraf işaretler), bu yüzden döngü olmaz.
/// Kabuk açık olduğu sürece yaşar; işler sırayla yapılır.
class ClipboardSync extends Notifier<void> {
  final _links = <String, _Link>{};

  /// Bu cihazda son kopyalanan: kimliği ve zamanı.
  (String, DateTime)? _local;

  /// [_local] metin değil görsel.
  var _localImage = false;
  var _copies = 0;
  Future<void> _tail = Future.value();
  late LocalClipboard _clipboard;

  @override
  void build() {
    _clipboard = ref.watch(localClipboardProvider);
    final changes = _clipboard.changes.listen((_) => _enqueue(_onLocal));
    StreamSubscription<RcEvent>? admin;
    Timer? adminRetry;
    if (ref.watch(desktopTrayProvider) != null) {
      ref.listen(
        adminGatewayProvider,
        (_, next) {
          admin?.cancel();
          // Hizmet yeniden başlarken bağlanılamayabilir.
          if (next.hasError &&
              !next.isLoading &&
              !(adminRetry?.isActive ?? false)) {
            adminRetry = Timer(
              const Duration(seconds: 30),
              () => ref.invalidate(adminGatewayProvider),
            );
          }
          admin = next.value?.events.listen((e) {
            if (e.event != 'admin.clipboard.changed') return;
            _local = ('pc${++_copies}', DateTime.now());
            _localImage = e.data['kind'] == 'image';
            _enqueue(_pushAll);
          }, onError: (Object _) {});
        },
        fireImmediately: true,
        onError: (_, _) {},
      );
    }
    final life = AppLifecycleListener(
      onResume: _onResume,
      onPause: () => _links.values.where((l) => l.down).forEach(_suspend),
    );
    ref.onDispose(() {
      changes.cancel();
      admin?.cancel();
      adminRetry?.cancel();
      life.dispose();
      for (final l in _links.values) {
        l.close();
      }
      _links.clear();
    });
    ref.listen(clipboardDevicesProvider, (_, now) => _sync(now));
    scheduleMicrotask(() {
      if (ref.mounted) _sync(ref.read(clipboardDevicesProvider));
    });
  }

  void _enqueue(Future<void> Function() job) {
    _tail = _tail
        .then((_) async {
          if (ref.mounted) await job();
        })
        .catchError(
          (Object _) {},
        ); // kopan bağlantı: yeni oturumda yeniden bakılır
  }

  void _sync(List<String> now) {
    for (final id in _links.keys.toList()) {
      if (!now.contains(id)) _links.remove(id)!.close();
    }
    for (final id in now) {
      final link = _links[id] ??= _Link();
      link.listener ??= ref.listen(
        agentSessionProvider(id),
        (_, next) => _onSession(id, link, next),
        fireImmediately: true,
        onError: (_, _) {},
      );
    }
  }

  void _onSession(String id, _Link link, AsyncValue<AgentSession> v) {
    if (v case AsyncData(:final value)) {
      link.reopen?.cancel();
      link.reopen = null;
      link.attempt = 0;
      if (!identical(value, link.session)) _attach(id, link, value);
    } else if (v is AsyncError<AgentSession>) {
      link.detach();
      _scheduleReopen(id, link, v.error);
    }
  }

  /// Telefon arka plandayken kopan bağlantı bırakılır (pil): sağlayıcı yoksa durmadan denerdi.
  /// Öne gelince [_onResume] yeniden kurar. Cihaz sayfası açıksa oturumu o tutmayı sürdürür.
  void _suspend(_Link link) {
    if (_awake) return;
    link.detach();
    link.listener?.close();
    link.listener = null;
  }

  /// İlk açılışın hatası burada denenir. Telefon arka plandayken denenmez (pil); öne gelince
  /// hemen denenir.
  void _scheduleReopen(String id, _Link link, Object error) {
    if (!isTransient(error) ||
        !ref.read(appPrefsProvider).autoReconnect ||
        (link.reopen?.isActive ?? false) ||
        !_awake) {
      return;
    }
    link.reopen = Timer(
      ref.read(reconnectDelayProvider)(++link.attempt),
      () => _reopen(id),
    );
  }

  bool get _awake =>
      ref.read(desktopTrayProvider) != null ||
      switch (WidgetsBinding.instance.lifecycleState) {
        null || AppLifecycleState.resumed => true,
        _ => false,
      };

  void _reopen(String id) {
    if (!ref.mounted || !_links.containsKey(id)) return;
    ref.read(agentSessionProvider(id).notifier).reconnect();
    ref.read(agentSessionProvider(id));
  }

  void _onResume() {
    _sync(ref.read(clipboardDevicesProvider)); // bırakılanlar
    for (final MapEntry(key: id, value: link) in _links.entries.toList()) {
      final s = ref.read(agentSessionProvider(id));
      if (s.isLoading || !s.hasError) continue;
      if (isTransient(s.error!) && ref.read(appPrefsProvider).autoReconnect) {
        link.reopen?.cancel();
        link.attempt = 0;
        _reopen(id);
      }
    }
  }

  void _attach(String id, _Link link, AgentSession s) {
    link.detach();
    link
      ..session = s
      ..down = false;
    s.done.then((_) {
      if (!ref.mounted || !identical(link.session, s)) return;
      link.down = true;
      _suspend(link);
    });
    link.subs.add(
      s.clipboardChanges.listen((change) {
        _enqueue(() => _pull(id, link, s, change));
      }, onError: (Object _) {}),
    );
    link.subs.add(
      s.clipboardImageChanges.listen((change) {
        _enqueue(() => _pullImage(id, link, s, change));
      }, onError: (Object _) {}),
    );
    var gotEvent = false;
    void onCaps(Capabilities c) {
      final read = c.of(Cap.clipboardRead) == CapabilityState.available;
      final write = c.of(Cap.clipboardWrite) == CapabilityState.available;
      final start = (read && !link.watching) || (write && !link.canPush);
      link.watching = read;
      link.canPush = write;
      link.canPushImage =
          c.of(Cap.clipboardImageWrite) == CapabilityState.available;
      // Masaüstü başka bilgisayardan görsel almaz: kendi panosuna yazamaz.
      link.canPullImage =
          ref.read(desktopTrayProvider) == null &&
          c.of(Cap.clipboardImageRead) == CapabilityState.available;
      if (!read && !write) link.ready = false;
      if (start) _enqueue(() => _start(id, link, s));
    }

    link.subs.add(
      s.capabilityChanges.listen((c) {
        gotEvent = true;
        onCaps(c);
      }, onError: (Object _) {}),
    );
    s.capabilities().then((c) {
      if (identical(link.session, s) && !gotEvent) onCaps(c);
    }, onError: (Object _) {});
  }

  bool _fresh(Duration age) => age < kClipboardFresh;

  /// Yeni bağlantı: iki panodan hangisine en son kopyalandıysa o aktarılır.
  Future<void> _start(String id, _Link link, AgentSession s) async {
    if (!identical(link.session, s)) return;
    ClipboardMark? remote;
    if (link.watching) {
      try {
        remote = await s.watchClipboard();
      } on RcRemoteException {
        // eski ajan ya da izin yeni kapandı: karşıdan haber gelmez
      }
    }
    await _lookLocal();
    if (!ref.mounted || !identical(link.session, s)) return;
    link.ready = true;
    final local = _local;
    final age = local == null ? null : DateTime.now().difference(local.$2);
    if (link.canPush &&
        local != null &&
        _fresh(age!) &&
        local.$1 != link.sentMark &&
        (remote == null || age <= remote.age)) {
      await _push({id: link});
    } else if (remote != null && _fresh(remote.age)) {
      await (remote.image ? _pullImage : _pull)(id, link, s, remote.id);
    }
  }

  /// Telefonda panoya bakar; yeni kopyalama varsa [_local]'i günceller.
  Future<bool> _lookLocal() async {
    if (ref.read(desktopTrayProvider) != null) return false;
    final m = await _clipboard.mark();
    if (m == null) {
      _local = null; // panodaki metin karşıdan geldi ya da okunamıyor
      return false;
    }
    if (m.id == _local?.$1) return false;
    _local = (m.id, DateTime.now().subtract(m.age));
    _localImage = m.image;
    return true;
  }

  Future<void> _onLocal() async {
    if (!await _lookLocal()) return;
    // Uygulama uzun süre sonra açıldı: eski metin gönderilmez.
    if (_fresh(DateTime.now().difference(_local!.$2))) await _pushAll();
  }

  Future<void> _pushAll() => _push({
    for (final e in _links.entries)
      if (e.value.ready && e.value.canPush && e.value.sentMark != _local?.$1)
        e.key: e.value,
  });

  Future<void> _push(Map<String, _Link> to) async {
    final mark = _local?.$1;
    if (mark == null || to.isEmpty) return;
    if (_localImage) return _pushImage(mark, to);
    void done(ClipboardOutcome o) {
      for (final e in to.entries) {
        e.value.sentMark = mark;
        _report(e.key, o);
      }
    }

    final ClipboardContent c;
    try {
      c = await _retryBusy(_clipboard.read);
    } on LocalClipboardException catch (e) {
      return done(
        e.reason == 'too_large'
            ? ClipboardOutcome.tooLarge
            : ClipboardOutcome.failed,
      );
    }
    if (c.sensitive) return done(ClipboardOutcome.sensitive);
    final text = normalizeClipboardText(c.text ?? '');
    if (text.isEmpty) return;
    if (!clipboardTextFits(text)) return done(ClipboardOutcome.tooLarge);
    // Yanıt vermeyen bir cihaz öbürlerini bekletmesin.
    await Future.wait([
      for (final MapEntry(key: id, value: link) in to.entries)
        if (link.session case final s?)
          () async {
            try {
              await _retryBusy(() => s.setClipboard(text));
              link.sentMark = mark;
              _report(id, ClipboardOutcome.sent);
            } on RcRemoteException {
              link.sentMark = mark;
              _report(id, ClipboardOutcome.failed);
            } catch (_) {
              // Bağlantı koptu: sentMark değişmez, yeni oturumda gönderilir.
            }
          }(),
    ]);
  }

  Future<void> _pull(
    String id,
    _Link link,
    AgentSession s,
    String change,
  ) async {
    if (!identical(link.session, s) || change == link.receivedId) return;
    final ClipboardContent c;
    try {
      c = await _retryBusy(s.clipboard);
    } on RcRemoteException catch (e) {
      link.receivedId = change;
      return _report(
        id,
        e.reason == 'too_large'
            ? ClipboardOutcome.tooLarge
            : ClipboardOutcome.failed,
      );
    }
    // Beklerken eşitleme kapatıldıysa yazılmaz.
    if (!ref.mounted || !identical(link.session, s)) return;
    link.receivedId = change;
    if (c.sensitive) return _report(id, ClipboardOutcome.sensitive);
    final text = c.text;
    if (text == null) return;
    try {
      await _retryBusy(() => _clipboard.write(text));
      _local = null;
      _report(id, ClipboardOutcome.received);
    } on LocalClipboardException {
      _report(id, ClipboardOutcome.failed);
    }
  }

  bool _imagesOn(String id) =>
      ref.read(appPrefsProvider).clipboardImages.contains(id);

  Future<void> _pushImage(String mark, Map<String, _Link> all) async {
    final to = {
      for (final e in all.entries)
        if (e.value.canPushImage && _imagesOn(e.key)) e.key: e.value,
    };
    if (to.isEmpty) return;
    void done(ClipboardOutcome o) {
      for (final e in to.entries) {
        e.value.sentMark = mark;
        _report(e.key, o);
      }
    }

    final ClipboardImage c;
    try {
      c = await _retryBusy(_clipboard.readImage);
    } on LocalClipboardException catch (e) {
      return done(
        e.reason == 'too_large'
            ? ClipboardOutcome.imageTooLarge
            : ClipboardOutcome.failed,
      );
    }
    if (c.sensitive) return done(ClipboardOutcome.sensitive);
    final data = c.data;
    if (data == null) return;
    await Future.wait([
      for (final MapEntry(key: id, value: link) in to.entries)
        if (link.session case final s?)
          () async {
            try {
              await s.setClipboardImage(data);
              link.sentMark = mark;
              _report(id, ClipboardOutcome.sent);
            } on RcRemoteException {
              link.sentMark = mark;
              _report(id, ClipboardOutcome.failed);
            } catch (_) {
              // Bağlantı koptu: yeni oturumda gönderilir.
            }
          }(),
    ]);
  }

  Future<void> _pullImage(
    String id,
    _Link link,
    AgentSession s,
    String change,
  ) async {
    if (!identical(link.session, s) ||
        change == link.receivedId ||
        !link.canPullImage ||
        !_imagesOn(id)) {
      return;
    }
    final ClipboardImage c;
    try {
      c = await _retryBusy(s.clipboardImage);
    } on RcRemoteException catch (e) {
      link.receivedId = change;
      // Okurken yenisi kopyalandı: onun haberi sıradadır.
      if (e.reason == 'changed') return;
      return _report(
        id,
        e.reason == 'too_large'
            ? ClipboardOutcome.imageTooLarge
            : ClipboardOutcome.failed,
      );
    }
    if (!ref.mounted || !identical(link.session, s)) return;
    link.receivedId = change;
    if (c.sensitive) return _report(id, ClipboardOutcome.sensitive);
    if (c.data == null) return;
    try {
      await _clipboard.writeImage(c.data!);
      _local = null;
      _report(id, ClipboardOutcome.received);
    } on LocalClipboardException {
      _report(id, ClipboardOutcome.failed);
    }
  }

  void _report(String id, ClipboardOutcome o) {
    if (ref.mounted) ref.read(clipboardSyncStatusProvider.notifier).set(id, o);
  }

  /// Kopyalayan program panoyu bir an açık tutabilir.
  Future<T> _retryBusy<T>(Future<T> Function() f) async {
    for (var left = 2; ; left--) {
      try {
        return await f();
      } on LocalClipboardException catch (e) {
        if (e.reason != 'busy' || left == 0) rethrow;
      } on RcRemoteException catch (e) {
        if (e.reason != 'busy' || left == 0) rethrow;
      }
      await Future<void>.delayed(kClipboardRetry);
    }
  }
}

final clipboardSyncProvider = NotifierProvider<ClipboardSync, void>(
  ClipboardSync.new,
);
