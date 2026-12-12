import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_mobile/app.dart';
import 'package:rc_ui/rc_ui.dart';

class _Store implements PairedAgentStore {
  @override
  Future<List<PairedAgent>> load() async => [...agents];
  @override
  Future<void> save(List<PairedAgent> agents) async {}
  _Store([this.agents = const []]);
  final List<PairedAgent> agents;
  @override
  Future<String> clientId() async => 'c';
  @override
  Future<String?> clientName() async => null;
  @override
  Future<void> setClientName(String name) async {}
}

/// Bağlanamayan kapı: panelin uygulamada açıldığını hata ekranıyla gösterir.
class _OfflineGateway implements AgentGateway {
  @override
  Future<AgentSession> open(PairedAgent a) async =>
      throw RcUnreachableException(a.host, a.port);
  @override
  Future<SasSession> beginSas({
    required String host,
    required int port,
    required String code,
  }) => throw UnimplementedError();
  @override
  Future<PairedAgent> pairWithQr(String uri) => throw UnimplementedError();
}

const _pc = PairedAgent(
  deviceId: 'pc-1',
  name: 'Çalışma Masası PC',
  host: '192.168.1.20',
  port: 47800,
  fingerprint: 'aa',
  token: 't',
);

class _Discovery implements AgentDiscovery {
  @override
  Stream<List<DiscoveredAgent>> watch() => Stream.value(const []);
}

void main() {
  testWidgets('app opens devices screen inside ProviderScope', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store()),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
        ],
        child: const RcMobileApp(),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
    // Mobilde QR tarama sunulur.
    await t.tap(find.byTooltip('Cihaz ekle'));
    await t.pumpAndSettle();
    expect(find.text('QR kodu tara'), findsOneWidget);
  });

  testWidgets('eşleşmiş cihaza dokununca panel açılır', (t) async {
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          pairedAgentStoreProvider.overrideWithValue(_Store([_pc])),
          agentDiscoveryProvider.overrideWithValue(_Discovery()),
          agentGatewayProvider.overrideWithValue(_OfflineGateway()),
        ],
        child: const RcMobileApp(),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Çalışma Masası PC'));
    await t.pumpAndSettle();
    expect(find.byType(DevicePanelScreen), findsOneWidget);
    expect(find.text('Cihaza ulaşılamadı'), findsOneWidget);
    expect(find.text('Yeniden bağlan'), findsOneWidget);
  });

  test('manifest declares INTERNET in main', () {
    final m = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(m, contains('android.permission.INTERNET'));
    expect(m, contains('android.permission.CAMERA'));
  });

  test('QR sonucu yalnız rcontrol:// kodlarını kabul eder', () {
    expect(isPairingQr('rcontrol://pair?v=1'), isTrue);
    expect(isPairingQr('https://ornek.com'), isFalse);
    expect(isPairingQr(null), isFalse);
  });
}
