import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

class _Sync implements FolderSync {
  var access = true;
  String? picked = '/storage/emulated/0/Belgeler/Okul';
  var unsupported = false;
  String? addError, autoError;
  var folders = <SyncFolder>[];
  final calls = <String>[];
  final events = StreamController<SyncStatus?>.broadcast();

  @override
  Future<bool> allowed() async => access;
  @override
  Future<void> ask() async => calls.add('ask');
  @override
  Future<String?> pick() async =>
      unsupported ? throw PlatformException(code: 'unsupported') : picked;
  @override
  Future<List<SyncFolder>> list(String deviceId) async => folders;
  @override
  Future<String?> add(PairedAgent agent, String local, String remote) async {
    calls.add('add:$local:$remote');
    if (addError == null) {
      folders = [SyncFolder(id: '1', local: local, remote: remote)];
    }
    return addError;
  }

  @override
  Future<void> remove(String id) async {
    calls.add('remove:$id');
    folders = [];
  }

  @override
  Future<String?> setAuto(String id, {required bool on}) async {
    calls.add('auto:$id:$on');
    return autoError;
  }

  @override
  Future<void> run(
    String id, {
    bool mass = false,
    bool restore = false,
  }) async =>
      calls.add('run:$id${mass ? ':mass' : ''}${restore ? ':restore' : ''}');
  @override
  Future<void> cancel() async => calls.add('cancel');
  @override
  Future<void> sync(List<PairedAgent> agents) async =>
      calls.add('sync:${agents.map((a) => a.deviceId).join(',')}');
  @override
  Stream<SyncStatus?> get progress => events.stream;
}

void main() {
  late _Sync sync;
  setUp(() => sync = _Sync());

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(WidgetTester t, {double scale = 1}) async {
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          agentGatewayProvider.overrideWithValue(
            FakeGateway(sessions: [FakeAgentSession()]),
          ),
          pairedAgentStoreProvider.overrideWithValue(FakeStore([agent('pc')])),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          folderSyncProvider.overrideWithValue(sync),
          mobileDataAskProvider.overrideWithValue(() async => false),
        ],
        child: RcApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: const Scaffold(body: FolderSyncPage(deviceId: 'pc')),
          ),
        ),
      ),
    );
    await settle(t);
  }

  SyncFolder folder({String? error, int ask = 0, int conflicts = 0}) =>
      SyncFolder(
        id: '1',
        local: '/storage/emulated/0/Belgeler/Okul',
        remote: r'D:\Okul',
        lastAt: DateTime(2026, 12, 25, 9, 30),
        sent: 2,
        received: 1,
        conflicts: conflicts,
        error: error,
        ask: ask,
      );

  testWidgets('klasör eklenir ve hemen eşitlenir', (t) async {
    await pump(t);
    await t.tap(find.text('Klasör ekle'));
    await settle(t);
    await t.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ListTile),
          )
          .first,
    );
    await settle(t);
    await t.tap(find.text('Bu klasörü seç'));
    await settle(t);
    expect(
      sync.calls.first,
      startsWith('add:/storage/emulated/0/Belgeler/Okul:'),
    );
    expect(sync.calls.last, 'run:1');
    expect(find.text('Telefon: Belgeler/Okul'), findsOneWidget);
    expect(find.text('Henüz eşitlenmedi'), findsOneWidget);
  });

  testWidgets('izin yoksa istenir, bulut klasörü seçilemez', (t) async {
    sync.access = false;
    await pump(t);
    await t.tap(find.text('Klasör ekle'));
    await settle(t);
    await t.tap(find.text('İzin ver'));
    await settle(t);
    expect(sync.calls, ['ask']);
    sync
      ..access = true
      ..unsupported = true;
    await t.tap(find.text('Klasör ekle'));
    await settle(t);
    expect(find.textContaining('eşitlenemez'), findsOneWidget);
    expect(sync.calls, ['ask']);
  });

  testWidgets('ilerleme, sonuç, kendiliğinden ve kaldırma', (t) async {
    sync
      ..folders = [folder(conflicts: 1)]
      ..autoError = 'away';
    await pump(t, scale: 2);
    expect(
      find.text('25.12.2026 09:30: 2 gönderildi, 1 alındı, 0 çöpe taşındı'),
      findsOneWidget,
    );
    expect(find.textContaining('iki sürüm de duruyor'), findsOneWidget);
    sync.events.add(
      const SyncStatus(id: '1', total: 4, done: 1, name: 'a.txt'),
    );
    await settle(t);
    expect(find.text('1 / 4 · a.txt'), findsOneWidget);
    await t.ensureVisible(find.text('Durdur'));
    await settle(t);
    await t.tap(find.text('Durdur'));
    sync.events.add(const SyncStatus(id: '1', finished: true));
    await settle(t);
    await t.ensureVisible(find.byType(Switch));
    await settle(t);
    await t.tap(find.byType(Switch));
    await settle(t);
    expect(find.textContaining('aynı ağda değil'), findsOneWidget);
    await t.ensureVisible(find.byIcon(Icons.delete_outline));
    await settle(t);
    await t.tap(find.byIcon(Icons.delete_outline));
    await settle(t);
    await t.tap(find.text('Eşitlemeyi kaldır').last);
    await settle(t);
    expect(sync.calls, ['cancel', 'auto:1:true', 'remove:1']);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('toplu silme sorulur', (t) async {
    sync.folders = [folder(error: 'mass_delete', ask: 12)];
    await pump(t);
    expect(find.textContaining('12 dosya silinmiş'), findsOneWidget);
    expect(find.text('Şimdi eşitle'), findsNothing);
    await t.tap(find.text('Geri kopyala'));
    await settle(t);
    await t.tap(find.text('Karşıda da çöpe taşı'));
    await settle(t);
    expect(sync.calls, ['run:1:restore', 'run:1:mass']);
  });

  test('platform kaydı ve olayı okunur', () {
    final f = SyncFolder.fromJson({
      'id': '1', 'local': '/a', 'remote': r'D:\a', 'auto': true, 'lastAt': 0, //
      'sent': 0, 'received': 0, 'trashed': 0, 'conflicts': 0, 'failed': 0,
      'skipped': 0, 'error': null, 'ask': 0,
    });
    expect((f.auto, f.lastAt), (true, null));
    expect(SyncStatus.fromEvent(null), isNull);
    expect(
      SyncStatus.fromEvent({
        'id': '1', 'total': 2, 'done': 1, 'name': 'x', 'fraction': 0, //
        'finished': false,
      })?.done,
      1,
    );
  });
}
