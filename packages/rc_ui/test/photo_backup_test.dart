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
  Future<bool> ask() async => access = true;
  @override
  Future<(int, int)> scan(String deviceId) async =>
      (photos.length, photos.where((p) => !p.done).length);
  @override
  Future<List<PhotoItem>> page(String deviceId, int offset, int limit) async =>
      photos.skip(offset).take(limit).toList();
  @override
  Future<Uint8List?> thumbnail(int id) async => null;
  @override
  Future<bool> start(PairedAgent agent, String folder, List<int>? ids) async {
    calls.add('start:$folder:$ids');
    return true;
  }

  @override
  Future<void> cancel() async => calls.add('cancel');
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
    expect(find.text('4 fotoğraf yedeklenmedi'), findsOneWidget);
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
    await t.tap(find.text('Seçilen 2 fotoğrafı yedekle'));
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
    expect(find.text('Bütün fotoğraflar yedeklendi'), findsOneWidget);
    expect(find.text('4 fotoğraf yedeklendi'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_outlined), findsWidgets);
    expect(t.takeException(), isNull);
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
