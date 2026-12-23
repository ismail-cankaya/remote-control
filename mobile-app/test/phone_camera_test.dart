import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_mobile/agent_channel_gateway.dart';
import 'package:rc_mobile/agent_header.dart';
import 'package:rc_mobile/phone_camera.dart';
import 'package:rc_ui/rc_ui.dart';

class _Camera implements PhoneCamera {
  _Camera(this.current);
  PhoneCameraState current;
  final _ctl = StreamController<PhoneCameraState>.broadcast();
  final calls = <String>[];
  var result = PhoneCameraStart.ok;
  Object? configureError;

  void emit(PhoneCameraState s) => _ctl.add(current = s);

  @override
  Stream<PhoneCameraState> get states async* {
    yield current;
    yield* _ctl.stream;
  }

  @override
  Future<PhoneCameraStart> start({
    required PairedClient pc,
    required CameraFacing facing,
    required CameraResolution resolution,
    required int rotation,
  }) async {
    calls.add(
      'start:${pc.clientId}:${facing.name}:${resolution.wire}:$rotation',
    );
    return result;
  }

  @override
  Future<void> configure({
    required CameraFacing facing,
    required CameraResolution resolution,
    required int rotation,
  }) async {
    calls.add('configure:${facing.name}:${resolution.wire}:$rotation');
    if (configureError case final e?) throw e;
  }

  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> openSettings() async => calls.add('settings');
}

PairedClient _client(String id, String name, [String platform = 'windows']) =>
    PairedClient(
      clientId: id,
      name: name,
      platform: platform,
      pairedAt: DateTime(2026),
      lastSeenAt: DateTime(2026),
    );

const _both = {CameraFacing.front, CameraFacing.back};

void main() {
  Future<void> open(
    WidgetTester t,
    _Camera camera, {
    List<PairedClient>? clients,
    bool running = true,
  }) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          initialAppPrefsProvider.overrideWithValue(const AppPrefs()),
          phoneCameraProvider.overrideWithValue(camera),
          agentStatusProvider.overrideWith(
            (ref) async =>
                AgentStatus(running: running, port: 47800, connections: 0),
          ),
          pairedClientsProvider.overrideWith(
            (ref) async =>
                clients ??
                [
                  _client('tel', 'Tablet', 'android'),
                  _client('pc', 'Salon PC'),
                ],
          ),
        ],
        child: const RcApp(home: Scaffold(body: PhoneCameraRow())),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Telefonu kamera yap'));
    await t.pumpAndSettle();
  }

  testWidgets('kapalı açılır; seçimlerle başlar ve durur', (t) async {
    final cam = _Camera(const PhoneCameraState(facings: _both));
    await open(t, cam);
    expect(cam.calls, isEmpty, reason: 'ekranı açmak kamerayı başlatmaz');
    expect(find.text('Salon PC'), findsOneWidget);
    expect(find.text('Tablet'), findsNothing);
    await t.tap(find.text('Arka'));
    await t.tap(find.text('1080p'));
    await t.pumpAndSettle();
    await t.tap(find.text('Döndür'));
    await t.pumpAndSettle();
    expect(find.text('90°'), findsOneWidget);
    expect(cam.calls, isEmpty);
    await t.tap(find.text('Kamerayı başlat'));
    await t.pumpAndSettle();
    expect(cam.calls, ['start:pc:back:1080p:90']);

    cam.emit(
      const PhoneCameraState(
        facings: _both,
        phase: PhoneCameraPhase.ready,
        clientId: 'pc',
        facing: CameraFacing.back,
        resolution: CameraResolution.fullHd,
        rotation: 90,
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Salon PC bekleniyor'), findsOneWidget);
    await t.tap(find.text('Ön'));
    await t.pumpAndSettle();
    expect(cam.calls.last, 'configure:front:1080p:90');
    await t.tap(find.text('Kamerayı durdur'));
    await t.pumpAndSettle();
    expect(cam.calls.last, 'stop');
  });

  testWidgets('birden çok bilgisayarda seçilen kullanılır', (t) async {
    final cam = _Camera(const PhoneCameraState(facings: _both));
    await open(t, cam, clients: [_client('a', 'Ev'), _client('b', 'İş')]);
    await t.tap(find.text('İş'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kamerayı başlat'));
    await t.pumpAndSettle();
    expect(cam.calls, ['start:b:front:720p:0']);
  });

  testWidgets('izin verilmezse nedeni ve ayarlar', (t) async {
    final cam = _Camera(const PhoneCameraState(facings: _both))
      ..result = PhoneCameraStart.permission;
    await open(t, cam);
    await t.tap(find.text('Kamerayı başlat'));
    await t.pumpAndSettle();
    expect(find.textContaining('Kamera izni olmadan'), findsOneWidget);
    await t.tap(find.text('Ayarları aç'));
    expect(cam.calls.last, 'settings');
  });

  testWidgets('bilgisayar yoksa, uzaktan kontrol kapalıysa başlatılamaz', (
    t,
  ) async {
    await open(
      t,
      _Camera(const PhoneCameraState(facings: _both)),
      clients: const [],
    );
    expect(find.textContaining('Eşleşmiş bilgisayar yok'), findsOneWidget);
    expect(find.text('Kamerayı başlat'), findsNothing);
    await t.pumpWidget(const SizedBox());
    await open(t, _Camera(const PhoneCameraState()), running: false);
    expect(find.textContaining('Erişim ayarlarından'), findsOneWidget);
  });

  testWidgets('tek kamerada seçim yok, o kullanılır; bitiş nedeni yazar', (
    t,
  ) async {
    final cam = _Camera(
      const PhoneCameraState(facings: {CameraFacing.back}, ended: 'timeout'),
    );
    await open(t, cam);
    expect(find.text('Ön'), findsNothing);
    expect(find.textContaining('5 dakika'), findsOneWidget);
    await t.tap(find.text('Kamerayı başlat'));
    await t.pumpAndSettle();
    expect(cam.calls, ['start:pc:back:720p:0']);
  });

  test('Kotlin durumunu çözer', () {
    final s = PhoneCameraState.fromMap(const {
      'facings': ['back'],
      'phase': 'streaming',
      'clientId': 'c',
      'facing': 'back',
      'resolution': '1080p',
      'rotation': 270,
      'ended': null,
    });
    expect(s.phase, PhoneCameraPhase.streaming);
    expect(s.facings, {CameraFacing.back});
    expect((s.resolution, s.rotation), (CameraResolution.fullHd, 270));
  });
}
