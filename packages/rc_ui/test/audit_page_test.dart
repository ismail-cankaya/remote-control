import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

AuditEntry entry(
  int id, {
  String client = 'c:1',
  AuditResult result = AuditResult.allowed,
  String action = 'admin.settings.set',
  String? detail,
}) => AuditEntry(
  id: id,
  at: DateTime.utc(2026, 12, 24, 10, id),
  clientId: client,
  clientName: client == 'local' ? 'Bu bilgisayar' : 'Telefonum',
  action: action,
  result: result,
  detail: detail,
);

void main() {
  const mark = AuditMark(5, '2026-12-24T10:05:00Z', 'ab');

  Future<(FakeAgentSession, FakePrefsStore)> open(
    WidgetTester t, {
    AuditReport report = const AuditReport(ok: true, checked: 5, last: mark),
    AppPrefs prefs = const AppPrefs(),
    bool elevated = true,
  }) async {
    tall(t);
    final s = FakeAgentSession(
      capabilities: caps(extra: {Cap.adminElevation, Cap.adminAudit}),
    );
    s.elevation.active = elevated;
    s.audit
      ..report = report
      ..rows = [
        entry(5, result: AuditResult.denied, detail: 'admin_required'),
        entry(4, client: 'local', action: 'admin.pairing.start'),
        entry(3),
        entry(2, action: 'elevation.end', detail: 'idle'),
        entry(1, action: 'gelecekten.gelen'),
      ];
    final a = agent('pc-1');
    final store = FakePrefsStore();
    await t.pumpWidget(
      app(
        PcSettingsHarness(a),
        store: FakeStore([a]),
        gateway: FakeGateway(sessions: [s]),
        prefs: prefs,
        prefsStore: store,
      ),
    );
    await settle(t);
    return (s, store);
  }

  Future<void> openPage(WidgetTester t) async {
    await t.tap(find.text('Denetim günlüğü'));
    await settle(t);
  }

  testWidgets('doğrular, sayfa sayfa okur, son özeti saklar', (t) async {
    final (s, store) = await open(t);
    await openPage(t);
    expect(find.text('Günlük değiştirilmemiş'), findsOneWidget);
    expect(find.text('5 kayıt doğrulandı'), findsOneWidget);
    expect(find.textContaining('Yönetici Modu kapalıydı'), findsOneWidget);
    expect(find.text('Yeni cihaz eşleştirme'), findsOneWidget);
    expect(find.text('gelecekten.gelen'), findsNothing);
    await t.tap(find.text('Daha eskileri göster'));
    await settle(t);
    expect(find.text('gelecekten.gelen'), findsOneWidget);
    expect(find.textContaining('Süre doldu'), findsOneWidget);
    expect(find.text('Daha eskileri göster'), findsNothing);
    expect(s.audit.calls, ['list:null:null:null', 'list:null:null:3']);
    expect(store.last.auditMarks['pc-1']!.hash, 'ab');
  });

  testWidgets('cihaz ve sonuç süzülür', (t) async {
    final (s, _) = await open(t);
    await openPage(t);
    await t.tap(find.text('Bütün sonuçlar'));
    await settle(t);
    await t.tap(find.text('Reddedildi').last);
    await settle(t);
    await t.tap(find.text('Bütün cihazlar'));
    await settle(t);
    await t.tap(find.text('Telefonum').last);
    await settle(t);
    expect(s.audit.calls.last, 'list:c:1:denied:null');
    expect(find.text('Yeni cihaz eşleştirme'), findsNothing);
  });

  testWidgets('bozuk günlükte sorunlar yazılır, saklanan özet değişmez', (
    t,
  ) async {
    const old = AuditMark(4, '2026-12-20T10:00:00Z', 'eski');
    final (s, _) = await open(
      t,
      prefs: const AppPrefs(auditMarks: {'pc-1': old}),
      report: const AuditReport(
        ok: false,
        checked: 3,
        last: mark,
        problems: [
          AuditProblem(AuditProblemKind.missing, 2, 3),
          AuditProblem(AuditProblemKind.rewritten, 4, 4),
        ],
      ),
    );
    await openPage(t);
    expect(s.audit.known.single!.hash, 'eski');
    expect(find.text('Günlük değiştirilmiş olabilir'), findsOneWidget);
    expect(find.text('2 ile 3 arasındaki kayıtlar silinmiş.'), findsOneWidget);
    expect(find.text('Günlüğü bilerek sıfırladım'), findsNothing);
    final prefs = ProviderScope.containerOf(
      t.element(find.byType(Scaffold).last),
    ).read(appPrefsProvider);
    expect(prefs.auditMarks['pc-1']!.hash, 'eski');
  });

  testWidgets('bilerek sıfırlanan günlük kabul edilir', (t) async {
    final (s, store) = await open(
      t,
      report: const AuditReport(
        ok: false,
        checked: 3,
        last: mark,
        problems: [AuditProblem(AuditProblemKind.rewritten, 9, 9)],
      ),
    );
    await openPage(t);
    s.audit.report = const AuditReport(ok: true, checked: 3, last: mark);
    await t.tap(find.text('Günlüğü bilerek sıfırladım'));
    await settle(t);
    expect(s.audit.known.last!.id, 5);
    expect(find.text('Günlük değiştirilmemiş'), findsOneWidget);
    expect(store.last.auditMarks['pc-1']!.id, 5);
  });

  testWidgets('Yönetici Modu bu arada kapandıysa parola sorulur', (t) async {
    final (s, _) = await open(t);
    s.elevation.active = false; // olay gelmeden
    // Pencerenin arkasında bekleme göstergesi döner: pumpAndSettle bitmez.
    await t.tap(find.text('Denetim günlüğü'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.enterText(
      find.byKey(const Key('elevationPassword')),
      FakeElevation.password,
    );
    await t.tap(find.text('Onayla'));
    await settle(t);
    expect(find.text('Yeni cihaz eşleştirme'), findsOneWidget);
  });

  testWidgets('Yönetici Modu kapalıyken açılınca parola sorulur', (t) async {
    await open(t, elevated: false);
    await t.tap(find.text('Denetim günlüğü'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('elevationPassword')), findsOneWidget);
  });

  test('özet tercihlerle birlikte saklanır; bozuğu atlanır', () {
    final p = AppPrefs.fromJson(
      jsonDecode(
        jsonEncode(const AppPrefs(auditMarks: {'pc-1': mark}).toJson()),
      ),
    );
    expect(p.auditMarks['pc-1']!.hash, 'ab');
    expect(
      AppPrefs.fromJson({
        'auditMarks': {'a': 1, 'b': mark.toJson()},
      }).auditMarks.keys,
      ['b'],
    );
  });
}
