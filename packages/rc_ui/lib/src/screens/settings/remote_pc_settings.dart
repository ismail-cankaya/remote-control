import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/device_admin.dart';
import '../../state/elevation.dart';
import '../../state/providers.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import 'admin_group.dart';
import 'automation_settings.dart';
import 'controllers_settings.dart';
import 'lock_page.dart';

/// Eşleşmiş Windows bilgisayarın kendi ayarları (ADR-0065). Bilgisayara ulaşılamıyorsa ya da
/// sürümü eskiyse yer kaplamaz.
class RemotePcSettings extends ConsumerStatefulWidget {
  const RemotePcSettings(this.agent, {super.key});
  final PairedAgent agent;

  @override
  ConsumerState<RemotePcSettings> createState() => _RemotePcSettingsState();
}

class _RemotePcSettingsState extends ConsumerState<RemotePcSettings> {
  bool _saving = false;

  Future<void> _save({bool? clipboard, bool? bluetooth, int? idle}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final id = widget.agent.deviceId;
    final n = ref.read(deviceSettingsProvider(id).notifier);
    await saveSetting(
      context,
      () => withAdminMode(
        context,
        id,
        () => n.change(
          allowClipboard: clipboard,
          allowBluetooth: bluetooth,
          elevationIdleMinutes: idle,
        ),
      ),
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.agent.deviceId;
    // Ayar sayfası kapalı bilgisayara bağlanmayı denemesin.
    if (!switch (ref.watch(presenceProvider(id))) {
      Presence.connected ||
      Presence.onNetwork ||
      Presence.bluetoothConnected => true,
      _ => false,
    }) {
      return const SizedBox.shrink();
    }
    if (widget.agent.platform == 'android') return LockRow(widget.agent);
    final s = ref.watch(deviceSettingsProvider(id)).value;
    if (s == null) {
      // 3.0 ve 3.1 ajan
      return AdminModeActivity(
        deviceId: id,
        child: AdminModeGroup(deviceId: id),
      );
    }
    final l10n = RcLocalizations.of(context);
    final active = ref.watch(
      elevationProvider(id).select((e) => e?.active == true),
    );
    return AdminModeActivity(
      deviceId: id,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminModeGroup(deviceId: id),
          SettingsGroup(
            title: l10n.remotePcSettings,
            children: [
              if (s.allowClipboard case final v?)
                SwitchRow(
                  title: l10n.allowClipboard,
                  subtitle: l10n.allowClipboardHint,
                  value: v,
                  onChanged: _saving ? null : (v) => _save(clipboard: v),
                ),
              if (s.allowBluetooth case final v?)
                SwitchRow(
                  title: l10n.allowBluetooth,
                  subtitle: l10n.allowBluetoothHint,
                  value: v,
                  onChanged: _saving ? null : (v) => _save(bluetooth: v),
                ),
              if (s.elevationIdleMinutes case final idle?)
                ChoiceRow<int>(
                  title: l10n.elevationIdle,
                  subtitle: l10n.elevationIdleHint,
                  options: {
                    for (final m in {5, 10, 15, 30, 60, idle})
                      m: l10n.elevationIdleMinutes(m),
                  },
                  value: idle,
                  onChanged: (m) {
                    if (m != idle) _save(idle: m);
                  },
                ),
              if (s.strictMode case final on?)
                SettingRow(
                  title: l10n.strictMode,
                  subtitle: l10n.strictModeOnPc,
                  end: Text(on ? l10n.settingOn : l10n.settingOff),
                ),
              if (!active)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.remotePcSettingsHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          LockRow(widget.agent),
          PairedControllers(agent: widget.agent),
          AutomationSettings(deviceId: id),
        ],
      ),
    );
  }
}
