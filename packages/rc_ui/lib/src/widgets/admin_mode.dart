import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import '../screens/error_text.dart';
import '../screens/this_device/admin_gateway.dart';
import '../state/device_lock.dart';
import '../state/elevation.dart';
import '../state/phone_approval.dart';
import 'locked_dialog.dart';
import 'settings_group.dart';

/// Yönetici Modu kapalıysa onay penceresini açar. Açıksa ya da onaylanırsa true.
/// [title]: onaylanacak iş; yoksa genel başlık. [deviceId]: uzaktaki bilgisayar; telefonda parola
/// yerine parmak izi sorulabilir (ADR-0114).
Future<bool> openElevation(
  BuildContext context,
  ElevationApi api, {
  String? title,
  String? deviceId,
}) async {
  final l10n = RcLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  String? error;
  try {
    final st = await api.status();
    if (st.active) return true;
    if (!context.mounted) return false;
    if (st.permit) {
      await api.begin();
      return true;
    }
    if (st.lockedBy case final by?) {
      final gw = ProviderScope.containerOf(
        context,
        listen: false,
      ).read(adminGatewayProvider).value;
      if (gw is LockGateway &&
          identical((gw as ElevationGateway).elevation, api)) {
        return await showLockedDialog(
          context,
          by,
          api,
          (gw as LockGateway).lock,
        );
      }
    }
    final approval = PhoneApproval.of(
      ProviderScope.containerOf(context, listen: false),
      deviceId,
      api,
      st,
    );
    if (approval != null && st.key == true) {
      if (await approval.begin(l10n, title)) return true;
      if (!context.mounted) return false;
    }
    final (ok, err) = await showElevationDialog(
      context,
      method: st.method,
      accountRequired: st.accountRequired,
      parentPassword: st.parentPassword,
      notice: st.notice,
      lockedBy: st.lockedBy,
      title: title,
      hint: approval == null ? null : l10n.fingerOnce,
      elevate: (pw, account) async {
        await api.begin(password: pw, account: account);
        if (approval != null && pw != null) {
          try {
            await approval.introduce(pw, account);
          } catch (
            _
          ) {} // iş onaylandı; parmak izi bir sonraki parolada yeniden denenir
        }
      },
    );
    if (ok) return true;
    // Parola penceresi hatayı kendi gösterdi; bilgisayardaki sorunun sonucu burada yazılır.
    if (st.method == ElevationMethod.prompt && !st.accountRequired) {
      error = err;
    }
  } catch (e) {
    error = describeElevationError(l10n, e);
  }
  if (error != null) {
    messenger?.showSnackBar(SnackBar(content: Text(error)));
  }
  return false;
}

/// [op] Yönetici Modu isterse onay penceresini açar ve bir kez yeniden dener. Vazgeçilirse
/// ilk hata fırlatılır.
Future<T> withElevation<T>(
  BuildContext context,
  ElevationApi? Function() api,
  Future<T> Function() op, {
  String? title,
  String? deviceId,
}) async {
  // İşlem sürerken sayfa değişebilir; pencere kök gezginde açılır.
  final nav = Navigator.of(context, rootNavigator: true);
  try {
    return await withPhoneLock(context, op);
  } on RcRemoteException catch (e) {
    final a = api();
    if (e.reason != 'admin_required' || a == null || !nav.mounted) rethrow;
    final ok = await openElevation(
      nav.context,
      a,
      title: title,
      deviceId: deviceId,
    );
    if (!ok) rethrow;
  }
  return op();
}

/// [deviceId]'deki bilgisayarın Yönetici Modu işlemleri; null: bu bilgisayar.
ElevationApi? elevationApiOf(BuildContext context, String? deviceId) {
  final c = ProviderScope.containerOf(context, listen: false);
  return _apiOf(c, deviceId);
}

ElevationApi? _apiOf(ProviderContainer c, String? deviceId) {
  if (deviceId != null) return c.read(elevationProvider(deviceId).notifier).api;
  final gw = c.read(adminGatewayProvider).value;
  return gw is ElevationGateway ? (gw as ElevationGateway).elevation : null;
}

/// [withElevation], bu bilgisayarın servisi için.
Future<T> withLocalElevation<T>(
  BuildContext context,
  Future<T> Function() op, {
  String? title,
}) => withAdminMode(context, null, op, title: title);

/// [withElevation], [deviceId]'deki bilgisayar için; null: bu bilgisayar.
Future<T> withAdminMode<T>(
  BuildContext context,
  String? deviceId,
  Future<T> Function() op, {
  String? title,
}) {
  final c = ProviderScope.containerOf(context, listen: false);
  return withElevation(
    context,
    () => _apiOf(c, deviceId),
    op,
    title: title,
    deviceId: deviceId,
  );
}

String adminModeLeft(RcLocalizations l10n, Duration d) => d.inSeconds < 60
    ? l10n.adminModeSecondsLeft(d.inSeconds)
    : l10n.adminModeMinutesLeft((d.inSeconds / 60).ceil());

/// "Yönetici Modu" anahtarı ve kalan süre; desteklenmiyorsa yer kaplamaz.
class AdminModeRow extends ConsumerStatefulWidget {
  const AdminModeRow({super.key, required this.deviceId});

  /// null: bu bilgisayar.
  final String? deviceId;

  @override
  ConsumerState<AdminModeRow> createState() => _AdminModeRowState();
}

class _AdminModeRowState extends ConsumerState<AdminModeRow> {
  bool _busy = false;

  Future<void> _change(bool on) async {
    final n = ref.read(elevationProvider(widget.deviceId).notifier);
    final api = n.api;
    if (_busy || api == null) return;
    setState(() => _busy = true);
    if (on) {
      await openElevation(context, api, deviceId: widget.deviceId);
    } else {
      final l10n = RcLocalizations.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await n.end();
      } catch (e) {
        messenger?.showSnackBar(
          SnackBar(content: Text(describeActionError(l10n, e))),
        );
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = ref.watch(elevationProvider(widget.deviceId));
    if (st == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return SwitchRow(
      title: l10n.adminMode,
      subtitle: st.active
          ? adminModeLeft(l10n, st.remaining)
          : widget.deviceId == null
          ? l10n.adminModeLocalHint
          : l10n.adminModeHint,
      value: st.active,
      onChanged: _busy ? null : _change,
    );
  }
}

/// İçindeki her dokunuş Yönetici Modu süresini tazeler.
class AdminModeActivity extends ConsumerWidget {
  const AdminModeActivity({
    super.key,
    required this.deviceId,
    required this.child,
  });
  final String? deviceId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) =>
        ref.read(elevationProvider(deviceId).notifier).touch(),
    child: child,
  );
}
