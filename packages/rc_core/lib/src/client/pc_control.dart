import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'app_models.dart';
import 'call_models.dart';
import 'clipboard_models.dart';
import 'connection.dart';
import 'errors.dart';
import 'notification_models.dart';
import 'pc_models.dart';

/// Ajanın cihaz kontrol metotları (protocol/README.md §5.2–5.7, §5.9, §5.11–5.14): Windows ve Android.
/// Eşleşmiş bir [RcConnection] üzerinde çalışır.
class PcControl {
  PcControl(this._c);

  final RcConnection _c;

  static const maxDelaySeconds = 600;

  Future<Map<String, Object?>> _call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async => asObject(await _c.request(method, params), method);

  Future<Capabilities> capabilities() async =>
      Capabilities.fromJson(await _call('device.capabilities'));

  /// Oturum açılıp kapanınca ajanın gönderdiği güncel yetenekler.
  Stream<Capabilities> get capabilityChanges => _c.events
      .where((e) => e.event == 'device.capabilitiesChanged')
      .map((e) => Capabilities.fromJson(e.data));

  Future<DateTime> shutdown({int delaySeconds = 0, bool force = false}) =>
      _schedule('power.shutdown', delaySeconds, force);

  Future<DateTime> restart({int delaySeconds = 0, bool force = false}) =>
      _schedule('power.restart', delaySeconds, force);

  Future<DateTime> _schedule(String method, int delay, bool force) async {
    if (delay < 0 || delay > maxDelaySeconds) {
      throw ArgumentError.value(delay, 'delaySeconds', '0-600 olmalı');
    }
    final r = await _call(method, {'delaySeconds': delay, 'force': force});
    return parseTime(r['scheduledAt'], 'scheduledAt');
  }

  Future<bool> cancelPower() async {
    final v = (await _call('power.cancel'))['cancelled'];
    if (v is bool) return v;
    throw const RcProtocolMismatchException('cancelled bool değil');
  }

  Future<PowerPending?> powerState() async {
    final p = (await _call('power.state'))['pending'];
    if (p == null) return null;
    final m = asObject(p, 'pending');
    final action = switch (m['action']) {
      'shutdown' => PowerAction.shutdown,
      'restart' => PowerAction.restart,
      _ => throw const RcProtocolMismatchException('pending.action'),
    };
    return PowerPending(action, parseTime(m['at'], 'pending.at'));
  }

  Future<void> sleep() => _call('power.sleep');
  Future<void> hibernate() => _call('power.hibernate');
  Future<void> logoff({bool force = false}) =>
      _call('power.logoff', {'force': force});
  Future<void> lock() => _call('power.lock');

  Future<SystemInfo> systemInfo() async =>
      SystemInfo.fromJson(await _call('system.info'));

  Future<List<ProcessInfo>> processes() async {
    final list = (await _call('process.list'))['processes'];
    if (list is! List) {
      throw const RcProtocolMismatchException('processes liste değil');
    }
    return [for (final p in list) ProcessInfo.fromJson(p)];
  }

  /// [name] listede görülen addır: verilirse ajan, PID başka bir işleme
  /// geçmişse sonlandırmaz (`invalid_params`).
  Future<void> killProcess(int pid, {String? name}) =>
      _call('process.kill', {'pid': pid, 'name': ?name});

  /// İşlemin bitişini izler ya da bırakır; [pid] verilmezse yalnız izlenenleri döner.
  Future<Set<int>> watchProcess({
    int? pid,
    String? name,
    bool on = true,
  }) async {
    final r = await _call('process.watch', {
      if (pid != null) ...{'pid': pid, 'name': ?name, 'on': on},
    });
    final pids = asObject(r, 'process.watch')['pids'];
    if (pids is! List) {
      throw const RcProtocolMismatchException('pids liste değil');
    }
    return {
      for (final p in pids)
        if (p is int) p,
    };
  }

  Future<AudioState> audio() async =>
      AudioState.fromJson(await _call('audio.get'));

  Future<AudioState> setVolume(int volume) async {
    if (volume < 0 || volume > 100) {
      throw ArgumentError.value(volume, 'volume', '0-100 olmalı');
    }
    return AudioState.fromJson(await _call('audio.set', {'volume': volume}));
  }

  Future<AudioState> setMuted(bool muted) async =>
      AudioState.fromJson(await _call('audio.mute', {'muted': muted}));

  Future<void> mediaKey(MediaKey key) =>
      _call('audio.mediaKey', {'key': key.name});

  /// Bilgisayarda çalan medya (§5.7d).
  Future<NowPlaying> nowPlaying() async =>
      NowPlaying.fromJson(await _call('media.get'));

  /// [position] yalnız [MediaAction.seek] ile verilir.
  Future<void> controlMedia(MediaAction action, {Duration? position}) => _call(
    'media.control',
    {'action': action.name, 'positionMs': ?position?.inMilliseconds},
  );

  /// Kapağın JPEG baytları; [id] `NowPlaying.art`.
  Future<Uint8List> mediaArt(String id) async {
    final data = asObject(await _call('media.art', {'id': id}), 'media.art');
    try {
      return base64Decode(data['data']! as String);
    } catch (_) {
      throw const RcProtocolMismatchException('kapak base64 değil');
    }
  }

  /// Tuş bileşimini basıp bırakır: 1–4 farklı W3C tuş kodu (`ControlLeft`, `KeyC`).
  Future<void> sendKeys(List<String> codes) =>
      _call('input.keys', {'keys': codes});

  /// Fare ve klavye olayları (protocol/README.md §5.7c). Basılı tuş varken en geç 3 sn'de bir
  /// çağrılmalıdır; boş liste yeter.
  Future<void> sendInput(List<Map<String, Object?>> events) =>
      _call('input.send', {'events': events});

  /// Sunum işaretçisini gösterir ya da taşır; [x], [y] sunum ekranında 0–1.
  Future<void> movePointer(double x, double y) =>
      _call('pointer.move', {'x': x, 'y': y});

  Future<void> hidePointer() => _call('pointer.hide');

  /// Android: erişilebilirlik ile sistem eylemi (izin yoksa `permission_denied`, `reason: accessibility`).
  /// "Telefonumu bul" (ADR-0054): [on] null ise yalnız sorar. Dönen: telefon çalıyor mu.
  Future<bool> ring({bool? on}) async =>
      (await _call('android.ring', {'on': ?on}))['ringing'] == true;

  Future<void> globalAction(GlobalAction a) =>
      _call('android.globalAction', {'action': a.name});

  Future<List<StreamVolume>> audioStreams() async =>
      StreamVolume.listFromJson(await _call('audio.streams'));

  /// Akışı ayarlar ve güncel listeyi döner (ayarlanan akış ajanın yuvarladığı gerçek değerle).
  Future<List<StreamVolume>> setStream(AudioStream s, int volume) async {
    if (volume < 0 || volume > 100) {
      throw ArgumentError.value(volume, 'volume', '0-100 olmalı');
    }
    final set = StreamVolume.tryFromJson(
      await _call('audio.setStream', {'stream': s.name, 'volume': volume}),
    );
    return [
      for (final v in await audioStreams())
        v.stream == s && set != null ? set : v,
    ];
  }

  Future<RingerMode> ringerMode() async =>
      RingerMode.fromJson(await _call('audio.ringerMode'));

  /// `silent` ve "Rahatsız Etmeyin" izni yok → `permission_denied`, `reason: notification_policy`.
  Future<RingerMode> setRingerMode(RingerMode m) async =>
      RingerMode.fromJson(await _call('audio.setRingerMode', {'mode': m.name}));

  /// Yüklü uygulamalar. `ready` false ise PC hâlâ tarıyordur; ~1 sn sonra yeniden sorulur.
  Future<AppList> apps({bool refresh = false}) async =>
      AppList.fromJson(await _call('app.list', {if (refresh) 'refresh': true}));

  static const maxIconIds = 24;

  /// En çok [maxIconIds] uygulamanın simgesi (bkz. [parseAppIcons]).
  Future<Map<String, Uint8List?>> appIcons(List<String> ids) async {
    if (ids.isEmpty || ids.length > maxIconIds) {
      throw ArgumentError.value(ids.length, 'ids', '1-$maxIconIds olmalı');
    }
    return parseAppIcons(await _call('app.icons', {'ids': ids}));
  }

  Future<void> launchApp(String id) => _call('app.launch', {'id': id});

  /// Açık pencereler, en son kullanılan başta.
  Future<List<WindowInfo>> windows() async =>
      WindowInfo.listFromJson(await _call('window.list'));

  Future<void> activateWindow(String id) =>
      _call('window.activate', {'id': id});

  /// Normal kapatma isteği; pencere "kaydedilsin mi?" diye sorup açık kalabilir.
  Future<void> closeWindow(String id) => _call('window.close', {'id': id});

  /// Karşı cihazın pano metni. İçerik hassassa metin yalnız [allowSensitive] ile gelir.
  Future<ClipboardContent> clipboard({bool allowSensitive = false}) async =>
      ClipboardContent.fromJson(
        await _call('clipboard.get', {
          if (allowSensitive) 'allowSensitive': true,
        }),
      );

  /// Karşı cihazın panosuna yazar. Sınırı aşan ya da boş metin gönderilmez; hata iletisi
  /// metni içermez.
  /// [clipboardChanges] olaylarını bu bağlantıya açar ve karşı cihazda en son ne zaman metin
  /// kopyalandığını döner (ADR-0043). Eski ajan `unknown_method` verir.
  Future<ClipboardMark?> watchClipboard() async =>
      ClipboardMark.fromJson(await _call('clipboard.watch'));

  /// Karşı cihazda metin kopyalandı; değer kopyalamanın kimliğidir, metin gelmez.
  Stream<String> get clipboardChanges => _clipboardIds(image: false);

  /// Karşı cihazda görsel kopyalandı (ADR-0053).
  Stream<String> get clipboardImageChanges => _clipboardIds(image: true);

  Stream<String> _clipboardIds({required bool image}) => _c.events
      .where(
        (e) =>
            e.event == 'clipboard.changed' &&
            (e.data['kind'] == 'image') == image,
      )
      .map((e) => e.data['id'])
      .where((id) => id is String)
      .cast<String>();

  /// Görsel mesaj sınırına sığmaz; bu boyda parçalarla taşınır.
  static const imageChunk = 512 << 10;

  /// Karşı cihazın panosundaki görsel. Okurken değişirse `conflict` verir.
  Future<ClipboardImage> clipboardImage() async {
    Object? id;
    final all = BytesBuilder(copy: false);
    while (true) {
      final m = await _call('clipboard.image', {
        'id': ?id,
        'offset': all.length,
      });
      if (m['sensitive'] == true) return const ClipboardImage(sensitive: true);
      if (m['empty'] == true) return const ClipboardImage();
      final size = m['size'];
      final data = m['data'];
      if (size is! int || size > kMaxClipboardImageBytes || data is! String) {
        throw const RcProtocolMismatchException('clipboard.image geçersiz');
      }
      final Uint8List part;
      try {
        part = base64.decode(data);
      } on FormatException {
        throw const RcProtocolMismatchException('clipboard.image geçersiz');
      }
      id = m['id'];
      all.add(part);
      if (part.isEmpty || all.length > size) {
        throw const RcProtocolMismatchException('clipboard.image geçersiz');
      }
      if (all.length == size) return ClipboardImage(data: all.takeBytes());
    }
  }

  /// Karşı cihazın panosuna PNG ya da JPEG yazar.
  Future<void> setClipboardImage(Uint8List image) async {
    if (image.isEmpty || image.length > kMaxClipboardImageBytes) {
      throw ArgumentError('pano görseli en çok 16 MiB olmalı');
    }
    final id = Random.secure().nextInt(1 << 32).toRadixString(16);
    for (var at = 0; at < image.length; at += imageChunk) {
      await _call('clipboard.setImage', {
        'id': id,
        'offset': at,
        'size': image.length,
        'data': base64.encode(
          Uint8List.sublistView(image, at, min(at + imageChunk, image.length)),
        ),
      });
    }
  }

  Future<void> setClipboard(String text, {bool sensitive = false}) async {
    final t = normalizeClipboardText(text);
    if (t.isEmpty || !clipboardTextFits(t)) {
      throw ArgumentError('pano metni 1-$kMaxClipboardBytes bayt olmalı');
    }
    await _call('clipboard.set', {'text': t, if (sensitive) 'sensitive': true});
  }

  /// Telefonun bildirim olayları; yalnız [subscribeNotifications] sonrası gelir.
  Stream<NotificationEvent> get notificationEvents => _c.events
      .map((e) => parseNotificationEvent(e.event, e.data))
      .where((e) => e != null)
      .cast<NotificationEvent>();

  /// Bu bağlantı için bildirim olaylarını açar ya da kapatır (Android).
  Future<void> subscribeNotifications(bool on) =>
      _call('notification.subscribe', {'on': on});

  /// Telefonda o an açık olan bildirimler, yeniden eskiye.
  Future<List<PhoneNotification>> notifications() async =>
      PhoneNotification.listFromJson(await _call('notification.list'));

  /// Bildirimi telefonda da kapatır; zaten kapanmışsa hata vermez.
  Future<void> dismissNotification(String key) =>
      _call('notification.dismiss', {'key': key});

  /// Bildirimin düğmesine basar; yanıt düğmesinde [text] gerekir. Bildirim bu arada
  /// değiştiyse `conflict` (`reason: changed`), telefon kilitliyse `unavailable` (`locked`).
  Future<void> notificationAction(
    PhoneNotification n,
    NotificationAction a, {
    String? text,
  }) => _call('notification.action', {
    'key': n.key,
    'title': n.title,
    'index': a.index,
    'label': a.label,
    'text': ?text,
  });

  /// Telefonun arama olayları; yalnız [subscribeCalls] sonrası gelir.
  Stream<CallEvent> get callEvents => _c.events
      .map((e) => parseCallEvent(e.event, e.data))
      .where((e) => e != null)
      .cast<CallEvent>();

  /// Arama olaylarını açar ya da kapatır; o an çalan aramaları döner (Android).
  Future<List<PhoneCall>> subscribeCalls(bool on) async =>
      PhoneCall.listFromJson(await _call('call.subscribe', {'on': on}));

  /// Çalan zili susturur. Arama bittiyse `conflict` (`reason: ended`), telefon izin vermediyse
  /// `unavailable` (`not_silenced`).
  Future<void> silenceCall(String id) => _call('call.silence', {'id': id});

  /// Aramayı telefonda yanıtlar; konuşma telefondadır (ADR-0091). Bitince `call.ended` gelir.
  Future<void> answerCall(String id) => _call('call.answer', {'id': id});

  Future<void> declineCall(String id) => _call('call.decline', {'id': id});

  /// Bildirimi açık olan uygulamaların simgeleri; en çok [maxIconIds].
  Future<Map<String, Uint8List?>> notificationIcons(
    List<String> packages,
  ) async {
    if (packages.isEmpty || packages.length > maxIconIds) {
      throw ArgumentError.value(
        packages.length,
        'packages',
        '1-$maxIconIds olmalı',
      );
    }
    return parseNotificationIcons(
      await _call('notification.icons', {'packages': packages}),
    );
  }
}
