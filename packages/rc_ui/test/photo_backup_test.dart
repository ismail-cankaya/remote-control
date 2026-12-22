import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _Backup implements PhotoBackup {
  var access = true;
  var photos = [
    for (var i = 0; i < 5; i++)
      PhotoItem(
        id: i,
        name: 'IMG_$i.jpg',
        taken: DateTime(2026, 12, i + 1),
        done: i == 0,
      ),
  ];
  final calls = <String>[];
  final events = StreamController<BackupStatus?>.broadcast();

  @override
  Future<bool> allowed() async => access;
  @override
  Future<bool> ask({bool videos = false}) async {
    if (videos) calls.add('ask:videos');
    return access = true;
  }

  var pending = 0;
  @override
  Future<List<BackupRecord>> history(String deviceId) async => [
    BackupRecord(
      name: 'IMG_0.jpg',
      size: 2048,
      path: r'C:\Yedek\2026-12\IMG_0.jpg',
      at: DateTime(2026, 12, 5, 9, 30),
    ),
  ];
  @override
  Future<PhotoCounts> scan(String deviceId, {required bool videos}) async => (
    total: photos.length,
    missing: photos.where((p) => !p.done).length,
    pending: pending,
  );
  @override
  Future<List<PhotoItem>> page(String deviceId, int offset, int limit) async =>
      photos.skip(offset).take(limit).toList();
  @override
  Future<Uint8List?> thumbnail(int id, {required bool video}) async => null;
  @override
  Future<bool> start(
    PairedAgent agent,
    String folder, {
    List<int>? ids,
    required bool videos,
    bool resume = false,
  }) async {
    calls.add(
      'start:$folder:$ids${videos ? ':video' : ''}${resume ? ':resume' : ''}',
    );
    return true;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');
  AutoBackupState? state;
  final results = <String?>[];
  @override
  Future<AutoBackupState?> auto(String deviceId) async => state;
  @override
  Future<String?> setAuto(
    PairedAgent agent,
    String folder, {
    required bool allFolders,
    required bool videos,
  }) async {
    calls.add('auto:$folder:$allFolders');
    final error = results.isEmpty ? null : results.removeAt(0);
    if (error == null) state = AutoBackupState(allFolders: allFolders);
    return error;
  }

  @override
  Future<void> autoOff(String deviceId) async => state = null;
  @override
  Future<void> syncAuto(List<PairedAgent> agents) async =>
      calls.add('sync:${agents.map((a) => a.deviceId).join(',')}');

  @override
  Stream<BackupStatus?> get progress => events.stream;
}

void main() {
  late _Backup backup;
  late FakePrefsStore prefs;
  setUp(() {
    backup = _Backup();
    prefs = FakePrefsStore();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(WidgetTester t, {double scale = 1}) async {
    t.view.physicalSize = const Size(400, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          agentGatewayProvider.overrideWithValue(
            FakeGateway(sessions: [FakeAgentSession()]),
          ),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(prefs),
          photoBackupProvider.overrideWithValue(backup),
          mobileDataAskProvider.overrideWithValue(() async => false),
        ],
        child: RcApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: const Scaffold(body: PhotoBackupPage(deviceId: 'pc')),
          ),
        ),
      ),
    );
    await settle(t);
  }

  testWidgets('izin istenir, sonra fotoğraflar gelir', (t) async {
    backup.access = false;
    await pump(t);
    expect(find.byType(PhotoTile), findsNothing);
    await t.tap(find.text('İzin ver'));
    await settle(t);
    expect(find.text('4 dosya yedeklenmedi'), findsOneWidget);
    expect(find.byType(PhotoTile), findsNWidgets(5));
    expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
  });

  testWidgets('hepsi ya da seçilenler yedeklenir', (t) async {
    await pump(t);
    await t.tap(find.text('Yedeklenmeyenleri yedekle'));
    await settle(t);
    expect(backup.calls.single, endsWith(r'\Telefon yedeği:null'));
    await t.tap(find.byType(PhotoTile).at(1));
    await t.tap(find.byType(PhotoTile).at(2));
    await t.pump();
    await t.tap(find.text('Seçilen 2 dosyayı yedekle'));
    await settle(t);
    expect(backup.calls.last, endsWith(':[1, 2]'));
  });

  testWidgets('ilerleme, durdurma ve bitince yeni sayım', (t) async {
    await pump(t, scale: 2);
    backup.events.add(
      const BackupStatus(deviceId: 'pc', total: 4, done: 1, fraction: .5),
    );
    await settle(t);
    expect(find.text('1 / 4 yedeklendi'), findsOneWidget);
    await t.ensureVisible(find.text('Durdur'));
    await t.pump();
    await t.tap(find.text('Durdur'));
    expect(backup.calls, ['cancel']);
    backup.photos = [
      for (final p in backup.photos)
        PhotoItem(id: p.id, name: p.name, taken: p.taken, done: true),
    ];
    backup.events.add(
      const BackupStatus(deviceId: 'pc', total: 4, done: 4, finished: true),
    );
    await settle(t);
    expect(find.text('Hepsi yedeklendi'), findsOneWidget);
    expect(find.text('4 dosya yedeklendi'), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -1400));
    await settle(t);
    expect(find.byIcon(Icons.cloud_done_outlined), findsNWidgets(5));
    expect(t.takeException(), isNull);
  });

  testWidgets('otomatik yedek açılır, ayarlanır, kapanır', (t) async {
    backup.results.addAll(['access', null]);
    await pump(t);
    expect(find.text('Diğer klasörler de'), findsNothing);
    await t.tap(find.text('Ev ağında kendiliğinden yedekle'));
    await settle(t);
    await t.tap(find.text('Diğer klasörler de'));
    await settle(t);
    expect(backup.calls, hasLength(3)); // izin istendikten sonra yinelendi
    expect(backup.calls.last, endsWith(':true'));
    await t.tap(find.text('Ev ağında kendiliğinden yedekle'));
    await settle(t);
    expect(backup.state, isNull);

    backup.results.add('away');
    await t.tap(find.text('Ev ağında kendiliğinden yedekle'));
    await settle(t);
    expect(find.textContaining('aynı ağda değil'), findsOneWidget);
    expect(backup.state, isNull);
  });

  test('eşleşmeler otomatik yedeğe bildirilir', () async {
    final c = ProviderContainer(
      overrides: [
        pairedAgentStoreProvider.overrideWithValue(
          FakeStore([agent('a'), agent('b')]),
        ),
        photoBackupProvider.overrideWithValue(backup),
        agentDiscoveryProvider.overrideWithValue(FakeDiscovery()),
      ],
    );
    addTearDown(c.dispose);
    c.listen(autoBackupSyncProvider, (_, _) {});
    await c.read(pairedAgentsProvider.future);
    await pumpEventQueue();
    await c.read(pairedAgentsProvider.notifier).remove('a');
    await pumpEventQueue();
    expect(backup.calls.first, 'sync:a,b');
    expect(backup.calls.last, 'sync:b');
  });

  testWidgets('videolar açılır, yarım kalan sürer, geçmiş görünür', (t) async {
    backup.pending = 3;
    await pump(t);
    await t.tap(find.text('Videolar da yedeklensin'));
    await settle(t);
    expect(prefs.last.backupVideos, isTrue);
    await t.tap(find.text('Yarım kalan 3 dosyayı sürdür'));
    await settle(t);
    expect(backup.calls.first, 'ask:videos');
    expect(backup.calls.last, endsWith(':null:video:resume'));
    await t.tap(find.text('Yedekleme geçmişi'));
    await settle(t);
    expect(find.text('05.12.2026'), findsOneWidget);
    expect(find.textContaining(r'2,0 KB · C:\Yedek'), findsOneWidget);
  });

  testWidgets('klasör seçilir ve hatırlanır', (t) async {
    await pump(t);
    await t.tap(find.text('Değiştir'));
    await settle(t);
    final first = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(ListTile),
    );
    await t.tap(first.first);
    await settle(t);
    await t.tap(find.text('Bu klasörü seç'));
    await settle(t);
    await t.tap(find.text('Yedeklenmeyenleri yedekle'));
    await settle(t);
    expect(backup.calls.single, isNot(contains('Telefon yedeği')));
  });
}
