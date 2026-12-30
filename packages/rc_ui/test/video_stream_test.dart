import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'fakes.dart';

/// Açtığı kaynağı ve gidilen yeri kaydeder; olayları test verir.
class _Player extends VideoPlayerPlatform {
  final opened = <DataSource>[];
  final seeks = <Duration>[];
  late StreamController<VideoEvent> events;

  /// Dosya türünü açabilir mi; null: yanıt vermez.
  bool? Function(DataSource) can = (_) => true;

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions o) async {
    opened.add(o.dataSource);
    events = StreamController();
    final ok = can(o.dataSource);
    if (ok == true) {
      events.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(minutes: 2),
          size: const Size(1920, 1080),
        ),
      );
    } else if (ok == false) {
      fail();
    }
    return opened.length;
  }

  void fail() =>
      events.addError(PlatformException(code: 'VideoError', message: 'x'));

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => events.stream;
  @override
  Future<void> play(int playerId) async {}
  @override
  Future<void> pause(int playerId) async {}
  @override
  Future<void> dispose(int playerId) async {}
  @override
  Future<Duration> getPosition(int playerId) async =>
      seeks.lastOrNull ?? Duration.zero;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      seeks.add(position);
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

class _Opener implements LocalFileOpener {
  _Opener(Directory root) : cache = ViewCache(() async => root);
  final opened = <File>[];
  @override
  final ViewCache cache;
  @override
  Future<bool> open(File f) async {
    opened.add(f);
    return true;
  }
}

void main() {
  const size = 3 << 20;
  late _Player player;
  late _Opener opener;
  late FakeTransferGateway gw;

  /// Ajanın vereceği sınır; ötesi istenince beklenir.
  late int limit;
  RcClientException? refuse;
  late List<int> asked;

  Future<void> io(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(done(), isTrue);
  }

  Future<void> show(WidgetTester t) async {
    limit = size;
    refuse = null;
    asked = [];
    VideoPlayerPlatform.instance = player;
    final dir = Directory.systemTemp.createTempSync('rc-akis');
    addTearDown(() => dir.deleteSync(recursive: true));
    opener = _Opener(dir);
    gw = FakeTransferGateway()
      ..onRange = (start, end) async {
        asked.add(start);
        if (refuse case final e?) throw e;
        var stop = false;
        Stream<List<int>> data() async* {
          for (var at = start; at < end && !stop; at += 1 << 16) {
            while (at >= limit && !stop) {
              await Future<void>.delayed(const Duration(milliseconds: 2));
              if (refuse case final e?) throw e;
            }
            yield List.filled(1 << 16, at >> 16);
          }
        }

        return RemoteRange(start, size, 'a', data(), () => stop = true);
      };
    await t.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FileViewer(
                  agent: agent('pc'),
                  path: r'C:\film.mp4',
                  entry: fsFile('film.mp4', size: size),
                  onDownload: () {},
                ),
              ),
            ),
            child: const Text('liste'),
          ),
        ),
        transfers: gw,
        fileOpener: opener,
      ),
    );
  }

  Future<void> tapFile(WidgetTester t) async {
    await t.tap(find.text('liste'));
    await t.pump();
  }

  /// Dosya işlemleri gerçek zamanda bitsin.
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    for (var i = 0; i < 20; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump();
    }
    await t.pump(const Duration(seconds: 5));
  }

  final controls = find.byType(MediaControls);
  final note = find.textContaining('Arka planda iniyor');

  setUp(() => player = _Player());

  testWidgets('video inerken oynar, ne kadar indiği yazar', (t) async {
    await show(t);
    limit = 1 << 20;
    await tapFile(t);
    await io(t, () => controls.evaluate().isNotEmpty);
    expect(player.opened.single.sourceType, DataSourceType.network);
    expect(player.opened.single.uri, startsWith('http://127.0.0.1:'));
    await io(
      t,
      () => find
          .text('Arka planda iniyor, 1,0 MB / 3,0 MB')
          .evaluate()
          .isNotEmpty,
    );
    final part = t.widget<MediaControls>(controls).parts!.single;
    expect(part.$1, 0);
    expect(part.$2, closeTo(1 / 3, .01));

    limit = size;
    await io(t, () => note.evaluate().isEmpty);
    expect(controls, findsOneWidget);
    // Bitince oynatma kesilmez.
    await t.pump(const Duration(seconds: 5));
    expect(player.opened, hasLength(1));
    await close(t);

    // Sonraki açılış cihazdaki dosyadan.
    await show2(t, opener, gw);
    await tapFile(t);
    await io(t, () => controls.evaluate().isNotEmpty);
    expect(player.opened.last.sourceType, DataSourceType.file);
    expect(note, findsNothing);
    await close(t);
  });

  testWidgets('açılamayan tür bütünü inince başka uygulamada açılır', (
    t,
  ) async {
    player.can = (_) => false;
    await show(t);
    limit = 1 << 20;
    await tapFile(t);
    await io(
      t,
      () => find.textContaining('Dosya açılıyor').evaluate().isNotEmpty,
    );
    expect(opener.opened, isEmpty);
    limit = size;
    await io(t, () => opener.opened.isNotEmpty);
    expect(opener.opened.single.lengthSync(), size);
    // Önce burada dosyadan da denendi.
    expect(player.opened.last.sourceType, DataSourceType.file);
    expect(gw.handles, isEmpty, reason: 'ikinci kez inmez');
    await close(t);
  });

  testWidgets('oynatıcı yanıt vermezse inen dosyadan oynar', (t) async {
    player.can = (d) => d.sourceType == DataSourceType.file ? true : null;
    await show(t);
    await tapFile(t);
    await io(t, () => controls.evaluate().isNotEmpty);
    expect(player.opened.last.sourceType, DataSourceType.file);
    await close(t);
  });

  testWidgets('bağlantı kopunca kalınan yerden yeniden denenir', (t) async {
    await show(t);
    limit = 1 << 20;
    await tapFile(t);
    await io(t, () => controls.evaluate().isNotEmpty);
    final p = t.widget<MediaControls>(controls);
    p.onSeek(const Duration(seconds: 40));
    await io(
      t,
      () =>
          t.widget<MediaControls>(controls).position ==
          const Duration(seconds: 40),
    );
    refuse = const RcConnectionClosedException();
    await io(t, () => asked.length > 1);
    player.fail();
    await io(t, () => find.text('Tekrar dene').evaluate().isNotEmpty);
    expect(opener.opened, isEmpty);

    refuse = null;
    limit = size;
    asked.clear();
    await t.tap(find.text('Tekrar dene'));
    await io(t, () => controls.evaluate().isNotEmpty);
    expect(player.seeks, [
      const Duration(seconds: 40),
      const Duration(seconds: 40),
    ]);
    await io(t, () => note.evaluate().isEmpty);
    expect(asked.first, 1 << 20, reason: 'inen parça yeniden istenmez');
    await close(t);
  });

  testWidgets('dosya okunamıyorsa hata yazar', (t) async {
    player.can = (_) => null;
    await show(t);
    refuse = const RcRemoteException('not_found', 'yok');
    await tapFile(t);
    await io(t, () => find.text('Tekrar dene').evaluate().isNotEmpty);
    expect(asked, hasLength(1));
    await close(t);
  });
}

/// Aynı önbellekle listeyi yeniden gösterir.
Future<void> show2(
  WidgetTester t,
  LocalFileOpener opener,
  FakeTransferGateway gw,
) => t.pumpWidget(
  app(
    Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FileViewer(
              agent: agent('pc'),
              path: r'C:\film.mp4',
              entry: fsFile('film.mp4', size: 3 << 20),
              onDownload: () {},
            ),
          ),
        ),
        child: const Text('liste'),
      ),
    ),
    transfers: gw,
    fileOpener: opener,
  ),
);
