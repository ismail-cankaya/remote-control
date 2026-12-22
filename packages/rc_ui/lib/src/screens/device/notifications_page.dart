import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/notification_mirror.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../settings/look_settings.dart';

/// Bildirimler (yalnız PC'de, ADR-0039): bu telefon için aç/kapa ve telefonda o an açık olan
/// bildirimler. Kapalıyken telefondan hiçbir içerik istenmez.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final on = ref.watch(
      appPrefsProvider.select((x) => x.mirrorDevices.contains(deviceId)),
    );
    final s = on ? ref.watch(notificationsProvider(deviceId)) : null;
    final message = switch (s?.status) {
      null => l10n.mirrorOffHint,
      NotificationsStatus.noPermission => l10n.notificationsNoPermission,
      NotificationsStatus.unsupported => l10n.notificationsUnsupported,
      NotificationsStatus.ready when s!.items.isEmpty => l10n.noNotifications,
      _ => null,
    };
    return ListView(
      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
      children: [
        for (final w in [
          SettingsGroup(
            children: [
              SwitchRow(
                title: l10n.mirrorSwitch,
                subtitle: l10n.mirrorSwitchHint,
                value: on,
                onChanged: (v) => savePref(
                  context,
                  ref,
                  (x) => x.copyWith(
                    mirrorDevices: v
                        ? {...x.mirrorDevices, deviceId}
                        : ({...x.mirrorDevices}..remove(deviceId)),
                  ),
                ),
              ),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(message),
            )
          else if (s!.status == NotificationsStatus.loading)
            const LinearProgressIndicator()
          else
            for (final n in s.items)
              Padding(
                key: ValueKey(n.key),
                padding: const EdgeInsets.only(bottom: 8),
                child: _NotificationCard(deviceId: deviceId, item: n),
              ),
        ])
          Align(
            key: w.key,
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: w,
            ),
          ),
      ],
    );
  }
}

class _NotificationCard extends ConsumerStatefulWidget {
  const _NotificationCard({required this.deviceId, required this.item});
  final String deviceId;
  final PhoneNotification item;

  @override
  ConsumerState<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends ConsumerState<_NotificationCard> {
  var _busy = false;

  Future<void> _dismiss() async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await ref
          .read(notificationsProvider(widget.deviceId).notifier)
          .dismiss(widget.item.key);
    } catch (e) {
      final fixed =
          e is RcRemoteException &&
          e.data is Map &&
          (e.data! as Map)['reason'] == 'not_clearable';
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            fixed
                ? l10n.notificationNotClearable
                : describeActionError(l10n, e),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _time(BuildContext context, DateTime t) {
    final local = t.toLocal();
    final now = DateTime.now();
    final m = MaterialLocalizations.of(context);
    final clock = m.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: true,
    );
    return DateUtils.isSameDay(local, now)
        ? clock
        : '${m.formatShortMonthDay(local)} $clock';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final n = widget.item;
    final png = ref.watch(
      notificationsProvider(widget.deviceId).select((s) => s.icons[n.package]),
    );
    final fallback = Icon(Icons.notifications_outlined, color: c.muted);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 28,
                  child: png == null
                      ? fallback
                      : Image.memory(
                          png,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => fallback,
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${n.app} · ${_time(context, n.time)}',
                        style: text.bodySmall?.copyWith(color: c.muted),
                      ),
                      if (n.title.isNotEmpty)
                        Text(n.title, style: text.titleSmall),
                      if (n.text.isNotEmpty)
                        Text(
                          n.text,
                          maxLines: 8,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (n.clearable)
              IconButton(
                tooltip: l10n.dismissNotification(
                  n.title.isEmpty ? n.app : n.title,
                ),
                icon: const Icon(Icons.close),
                onPressed: _busy ? null : _dismiss,
              ),
          ],
        ),
      ),
    );
  }
}
