import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_desktop/app.dart';
import 'package:rc_desktop/this_device/admin_gateway.dart';
import 'package:rc_ui/rc_ui.dart';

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

  test('rc_core bağlı: protokol sürümü 1', () {
    expect(kProtocolVersion, 1);
  });
}
