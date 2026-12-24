import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../state/agent_session.dart';
import '../../state/app_prefs.dart';
import '../../state/apps_providers.dart';
import '../../state/panel_providers.dart';
import '../error_text.dart';
import '../settings/look_settings.dart';

/// Kapatma isteğinden sonra pencerenin hâlâ açık olup olmadığına bakılana dek geçen süre.
const kCloseCheckDelay = Duration(milliseconds: 1500);

/// Bir cihazın uygulama ve pencere eylemleri; Uygulamalar sayfası ve Genel bakış kutusu
/// ortak kullanır. Sonuç bildirimle gösterilir, açık pencereler ardından yenilenir.
class AppActions {
  AppActions(
    this.context,
    this.ref,
    this.deviceId, {
    required this.offerScreen,
  });
  final BuildContext context;
  final WidgetRef ref;
  final String deviceId;

  /// Bildirimde "Ekranı aç" düğmesi olsun mu (telefonda).
  final bool offerScreen;

  RcLocalizations get _l10n => RcLocalizations.of(context);

  /// Açma isteği başarılıysa true.
  Future<bool> launch(AppInfo app) async {
    final guard = ref.read(launchGuardProvider);
    final key = '$deviceId\n${app.id}';
    if (!guard.begin(key)) return false;
    final ok = await _run(
      (s) => s.launchApp(app.id),
      success: _l10n.appLaunching(app.name),
      gone: _l10n.appGone(app.name),
      onGone: () => ref.read(appsProvider(deviceId).notifier).refresh(),
    );
    guard.end(key, ok: ok);
    if (context.mounted) ref.invalidate(windowsProvider(deviceId));
    return ok;
  }

  Future<bool> activate(WindowInfo w) async {
    final ok = await _run(
      (s) => s.activateWindow(w.id),
      success: _l10n.windowActivated(w.title),
      gone: _l10n.windowGone(w.title),
    );
    if (context.mounted) ref.invalidate(windowsProvider(deviceId));
    return ok;
  }

  /// Kapatma isteği gönderir; pencere bir süre sonra hâlâ açıksa bunu yazar.
  Future<void> close(WindowInfo w) async {
    final ok = await _run(
      (s) => s.closeWindow(w.id),
      gone: _l10n.windowGone(w.title),
    );
    if (!context.mounted) return;
    if (!ok) return ref.invalidate(windowsProvider(deviceId));
    await Future<void>.delayed(kCloseCheckDelay);
    if (!context.mounted) return;
    try {
      final now = await ref.refresh(windowsProvider(deviceId).future);
      if (!context.mounted || !now.any((x) => x.id == w.id)) return;
      _show(_l10n.windowStillOpen(w.title), screen: true);
    } catch (_) {
      // Liste alınamadı; hata sayfada görünür.
    }
  }

  Future<void> togglePin(AppInfo app) async {
    final now = ref.read(appPrefsProvider).pinnedApps[deviceId] ?? const [];
    final pinned = now.contains(app.id);
    var keep = now;
    if (!pinned && now.length >= kMaxPinnedApps) {
      // Kaldırılmış uygulamaların kaydı yer tutmasın.
      final apps = ref.read(appsProvider(deviceId)).value;
      if (apps != null && apps.ready) {
        final ids = {for (final a in apps.apps) a.id};
        keep = [
          for (final id in now)
            if (ids.contains(id)) id,
        ];
      }
      if (keep.length >= kMaxPinnedApps) {
        return _show(_l10n.pinLimit(kMaxPinnedApps));
      }
    }
    await savePref(
      context,
      ref,
      (p) => p.copyWith(
        pinnedApps: {
          ...p.pinnedApps,
          deviceId: [
            for (final id in keep)
              if (id != app.id) id,
            if (!pinned) app.id,
          ],
        },
      ),
    );
  }

  Future<bool> _run(
    Future<void> Function(AgentSession s) action, {
    required String gone,
    VoidCallback? onGone,
    String? success,
  }) async {
    final s = ref.read(agentSessionProvider(deviceId)).value;
    if (s == null) return false;
    try {
      await action(s);
      if (context.mounted && success != null) _show(success, screen: true);
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      // Kimlik eskimiş: pencere kapanmış ya da uygulama kaldırılmış.
      if (e is RcRemoteException && e.code == RcErrorCode.invalidParams) {
        _show(gone);
        onGone?.call();
      } else {
        _show(describeActionError(_l10n, e));
      }
      return false;
    }
  }

  void _show(String text, {bool screen = false}) {
    final canOpen =
        screen &&
        offerScreen &&
        ref.read(capabilitiesProvider(deviceId)).value?.of(Cap.screenView) ==
            CapabilityState.available;
    final nav = ref.read(navProvider.notifier);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text, maxLines: 3, overflow: TextOverflow.ellipsis),
          // Düğmeli bildirim de kendiliğinden kapanır.
          persist: false,
          action: canOpen
              ? SnackBarAction(
                  label: _l10n.openScreen,
                  onPressed: () => nav.openSection(DeviceSection.screen),
                )
              : null,
        ),
      );
  }
}
