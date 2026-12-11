import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';
import 'package:rc_desktop/this_device/admin_gateway.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';

class _Store implements PairedAgentStore {
  @override
  Future<List<PairedAgent>> load() async => [];
  @override
  Future<void> save(List<PairedAgent> agents) async {}
  @override
  Future<String> clientId() async => 'c';
}

class _Discovery implements AgentDiscovery {
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(const []);
}

void main() {
  testWidgets(
    'uygulama Cihazlar ekranıyla açılır, Bu cihaz sekmesine geçilir',
    (t) async {
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pairedAgentStoreProvider.overrideWithValue(_Store()),
            agentDiscoveryProvider.overrideWithValue(_Discovery()),
            adminGatewayProvider.overrideWith(
              (ref) => throw const RcUnreachableException('127.0.0.1', 47801),
            ),
          ],
          child: const RcDesktopApp(),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
      await t.tap(find.text('Bu cihaz'));
      await t.pumpAndSettle();
      expect(
        find.text('Servis çalışmıyor veya bu kullanıcının yetkisi yok'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'sekme değişince eşleştirme kaybolmaz; SAS onayı Cihazlar sekmesindeyken de sorulur',
    (t) async {
      final fake = FakeAdmin();
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            pairedAgentStoreProvider.overrideWithValue(_Store()),
            agentDiscoveryProvider.overrideWithValue(_Discovery()),
            adminGatewayProvider.overrideWith((ref) async => fake),
          ],
          child: const RcDesktopApp(),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Bu cihaz'));
      await t.pumpAndSettle();
      await t.tap(find.text('Yeni cihaz eşleştir'));
      await t.pumpAndSettle();
      expect(find.text('042 684'), findsOneWidget);

      await t.tap(find.text('Cihazlar').first);
      await t.pumpAndSettle();
      fake.events_.add(
        const RcEvent('admin.pairing.sasPending', {
          'sas': '625120',
          'clientName': 'Tablet',
          'platform': 'android',
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('Telefondaki kod ile aynı mı?'), findsOneWidget);
      await t.tap(find.text('Reddet'));
      await t.pumpAndSettle();
      expect(fake.calls, contains('decide false'));

      await t.tap(find.text('Bu cihaz'));
      await t.pumpAndSettle();
      expect(find.text('042 684'), findsOneWidget); // oturum hâlâ açık
    },
  );

  test('rc_core bağlı: protokol sürümü 1', () {
    expect(kProtocolVersion, 1);
  });
}
