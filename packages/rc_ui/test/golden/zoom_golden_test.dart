import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import '../fakes.dart';
import 'golden_fonts.dart';
import 'tolerant_comparator.dart';

/// Canlı ekranı yakınlaştırma (7.8.0).
void main() {
  setUpAll(() async {
    await loadRealFonts();
    final local = goldenFileComparator as LocalFileComparator;
    goldenFileComparator = TolerantComparator(
      local.basedir.resolve('zoom_golden_test.dart'),
    );
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('yakınlaştırma ${mode.name}', (t) async {
      t.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      Future<void> shot(String name) async {
        await settle(t);
        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('images/zoom_${name}_${mode.name}.png'),
        );
      }

      final a = agent('pc-1');
      await t.pumpWidget(
        app(
          DeviceHarness(a, section: DeviceSection.screen),
          store: FakeStore([a]),
          gateway: FakeGateway(
            sessions: [
              FakeAgentSession(
                capabilities: caps(extra: {Cap.screenView, Cap.screenControl}),
              ),
            ],
          ),
          screenPeer: _DesktopPeer.new,
          downloadSink: FakeDownloadSink(Directory.systemTemp),
          prefs: AppPrefs(mode: mode, touchMode: TouchMode.touchpad),
        ),
      );
      await settle(t);
      await t.ensureVisible(find.text('Yayını başlat'));
      await t.tap(find.text('Yayını başlat'));
      await settle(t);
      await t.tap(find.byTooltip('Yakınlaştırma'));
      await shot('fit');
      await t.tap(find.text('Doldur'));
      await shot('fill');
      await t.tap(find.text('Alan seç'));
      await settle(t);
      final c = t.getCenter(find.byKey(const Key('screenVideo')));
      final g = await t.startGesture(c + const Offset(20, -80));
      await g.moveBy(const Offset(150, 110));
      await shot('frame');
      await g.up();
      await shot('framed');
      if (mode == ThemeMode.light) {
        t.view.physicalSize = const Size(844, 390);
        await shot('wide');
      }
    });
  }
}

/// Üstünde pencere ve yazı olan bir masaüstü gösterir.
class _DesktopPeer extends FakeScreenPeer {
  @override
  Widget view() => const ColoredBox(
    color: Colors.black,
    child: FittedBox(
      child: SizedBox(
        width: 1280,
        height: 720,
        child: ColoredBox(
          color: Color(0xFF1F5F92),
          child: Stack(
            children: [
              Positioned(
                left: 60,
                top: 50,
                width: 700,
                height: 560,
                child: _Window('Fen ödevi'),
              ),
              Positioned(
                left: 830,
                top: 90,
                width: 380,
                height: 320,
                child: _Window('Yapılacaklar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Window extends StatelessWidget {
  const _Window(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        title,
        style: const TextStyle(color: Colors.black, fontSize: 40),
      ),
    ),
  );
}
