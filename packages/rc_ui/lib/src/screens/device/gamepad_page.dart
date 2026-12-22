import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:uuid/uuid.dart';

import '../../gamepad/gamepad_screen.dart';
import '../../gamepad/gamepad_session.dart';
import '../../gamepad/layout_editor.dart';
import '../../gamepad/pad_layout.dart';
import '../../gamepad/pad_text.dart';
import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/settings_group.dart';
import '../client_name_dialog.dart';
import '../panel/panel_common.dart' show confirmDialog;
import '../settings/look_settings.dart';
import 'device_page.dart' show SectionBody;

/// Oyun kolu (yalnız telefonda, ADR-0040): sürücünün durumu, düzen seçimi ve kolu açma.
class GamepadPage extends ConsumerWidget {
  const GamepadPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final status = ref.watch(gamepadStatusProvider(deviceId));
    final vibration = ref.watch(appPrefsProvider.select((p) => p.padVibration));
    final layout = ref.watch(selectedPadLayoutProvider);
    final ready =
        status.value?.driver == PadDriver.ready &&
        status.value!.inUse < status.value!.max;

    return SectionBody(
      children: [
        _DriverBox(
          status: status,
          onCheck: () => ref.invalidate(gamepadStatusProvider(deviceId)),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          icon: const Icon(Icons.sports_esports),
          label: Text(l10n.padOpen),
          onPressed: ready
              ? () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          GamepadScreen(deviceId: deviceId, layout: layout),
                    ),
                  );
                  if (context.mounted) {
                    ref.invalidate(gamepadStatusProvider(deviceId));
                  }
                }
              : null,
        ),
        const SizedBox(height: 12),
        Text(
          l10n.padOnlineWarning,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: RcColors.of(context).muted),
        ),
        const SizedBox(height: 20),
        const PadLayoutPicker(),
        SettingsGroup(
          children: [
            SwitchRow(
              title: l10n.padVibration,
              subtitle: l10n.padVibrationHint,
              value: vibration,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(padVibration: v)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Hazır ve kişisel kol düzenleri; seçilen [selectedPadLayoutProvider]'dadır.
class PadLayoutPicker extends ConsumerWidget {
  const PadLayoutPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final custom = ref.watch(appPrefsProvider.select((p) => p.padLayouts));
    final layout = ref.watch(selectedPadLayoutProvider);
    return RadioGroup<String>(
      groupValue: layout.id,
      onChanged: (id) {
        if (id == null) return;
        savePref(context, ref, (p) => p.copyWith(padLayoutId: id));
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(
            title: l10n.padProfiles,
            children: [
              for (final p in PadProfile.values)
                RadioListTile<String>(
                  value: p.name,
                  title: Text(padProfileName(l10n, p)),
                  subtitle: Text(padProfileHint(l10n, p)),
                ),
            ],
          ),
          SettingsGroup(
            title: l10n.padMine,
            children: [
              if (custom.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l10n.padMineEmpty),
                ),
              for (final l in custom)
                RadioListTile<String>(
                  value: l.id,
                  title: Text(l.name!),
                  subtitle: Text(padProfileName(l10n, l.profile)),
                  secondary: _LayoutMenu(layout: l),
                ),
              NavRow(
                icon: Icons.copy,
                title: l10n.padCopy,
                value: padLayoutName(l10n, layout),
                onTap: () => _copy(context, ref, layout),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copy(
    BuildContext context,
    WidgetRef ref,
    PadLayout from,
  ) async {
    final l10n = RcLocalizations.of(context);
    final name = await showNameDialog(
      context,
      title: l10n.padCopyTitle,
      hint: l10n.padCopyHint,
      initial: '',
    );
    if (name == null || !context.mounted) return;
    final next = from.copyWith(id: const Uuid().v4(), name: name.trim());
    final ok = await savePref(
      context,
      ref,
      (p) =>
          p.copyWith(padLayouts: [...p.padLayouts, next], padLayoutId: next.id),
    );
    if (ok && context.mounted) await _edit(context, next);
  }
}

final selectedPadLayoutProvider = Provider<PadLayout>((ref) {
  final (id, custom) = ref.watch(
    appPrefsProvider.select((p) => (p.padLayoutId, p.padLayouts)),
  );
  return padLayoutById(id, custom);
});

Future<void> _edit(BuildContext context, PadLayout l) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => LayoutEditorScreen(layout: l)));

class _LayoutMenu extends ConsumerWidget {
  const _LayoutMenu({required this.layout});
  final PadLayout layout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return PopupMenuButton<VoidCallback>(
      tooltip: l10n.padMore(layout.name!),
      onSelected: (f) => f(),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: () => _edit(context, layout),
          child: Text(l10n.padEdit),
        ),
        PopupMenuItem(
          value: () => _delete(context, ref),
          child: Text(l10n.padDelete),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.padDeleteTitle(layout.name!),
      body: l10n.padDeleteBody,
      confirmLabel: l10n.padDelete,
    );
    if (!ok || !context.mounted) return;
    await savePref(
      context,
      ref,
      (p) => p.copyWith(
        padLayouts: [
          for (final x in p.padLayouts)
            if (x.id != layout.id) x,
        ],
      ),
    );
  }
}

/// Sürücü hazır mı; değilse nedeni ve ne yapılacağı.
class _DriverBox extends StatelessWidget {
  const _DriverBox({required this.status, required this.onCheck});
  final AsyncValue<GamepadStatus> status;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    if (status.isLoading) {
      return const RcBox(child: LinearProgressIndicator());
    }
    final s = status.value;
    if (s == null) {
      return _box(l10n, describePadError(l10n, status.error!), const []);
    }
    return switch (s.driver) {
      PadDriver.ready when s.inUse >= s.max => _box(
        l10n,
        l10n.padLimit(s.max),
        const [],
      ),
      PadDriver.ready => RcBox(
        icon: Icons.check_circle_outline,
        title: l10n.padDriverReady,
        subtitle: switch (s.backend) {
          'viiper' => 'VIIPER',
          'vigem' => 'ViGEmBus',
          _ => null,
        },
      ),
      PadDriver.missing => _box(l10n, l10n.padDriverMissing, [
        Text(l10n.padDriverMissingHint),
        const SelectableText('1. github.com/vadimgrn/usbip-win2'),
        const SelectableText('2. github.com/Alia5/VIIPER'),
        Text(l10n.padDriverMissingOld),
        const SelectableText('github.com/nefarius/ViGEmBus'),
        Text(l10n.padDriverMissingSteps),
      ]),
      PadDriver.error => _box(l10n, l10n.padDriverError, [
        Text(switch (s.problem) {
          'exposed' => l10n.padDriverExposed,
          'no_session' => l10n.padDriverNoSession,
          _ => l10n.padDriverErrorHint,
        }),
      ]),
    };
  }

  Widget _box(RcLocalizations l10n, String title, List<Widget> lines) => RcBox(
    icon: Icons.info_outline,
    title: title,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final w in lines)
          Padding(padding: const EdgeInsets.only(top: 8), child: w),
        const SizedBox(height: 12),
        SoftButton(
          label: l10n.padCheckAgain,
          icon: Icons.refresh,
          onPressed: onCheck,
        ),
      ],
    ),
  );
}
