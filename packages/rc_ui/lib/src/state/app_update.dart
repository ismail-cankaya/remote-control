import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_prefs.dart';

/// [AppUpdater.install] sonucu. `started`: kurulum paketi başladı, uygulama kapanacak;
/// `waiting`: Android'in onay penceresi açık; `permission`: yükleme izni istendi.
enum UpdateResult {
  started,
  waiting,
  permission,
  cancelled,
  offline,
  missing,
  untrusted,
  busy,
  unsupported,
  failed,
}

/// Sorulan sürümün ya da süren güncellemenin durumu.
@immutable
class UpdateInfo {
  const UpdateInfo({
    required this.current,
    this.latest,
    this.notes = const {},
    this.reason,
    this.checked = false,
    this.running = false,
    this.percent,
    this.failedTarget,
  });

  final String current;

  /// Yalnız kuruludan yeniyse.
  final String? latest;

  /// Dil kodu → yenilikler.
  final Map<String, String> notes;

  /// Sorulamadıysa nedeni ([UpdateResult] adlarından biri).
  final UpdateResult? reason;

  /// Sürüm sayfasına bakıldı.
  final bool checked;
  final bool running;

  /// İndirme yüzdesi; inmiyorsa null.
  final int? percent;

  /// Son denemede geçilemeyen sürüm (yalnız Windows).
  final String? failedTarget;
}

/// Bu cihazdaki uygulamayı güncelleyen taraf (ADR-0094); uygulamalar override eder. Uzaktaki bir
/// cihazı güncelleyen metot yoktur.
abstract interface class AppUpdater {
  /// Yayımlanmış sürümü sorar; bu kurulum güncellenemiyorsa (geliştirme derlemesi) null.
  Future<UpdateInfo?> check();

  /// Süren ya da son güncelleme; ağa çıkmaz.
  Future<UpdateInfo?> state();

  Future<UpdateResult> install();
}

/// null: uygulama kendini güncelleyemez.
final appUpdaterProvider = Provider<AppUpdater?>((_) => null);

/// Kendiliğinden denetleme aralığı.
const kUpdateInterval = Duration(hours: 24);

/// Son denetim. Ayar açıksa açılışta ve günde bir kez kendiliğinden sorulur; kapalıysa yalnız
/// [UpdateNotifier.check] sorar.
class UpdateNotifier extends AsyncNotifier<UpdateInfo?> {
  @override
  Future<UpdateInfo?> build() async {
    final updater = ref.watch(appUpdaterProvider);
    final auto = ref.watch(appPrefsProvider.select((p) => p.updateCheck));
    if (updater == null) return null;
    if (!auto) return updater.state();
    final timer = Timer(kUpdateInterval, ref.invalidateSelf);
    ref.onDispose(timer.cancel);
    return _ask(updater);
  }

  static Future<UpdateInfo?> _ask(AppUpdater u) async {
    final last = await u.state();
    final now = await u.check();
    if (now == null) return last;
    return UpdateInfo(
      current: now.current,
      latest: now.latest,
      notes: now.notes,
      reason: now.reason,
      checked: true,
      failedTarget: last?.failedTarget,
    );
  }

  /// Elle denetleme.
  Future<void> check() async {
    final updater = ref.read(appUpdaterProvider);
    if (updater == null || state.isLoading) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _ask(updater));
  }
}

final updateProvider = AsyncNotifierProvider<UpdateNotifier, UpdateInfo?>(
  UpdateNotifier.new,
  retry: (_, _) => null,
);

/// "Sonra" denmiş sürüm: uygulama kapanana kadar listede hatırlatılmaz.
class UpdateSnooze extends Notifier<String?> {
  @override
  String? build() => null;
  void snooze(String version) => state = version;
}

final updateSnoozeProvider = NotifierProvider<UpdateSnooze, String?>(
  UpdateSnooze.new,
);
