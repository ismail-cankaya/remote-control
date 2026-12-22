import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final a = agent('pc-1');

  Future<(FakeAgentSession, FakePrefsStore)> open(
    WidgetTester t, {
    AppPrefs prefs = const AppPrefs(),
    Capabilities? capabilities,
  }) async {
    tall(t);
    final s = FakeAgentSession(capabilities: capabilities ?? withApps(caps()))
      ..appList = const AppList([
        AppInfo(id: 'id:word', name: 'Word', source: AppSource.start),
        AppInfo(id: 'id:zoom', name: 'Zoom', source: AppSource.start),
      ], ready: true);
    final store = FakePrefsStore();
    await t.pumpWidget(
      app(
        DeviceHarness(a, section: DeviceSection.shortcuts),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        prefs: prefs,
        prefsStore: store,
      ),
    );
    await settle(t);
    return (s, store);
  }

  test('kayıt: gidiş dönüş; bozuk ve tanınmayan öğe atlanır', () {
    const p = AppPrefs(
      shortcuts: {
        'pc-1': [
          ShortcutPage([
            AppShortcut('id:word', 'Word'),
            KeyShortcut(['ControlLeft', 'KeyC'], '', icon: 'copy'),
            ActionShortcut(ShortcutAction.lock),
          ], name: 'İş'),
        ],
      },
    );
    expect(AppPrefs.fromJson(p.toJson()), p);
    final bad = AppPrefs.fromJson({
      'shortcuts': {
        'pc-1': [
          {
            'items': [
              {'action': 'format'},
              {'cmd': 'shutdown /s'},
              {'app': '', 'name': 'x'},
              {
                'keys': ['Power'],
                'name': '',
              },
              {
                'keys': ['KeyA', 'KeyA'],
                'name': '',
              },
              7,
              {'action': 'mute'},
            ],
          },
          'x',
        ],
        'pc-2': 'x',
      },
    });
    expect(bad.shortcuts.keys, ['pc-1']);
    expect(bad.shortcuts['pc-1']!.single.items, [
      const ActionShortcut(ShortcutAction.mute),
    ]);
  });

  testWidgets('hazır düğmeler cihazda çalışır', (t) async {
    final (s, _) = await open(t);
    for (final label in ['Kilitle', 'Sesi artır', 'Sesi aç/kapat']) {
      await t.tap(find.text(label));
      await settle(t);
    }
    expect(s.calls, containsAll(['lock', 'setVolume:40', 'setMuted:true']));
  });

  testWidgets('kullanılamayan düğme pasiftir', (t) async {
    await open(t, capabilities: withApps(caps(except: {Cap.powerLock})));
    FilledButton button(String label) => t.widget(
      find.ancestor(of: find.text(label), matching: find.byType(FilledButton)),
    );
    expect(button('Kilitle').onPressed, isNull);
    expect(button('Sesi artır').onPressed, isNotNull);
  });

  testWidgets('uygulama eklenir, çalışır, kaldırılır; hazır düzene dönülür', (
    t,
  ) async {
    final (s, store) = await open(t);
    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Uygulama'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'wor');
    await settle(t);
    expect(find.text('Zoom'), findsNothing);
    await t.tap(find.text('Word'));
    await settle(t);
    expect(
      store.last.shortcuts['pc-1']!.single.items.last,
      const AppShortcut('id:word', 'Word'),
    );
    await t.tap(find.text('Bitti'));
    await settle(t);
    await t.tap(find.text('Word'));
    await settle(t);
    expect(s.calls, contains('launch:id:word'));

    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.tap(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Kilitle'),
        matching: find.byTooltip('Kaldır'),
      ),
    );
    await settle(t);
    expect(
      store.last.shortcuts['pc-1']!.single.items,
      isNot(contains(const ActionShortcut(ShortcutAction.lock))),
    );
    await t.tap(find.text('Hazır düzene dön'));
    await settle(t);
    expect(store.last.shortcuts, isEmpty);
  });

  testWidgets('tuş birleşimi eklenir ve gönderilir', (t) async {
    final c = withApps(caps());
    final (s, store) = await open(
      t,
      capabilities: Capabilities(
        states: {...c.states, Cap.inputKeys: CapabilityState.available},
        sessionActive: true,
        user: c.user,
      ),
    );
    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Tuşlar'));
    await settle(t);
    await t.tap(find.widgetWithText(FilterChip, 'Shift'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Düz yapıştır');
    await t.tap(find.widgetWithText(FilledButton, 'Ekle').last);
    await settle(t);
    expect(find.text('Ctrl + Shift + C'), findsOneWidget);
    expect(
      store.last.shortcuts['pc-1']!.single.items.last,
      const KeyShortcut(['ControlLeft', 'ShiftLeft', 'KeyC'], 'Düz yapıştır'),
    );
    await t.tap(find.text('Bitti'));
    await settle(t);
    await t.tap(find.text('Düz yapıştır'));
    await settle(t);
    expect(s.calls, contains('keys:ControlLeft+ShiftLeft+KeyC'));
  });

  testWidgets('eski ajanda tuş birleşimi seçeneği yok', (t) async {
    await open(t);
    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.tap(find.text('Ekle'));
    await settle(t);
    expect(find.text('Tuşlar'), findsNothing);
  });

  testWidgets('sayfa eklenir, düğme sıralanır, sayfa kaldırılır', (t) async {
    const lock = ActionShortcut(ShortcutAction.lock);
    const mute = ActionShortcut(ShortcutAction.mute);
    final (_, store) = await open(
      t,
      prefs: const AppPrefs(
        shortcuts: {
          'pc-1': [
            ShortcutPage([lock, mute]),
          ],
        },
      ),
    );
    await t.tap(find.text('Düzenle'));
    await settle(t);
    await t.timedDrag(
      find.byIcon(Icons.drag_handle).first,
      const Offset(0, 90),
      const Duration(milliseconds: 500),
    );
    await settle(t);
    expect(store.last.shortcuts['pc-1']!.single.items, [mute, lock]);

    await t.tap(find.text('Sayfa ekle'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'Oyun');
    await t.tap(find.widgetWithText(FilledButton, 'Bitti'));
    await settle(t);
    expect(find.text('Sayfa 1'), findsOneWidget);
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Oyun')).selected,
      isTrue,
    );
    await t.tap(find.text('Ekle'));
    await settle(t);
    await t.tap(find.text('Sesi aç/kapat').last);
    await settle(t);
    expect(store.last.shortcuts['pc-1']!.map((p) => p.items), [
      [mute, lock],
      [mute],
    ]);

    await t.tap(find.text('Sayfayı kaldır'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Kaldır'));
    await settle(t);
    expect(store.last.shortcuts['pc-1']!.single.items, [mute, lock]);
  });
}
