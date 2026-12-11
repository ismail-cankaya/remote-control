import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_mobile/app.dart';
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
  testWidgets('app opens devices screen inside ProviderScope', (t) async {
    await t.pumpWidget(ProviderScope(
      overrides: [
        pairedAgentStoreProvider.overrideWithValue(_Store()),
        agentDiscoveryProvider.overrideWithValue(_Discovery()),
      ],
      child: const RcMobileApp(),
    ));
    await t.pumpAndSettle();
    expect(find.text('Cihazlar'), findsOneWidget);
    expect(find.text('Henüz eşleşmiş cihaz yok'), findsOneWidget);
    // Mobilde QR tarama sunulur.
    await t.tap(find.byTooltip('Cihaz ekle'));
    await t.pumpAndSettle();
    expect(find.text('QR kodu tara'), findsOneWidget);
  });

  test('manifest declares INTERNET in main', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(m, contains('android.permission.INTERNET'));
    expect(m, contains('android.permission.CAMERA'));
  });

  test('QR sonucu yalnız rcontrol:// kodlarını kabul eder', () {
    expect(isPairingQr('rcontrol://pair?v=1'), isTrue);
    expect(isPairingQr('https://ornek.com'), isFalse);
    expect(isPairingQr(null), isFalse);
  });
}
