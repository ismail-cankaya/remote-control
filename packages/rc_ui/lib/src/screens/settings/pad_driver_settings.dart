import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../screen/desktop_shell.dart';
import '../../widgets/settings_group.dart';
import '../panel/panel_common.dart' show confirmDialog;

/// Kurulum sürerken durumun okunma aralığı.
const kPadSetupPoll = Duration(seconds: 1);

/// Yalnız PC'de: oyun kolu sürücüsünü kurma (ADR-0044). Kurulum bu PC'nin yönetici onayıyla
/// başlar; uzaktan başlatan bir protokol metodu yoktur.
class PadDriverSettings extends ConsumerStatefulWidget {
  const PadDriverSettings({super.key});

  @override
  ConsumerState<PadDriverSettings> createState() => _PadDriverSettingsState();
}

class _PadDriverSettingsState extends ConsumerState<PadDriverSettings> {
  PadSetupStatus? _status;
  PadSetupResult? _result;
  var _installing = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    _poll?.cancel();
    final s = await ref.read(desktopShellProvider)?.padDriverStatus();
    if (!mounted) return;
    setState(() => _status = s);
    // Kurulum paketinden ya da kapanıp açılan bu sayfadan başlatılmış olabilir.
    if (_installing || (s?.running ?? false)) {
      _poll?.cancel();
      _poll = Timer(kPadSetupPoll, _refresh);
    }
  }

  Future<void> _install() async {
    final l10n = RcLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l10n.padSetupConfirmTitle,
      body: l10n.padSetupConfirmBody,
      confirmLabel: l10n.padSetupAction,
      cancelLabel: l10n.back,
    );
    if (!ok || !mounted || _installing) return;
    setState(() {
      _installing = true;
      _result = null;
    });
    unawaited(_refresh());
    final r = await ref.read(desktopShellProvider)!.installPadDriver();
    if (!mounted) return;
    setState(() {
      _installing = false;
      _result = r;
    });
    await _refresh();
  }

  String? _problem(RcLocalizations l10n) => switch (_result) {
    null || PadSetupResult.done || PadSetupResult.restart => null,
    PadSetupResult.cancelled => l10n.padSetupCancelled,
    PadSetupResult.offline => l10n.padSetupOffline,
    PadSetupResult.untrusted => l10n.padSetupUntrusted,
    PadSetupResult.installer => l10n.padSetupInstallerFailed,
    PadSetupResult.busy => l10n.padSetupBusy,
    PadSetupResult.failed => l10n.padSetupFailed,
  };

  @override
  Widget build(BuildContext context) {
    final s = _status;
    if (s == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    final busy = _installing || s.running;
    final problem = busy || s.installed ? null : _problem(l10n);
    return SettingsGroup(
      title: l10n.padSetupGroup,
      children: [
        if (busy) ...[
          SettingRow(
            title: l10n.padSetupTitle,
            subtitle: !s.running
                ? l10n.padSetupWaiting
                : s.downloadPercent != null
                ? l10n.padSetupDownloading(s.downloadPercent!)
                : l10n.padSetupInstalling,
          ),
          LinearProgressIndicator(
            value: s.running && s.downloadPercent != null
                ? s.downloadPercent! / 100
                : null,
          ),
        ] else if (s.installed)
          SettingRow(
            title: l10n.padSetupTitle,
            subtitle: s.restart ? l10n.padSetupRestart : l10n.padSetupInstalled,
          )
        else
          ActionRow(
            title: l10n.padSetupTitle,
            subtitle: problem ?? l10n.padSetupHint,
            label: problem == null ? l10n.padSetupAction : l10n.padSetupRetry,
            onPressed: _install,
          ),
      ],
    );
  }
}
