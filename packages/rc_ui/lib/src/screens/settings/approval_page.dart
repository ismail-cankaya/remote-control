import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../screen/elevation_dialog.dart';
import '../../state/app_prefs.dart';
import '../../state/elevation.dart';
import '../../state/panel_providers.dart';
import '../../state/phone_approval.dart';
import '../../state/providers.dart';
import '../../state/quick_approver.dart';
import '../../widgets/settings_group.dart';
import '../balance_page.dart' show balanceComputers;
import 'look_settings.dart';

/// Ayarlar → Uygulama'daki "Parmak iziyle onay" satırı (ADR-0114); yalnız telefonda.
class ApprovalGroup extends ConsumerWidget {
  const ApprovalGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(quickApproverProvider) == null) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      title: l10n.fingerGroup,
      children: [
        NavRow(
          title: l10n.fingerTitle,
          subtitle: l10n.fingerRowHint,
          value: switch (ref.watch(
            appPrefsProvider.select((p) => p.approveBy),
          )) {
            ApproveBy.off => l10n.fingerOff,
            ApproveBy.any => l10n.fingerAny,
            ApproveBy.fingerprint => l10n.fingerOnly,
          },
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const ApprovalPage())),
        ),
      ],
    );
  }
}

typedef _Abilities = ({bool ready, bool fingerprint, bool pin});

final _abilitiesProvider = FutureProvider.autoDispose<_Abilities>((ref) async {
  final a = ref.watch(quickApproverProvider);
  const none = (ready: false, fingerprint: false, pin: false);
  if (a == null) return none;
  try {
    return (
      ready: await a.available(),
      fingerprint: await a.fingerprint(),
      pin: await a.pin(),
    );
  } on QuickApproverException {
    return none;
  }
});

/// Parola yerine parmak izi: anahtar, onay yolu ve bilgisayarlar.
class ApprovalPage extends ConsumerStatefulWidget {
  const ApprovalPage({super.key});

  @override
  ConsumerState<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends ConsumerState<ApprovalPage> {
  bool _busy = false;

  /// Yol değişince eski anahtarlar geçmez: bilgisayarlar parolayı bir kez daha sorar.
  Future<void> _set(ApproveBy by) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final was = container.read(appPrefsProvider).approveBy;
    if (_busy || was == by) return;
    setState(() => _busy = true);
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    // Kapalıyken duran anahtar 7.6.0 öncesinden kalmadır ve iki yolu da kabul eder.
    final keep = was == ApproveBy.off && by == ApproveBy.any;
    if (await savePref(context, ref, (p) => p.copyWith(approveBy: by)) &&
        !keep) {
      var had = false;
      for (final a in container.read(pairedAgentsProvider).value ?? const []) {
        final has = await container.read(
          approvalKeyProvider(a.deviceId).future,
        );
        if (!has) continue;
        had = true;
        await forgetApproval(
          container,
          a.deviceId,
          container.read(agentSessionProvider(a.deviceId)).value?.elevation,
        );
      }
      if (had && by != ApproveBy.off) {
        messenger?.showSnackBar(SnackBar(content: Text(l10n.fingerChanged)));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final can = ref.watch(_abilitiesProvider).value;
    final by = ref.watch(appPrefsProvider.select((p) => p.approveBy));
    final on = by != ApproveBy.off;
    final computers = balanceComputers(
      ownAgents(ref.watch(pairedAgentsProvider).value ?? const []),
    );
    // Süre sınırı konmuş bilgisayar varsa telefonun şifresi zayıf noktadır.
    final limited =
        on &&
        computers.any(
          (a) =>
              ref.watch(elevationProvider(a.deviceId))?.accountRequired ??
              false,
        );
    return Scaffold(
      appBar: AppBar(title: HelpTitle(l10n.fingerTitle, topic: 'fingerprint')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SettingsGroup(
            children: [
              SwitchRow(
                title: l10n.fingerTitle,
                subtitle: can == null || can.ready || on
                    ? l10n.fingerHint
                    : l10n.fingerMissing,
                value: on,
                onChanged: _busy || can == null || !can.ready && !on
                    ? null
                    : (v) => _set(
                        !v
                            ? ApproveBy.off
                            : can.pin
                            ? ApproveBy.any
                            : ApproveBy.fingerprint,
                      ),
              ),
            ],
          ),
          if (on && can != null) ...[
            RadioGroup<ApproveBy>(
              groupValue: by,
              onChanged: (v) {
                if (v != null) _set(v);
              },
              child: SettingsGroup(
                title: l10n.fingerMethod,
                children: [
                  RadioListTile(
                    value: ApproveBy.any,
                    enabled: can.pin && !_busy,
                    title: Text(l10n.fingerAny),
                    subtitle: can.pin ? null : Text(l10n.fingerAnyMissing),
                  ),
                  RadioListTile(
                    value: ApproveBy.fingerprint,
                    enabled: can.fingerprint && !_busy,
                    title: Text(l10n.fingerOnly),
                    subtitle: Text(
                      can.fingerprint
                          ? l10n.fingerOnlyHint
                          : l10n.fingerOnlyMissing,
                    ),
                  ),
                ],
              ),
            ),
            if (limited && by == ApproveBy.any && can.fingerprint)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                child: Text(l10n.fingerAdvice),
              ),
            if (computers.isNotEmpty)
              SettingsGroup(
                title: l10n.fingerComputers,
                children: [
                  for (final a in computers)
                    _Computer(a, key: ValueKey(a.deviceId)),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _Computer extends ConsumerStatefulWidget {
  const _Computer(this.agent, {super.key});
  final PairedAgent agent;

  @override
  ConsumerState<_Computer> createState() => _ComputerState();
}

class _ComputerState extends ConsumerState<_Computer> {
  bool _busy = false;
  String get _id => widget.agent.deviceId;

  void _say(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _change(bool on) async {
    final api = ref.read(elevationProvider(_id).notifier).api;
    if (_busy) return;
    setState(() => _busy = true);
    final container = ProviderScope.containerOf(context, listen: false);
    final l10n = RcLocalizations.of(context);
    final name = widget.agent.displayName;
    try {
      if (!on) {
        await forgetApproval(container, _id, api);
        _say(l10n.fingerClosed(name));
      } else if (api != null) {
        final st = await api.status();
        final approval = PhoneApproval.of(container, _id, api, st);
        if (approval == null || !mounted) return;
        final (ok, _) = await showElevationDialog(
          context,
          method: ElevationMethod.password,
          accountRequired: st.accountRequired,
          parentPassword: st.parentPassword,
          notice: st.notice,
          lockedBy: st.lockedBy,
          title: l10n.fingerSetup(name),
          hint: l10n.fingerOnce,
          elevate: (pw, account) => approval.introduce(pw!, account),
        );
        if (ok) _say(l10n.fingerOpened(name));
      }
    } catch (e) {
      _say(describeElevationError(l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final st = ref.watch(elevationProvider(_id));
    final has = ref.watch(approvalKeyProvider(_id)).value ?? false;
    final session = ref.watch(agentSessionProvider(_id)).value;
    final open = has && (st?.key ?? true);
    final String hint;
    var can = false;
    if (open) {
      (hint, can) = (l10n.fingerPcOn, true);
    } else if (session == null) {
      hint = l10n.fingerPcOffline;
    } else if (st?.key == null) {
      hint = l10n.fingerPcOld;
    } else if (st!.method == ElevationMethod.prompt && !st.accountRequired) {
      hint = l10n.fingerPcPrompt;
    } else {
      (hint, can) = (l10n.fingerPcOff, true);
    }
    return ActionRow(
      title: widget.agent.displayName,
      subtitle: hint,
      label: open ? l10n.fingerClose : l10n.fingerOpen,
      onPressed: can && !_busy ? () => _change(!open) : null,
    );
  }
}
