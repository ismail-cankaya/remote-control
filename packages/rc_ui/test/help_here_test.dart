import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';
import 'package:rc_ui/src/screens/panel/panel_common.dart' show runAction;

import 'a11y_pages.dart' show pumpShell;
import 'fakes.dart';

/// 8.2.0: sayfa başlığındaki yardım, hatanın çözümü ve "Sorun bildir".
void main() {
  final library = HelpLibrary(lookupRcLocalizations(const Locale('tr')));

  /// Uygulamanın gösterebileceği bütün hatalar.
  final errors = <Object>[
    for (final code in RcErrorCode.all) RcRemoteException(code, ''),
    for (final reason in const [
      'admin_required',
      'locked',
      'sas_not_allowed',
      'consent_denied',
      'consent_timeout',
    ])
      RcRemoteException(RcErrorCode.permissionDenied, '', {'reason': reason}),
    const RcTimeoutException('pc.info'),
    const RcConnectionClosedException(),
    const RcUnreachableException('h', 1),
    const RcPinMismatchException('aa', 'bb'),
    const RcPairingException('revoked'),
    const RcProtocolMismatchException('x'),
  ];

  test('bağlanan bütün anlatımlar var', () {
    final topics = <String?>{
      for (final on in [true, false]) ...[
        for (final s in DeviceSection.values)
          for (final p in [true, false])
            helpForSection(s, android: on, processes: p),
        for (final s in SettingsSection.values) helpForSettings(s, phone: on),
        for (final e in errors) ...[
          helpForError(e, pairing: on),
          helpForScreenError(e, android: on),
        ],
        for (final r in const [
          'connection',
          'ice',
          'projection_revoked',
          'admin_required',
        ])
          helpForStop(r, android: on),
        helpForNoPicture(on),
      ],
    }..remove(null);
    for (final t in topics) {
      expect(library.byId(t!), isNotNull, reason: t);
    }
  });

  test('hata çözümüne gider, çözümü olmayan gitmez', () {
    expect(helpForError(const RcUnreachableException('h', 1)), 'unreachable');
    expect(
      helpForError(const RcPinMismatchException('a', 'b')),
      'identity-changed',
    );
    const unknown = RcRemoteException(RcErrorCode.unauthorized, '');
    expect(helpForError(unknown), 'not-recognized');
    expect(helpForError(unknown, pairing: true), isNull); // yanlış kod
    expect(helpForError(StateError('x')), isNull);
    expect(helpForStop('client', android: false), isNull);
  });

  void view(WidgetTester t, Size s) {
    t.view
      ..physicalSize = s
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  String topic(WidgetTester t) =>
      t.widget<HelpArticle>(find.byType(HelpArticle)).topic.id;

  testWidgets('soru işareti açık bölümün anlatımını açar, geri döner', (
    t,
  ) async {
    final nav = await pumpShell(t, phone: true, size: const Size(390, 844));
    for (final (section, want) in [
      (DeviceSection.files, 'browse-files'),
      (DeviceSection.power, 'shutdown'),
    ]) {
      nav.openDevice('pc', section: section);
      await settle(t);
      await t.tap(find.byTooltip('Bu sayfanın yardımı'));
      await settle(t);
      expect(topic(t), want);
      await t.binding.handlePopRoute(); // Yardım'ın ana sayfası
      await settle(t);
      await t.binding.handlePopRoute();
      await settle(t);
      expect(find.byType(HelpPage), findsNothing);
      expect(nav.state.section, section);
    }
  });

  testWidgets('ulaşılamayan cihazda "Ne yapabilirim?" çözümü açar', (t) async {
    final nav = await pumpShell(t, phone: true, size: const Size(390, 844));
    nav.openDevice('salon');
    await settle(t);
    await t.ensureVisible(find.text('Ne yapabilirim?'));
    await t.tap(find.text('Ne yapabilirim?'));
    await settle(t);
    expect(topic(t), 'unreachable');
  });

  testWidgets('kısa hata yazısındaki düğme de çözümü açar', (t) async {
    view(t, const Size(390, 844));
    await t.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                for (final (name, e) in [
                  ('kopuk', const RcConnectionClosedException() as Object),
                  ('başka', StateError('x')),
                ])
                  TextButton(
                    onPressed: () => runAction(context, () async => throw e),
                    child: Text(name),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await settle(t);
    await t.tap(find.text('başka'));
    await settle(t);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Ne yapabilirim?'), findsNothing);
    ScaffoldMessenger.of(t.element(find.text('kopuk'))).clearSnackBars();
    await settle(t);
    await t.tap(find.text('kopuk'));
    await settle(t);
    await t.tap(find.text('Ne yapabilirim?'));
    await settle(t);
    expect(topic(t), 'unreachable');
  });

  group('sorun bildir', () {
    Future<void> open(WidgetTester t, {String? address}) async {
      view(t, const Size(390, 1600));
      await t.pumpWidget(
        app(
          address == null
              ? const HelpPage()
              : ProviderScope(
                  overrides: [reportAddressProvider.overrideWithValue(address)],
                  child: const HelpPage(),
                ),
        ),
      );
      await settle(t);
    }

    testWidgets('adres seçilene kadar görünmez', (t) async {
      expect(kReportAddress, isEmpty);
      await open(t);
      expect(find.text('Rehberi yeniden aç'), findsOneWidget);
      expect(find.text('Sorun bildir'), findsNothing);
    });

    testWidgets('adres varsa tek satırdır ve kopyalanır', (t) async {
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'Clipboard.setData') {
            copied = (c.arguments as Map)['text'] as String;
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
      await open(t, address: 'destek@example.com');
      await t.tap(find.text('Sorun bildir'));
      await settle(t);
      expect(copied, 'destek@example.com');
      expect(find.text('Adres kopyalandı'), findsOneWidget);
    });
  });
}
