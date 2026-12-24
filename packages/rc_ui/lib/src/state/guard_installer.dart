import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:netguard_ui/netguard_ui.dart';

/// Güvenlik ağı motorunu bu cihaza kuran taraf (ADR-0088); uygulamalar override eder.
final guardInstallerProvider = Provider<GuardInstaller?>((_) => null);

/// Motoru bu cihazdan kaldıran taraf (ADR-0089); [GuardInstaller] ile birlikte uygulanır.
abstract interface class GuardRemover {
  /// false: vazgeçildi ya da yapılamadı. Android'de onay penceresi açılınca döner.
  Future<bool> uninstall();
}

/// Bu cihazdaki kurulum; null: uygulamadan kurulamaz.
final guardSetupProvider = FutureProvider.autoDispose<GuardSetup?>(
  (ref) async => ref.watch(guardInstallerProvider)?.state(),
  retry: (_, _) => null,
);
