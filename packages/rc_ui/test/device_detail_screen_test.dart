import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

void main() {
  final a = agent('pc-1');

  testWidgets('device detail shows info', (t) async {
    final gw = FakeGateway(
      info: const DeviceInfo(
        deviceId: 'pc-1',
        deviceName: 'Çalışma Masası PC',
        platform: 'windows',
        osVersion: 'Windows 11 Pro (26200)',
        appVersion: '0.1.0',
      ),
    );
    await t.pumpWidget(
      app(
        DeviceDetailScreen(agent: a),
        store: FakeStore([a]),
        gateway: gw,
      ),
    );
    await settle(t);
    expect(find.text('Windows 11 Pro (26200)'), findsOneWidget);
    expect(find.text('0.1.0'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsOneWidget);
  });

  testWidgets(
    'pin mismatch shows identity-changed warning and does not retry',
    (t) async {
      final gw = FakeGateway(
        infoError: const RcPinMismatchException('aa', 'bb'),
      );
      await t.pumpWidget(
        app(
          DeviceDetailScreen(agent: a),
          store: FakeStore([a]),
          gateway: gw,
        ),
      );
      await settle(t);
      await t.pump(const Duration(seconds: 30));
      await settle(t);
      expect(
        find.text(
          'Cihazın kimliği değişti — güvenlik için bağlanılmadı. Cihazı kaldırıp yeniden eşleştirin.',
        ),
        findsOneWidget,
      );
      expect(find.text('Tekrar dene'), findsNothing);
      expect(gw.infoCalls, 1);
    },
  );

  testWidgets('unreachable shows error, no endless spinner', (t) async {
    final gw = FakeGateway(
      infoError: const RcUnreachableException('192.168.1.20', 47800),
      infoDelay: const Duration(seconds: 2),
    );
    await t.pumpWidget(
      app(
        DeviceDetailScreen(agent: a),
        store: FakeStore([a]),
        gateway: gw,
      ),
    );
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await settle(t);
    expect(find.text('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  testWidgets('token rejected shows revoked message', (t) async {
    final gw = FakeGateway(infoError: const RcPairingException('revoked'));
    final store = FakeStore([a]);
    await t.pumpWidget(
      app(
        DeviceDetailScreen(agent: a),
        store: store,
        gateway: gw,
      ),
    );
    await settle(t);
    expect(find.text('Bu cihazla eşleştirme iptal edilmiş'), findsOneWidget);
    await t.tap(find.text('Cihazı kaldır'));
    await settle(t);
    expect(store.agents, isEmpty);
  });
}
