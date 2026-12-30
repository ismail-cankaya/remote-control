import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'fakes.dart';

class _Player extends VideoPlayerPlatform {
  _Player(this.size);
  final Size size;
  final calls = <String>[];

  @override
  Future<void> init() async {}
  @override
  Future<int?> create(DataSource dataSource) async {
    calls.add('create');
    return 1;
  }

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) =>
      create(options.dataSource);
  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(minutes: 2),
      size: size,
    ),
  );
  @override
  Future<void> play(int playerId) async => calls.add('play');
  @override
  Future<void> pause(int playerId) async => calls.add('pause');
  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');
  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}
  @override
  Future<void> seekTo(int playerId, Duration position) async {}
  @override
  Widget buildView(int playerId) => const SizedBox.expand();
  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

class _Opener implements LocalFileOpener {
  _Opener(Directory root) : cache = ViewCache(() async => root);
  @override
  final ViewCache cache;
  @override
  Future<bool> open(File f) async => true;
}

void main() {
  late _Player player;
  late List<List<Object?>> turned;
  late List<Object?> bars;

  Future<void> show(
    WidgetTester t, {
    Size video = const Size(1920, 1080),
    FakeDesktopShell? shell,
  }) async {
    turned = [];
    bars = [];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'SystemChrome.setPreferredOrientations') {
          turned.add(c.arguments as List);
        }
        if (c.method == 'SystemChrome.setEnabledSystemUIMode') {
          bars.add(c.arguments);
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    VideoPlayerPlatform.instance = player = _Player(video);
    final dir = Directory.systemTemp.createTempSync('rc-video');
    addTearDown(() => dir.deleteSync(recursive: true));
    final gw = FakeTransferGateway()
      ..onRange = (start, end) async =>
          RemoteRange(0, 1, 'a', Stream.value([1]), () {});
    await t.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FileViewer(
                  agent: agent('pc'),
                  path: r'C:\film.mp4',
                  entry: fsFile('film.mp4', size: 1),
                  onDownload: () {},
                ),
              ),
            ),
            child: const Text('liste'),
          ),
        ),
        transfers: gw,
        desktopShell: shell,
        fileOpener: _Opener(dir),
      ),
    );
    Future<void> io(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(done(), isTrue);
    }

    await t.tap(find.text('liste'));
    await io(() => find.byType(MediaControls).evaluate().isNotEmpty);
    await t.pump(const Duration(seconds: 1));
    expect(player.calls, containsAllInOrder(['create', 'play']));
    player.calls.clear();
  }

  final enter = find.byTooltip('Tam ekran');
  final leave = find.byTooltip('Tam ekrandan çık');

  Future<void> press(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
  }

  double opacity(WidgetTester t) =>
      t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

  /// Sayfa kapanınca oynatıcı da biter.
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

  testWidgets('telefon yan döner, geri tuşu önce tam ekrandan çıkar', (
    t,
  ) async {
    await show(t);
    await press(t, enter);
    expect(find.byType(AppBar), findsNothing);
    expect(turned.last, [
      'DeviceOrientation.landscapeLeft',
      'DeviceOrientation.landscapeRight',
    ]);
    expect(bars.last, 'SystemUiMode.immersiveSticky');

    await t.binding.handlePopRoute();
    await t.pump();
    expect(enter, findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(bars.last, 'SystemUiMode.edgeToEdge');
    // Video baştan başlamadı.
    expect(player.calls, isEmpty);

    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(FileViewer), findsNothing);
    await close(t);
  });

  testWidgets('dik çekilmiş video dik kalır', (t) async {
    await show(t, video: const Size(1080, 1920));
    await press(t, enter);
    expect(turned.last, ['DeviceOrientation.portraitUp']);
    await close(t);
  });

  testWidgets('düğmeler birkaç saniyede kaybolur, dokununca gelir', (t) async {
    await show(t);
    await press(t, enter);
    expect(opacity(t), 1);
    await t.pump(const Duration(seconds: 3));
    expect(opacity(t), 0);
    // Görünmeyen düğmeye basılamaz.
    await t.tapAt(t.getCenter(find.byTooltip('Duraklat')));
    await t.pump();
    expect(player.calls, isNot(contains('pause')));
    expect(opacity(t), 1);
    await t.pump(const Duration(milliseconds: 250));
    await t.tap(find.byTooltip('Duraklat'));
    await t.pump();
    expect(player.calls, contains('pause'));
    await t.pump(const Duration(seconds: 2));
    expect(opacity(t), 1); // dokunuş süreyi yeniden başlattı
    await t.pump(const Duration(seconds: 2));
    expect(opacity(t), 0);
    await close(t);
  });

  testWidgets('bilgisayarda çift tık ve F açar, Esc çıkar', (t) async {
    final shell = FakeDesktopShell();
    await show(t, shell: shell);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(find.byType(FileViewer), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.pump();
    expect(shell.calls.last, 'fullscreen:true');
    expect(leave, findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(shell.calls.last, 'fullscreen:false');
    expect(enter, findsOneWidget);

    final middle = t.getCenter(find.byType(FileViewer));
    for (var i = 0; i < 2; i++) {
      await t.tapAt(middle);
      await t.pump(const Duration(milliseconds: 80));
    }
    await t.pump(const Duration(milliseconds: 400));
    expect(shell.calls.last, 'fullscreen:true');

    // Tam ekranda sayfa kapanırsa pencere eski hâline döner.
    await close(t);
    expect(shell.calls.last, 'fullscreen:false');
  });

  testWidgets('düğmeye tıkladıktan sonra da Esc çıkar', (t) async {
    final shell = FakeDesktopShell();
    await show(t, shell: shell);
    await press(t, enter);
    await press(t, find.byTooltip('Duraklat'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    expect(shell.calls.last, 'fullscreen:false');
    await close(t);
  });
}
