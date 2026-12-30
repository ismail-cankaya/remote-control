import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  const s = DeviceSection.values;

  test('kayıt: bozuk değer varsayılana döner, yeni işlev sona eklenir', () {
    for (final j in [null, 3, 'x', <String, Object?>{}]) {
      expect(QuickKeys.fromJson(j).isDefault, isTrue);
    }
    final k = QuickKeys.fromJson({
      'count': 5,
      'order': ['power', 'yok', 7, 'power', 'files', 'input'],
    });
    expect(k.count, 4);
    expect(k.order.take(3), [
      DeviceSection.power,
      DeviceSection.input,
      DeviceSection.apps,
    ]);
    expect(k.order.toSet(), QuickKeys.defaults.toSet());
    expect(k.order, hasLength(QuickKeys.defaults.length));
    final again = QuickKeys.fromJson(k.toJson());
    expect(again.order, k.order);
    expect(s, containsAll(k.order));
  });

  Future<void> open(WidgetTester t) async {
    t.view
      ..physicalSize = const Size(400, 1400)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = agent('pc-1');
    await t.pumpWidget(
      app(
        DeviceHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(
          sessions: [
            FakeAgentSession(capabilities: caps(extra: {Cap.inputSend})),
          ],
        ),
      ),
    );
    await settle(t);
  }

  List<String> home(WidgetTester t) => [
    for (final b in t.widgetList<RcBox>(
      find.descendant(
        of: find.byType(PhoneOverview),
        matching: find.byWidgetPredicate((w) => w is RcBox && w.title != null),
      ),
    ))
      b.title!,
  ];

  testWidgets('sayı, sıra ve yer değiştirme ana sayfaya yansır', (t) async {
    await open(t);
    expect(home(t).take(4), [
      'Fare ve klavye',
      'Uygulamalar',
      'Ses ve medya',
      'Güç',
    ]);
    await t.tap(find.text('Düzenle'));
    await settle(t);
    // Kaç tuş?
    await t.tap(find.text('2'));
    await settle(t);
    await t.tap(find.byTooltip('Güç, ana sayfaya koy'));
    await settle(t);
    await t.tap(find.byTooltip('Güç, yukarı al'));
    await settle(t);
    expect(
      t
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.keyboard_arrow_up).first,
          )
          .onPressed,
      isNull,
    );
    final prefs = ProviderScope.containerOf(
      t.element(find.byType(QuickKeysPage)),
    );
    expect(prefs.read(appPrefsProvider).quickKeys.order.take(2), [
      DeviceSection.power,
      DeviceSection.input,
    ]);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(t);
    expect(home(t).take(2), ['Güç', 'Fare ve klavye']);
    expect(find.text('Uygulamalar'), findsNothing);

    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.tap(find.text('Varsayılana dön'));
    await settle(t);
    expect(prefs.read(appPrefsProvider).quickKeys.isDefault, isTrue);
  });

  testWidgets('tutup sürükleyince sıra değişir', (t) async {
    await open(t);
    await t.tap(find.text('Düzenle'));
    await settle(t);
    final grips = find.byIcon(Icons.drag_indicator);
    final g = await t.startGesture(t.getCenter(grips.first));
    await t.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(0, 16));
      await t.pump(const Duration(milliseconds: 50));
    }
    await g.up();
    await settle(t);
    final order = ProviderScope.containerOf(
      t.element(find.byType(QuickKeysPage)),
    ).read(appPrefsProvider).quickKeys.order;
    expect(order.take(4), [
      DeviceSection.apps,
      DeviceSection.audio,
      DeviceSection.input,
      DeviceSection.power,
    ]);
  });
}
