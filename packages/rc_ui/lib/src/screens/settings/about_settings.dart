import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../screen/desktop_shell.dart';
import '../../state/providers.dart';
import '../../version.dart';
import '../../widgets/settings_group.dart';
import '../../widgets/update_card.dart';
import '../this_device/admin_gateway.dart';
import 'app_settings.dart';
import 'help_page.dart';

/// Günlük dışa aktarılabilir mi (uygulama kurulu düzende ve hizmet programı yanında).
final _canExportProvider = FutureProvider.autoDispose<bool>(
  (ref) async =>
      await ref.watch(desktopShellProvider)?.canExportLogs() ?? false,
  retry: (_, _) => null,
);

/// Ayarlar → Hakkında: sürümler, yardım, lisanslar; PC'de günlüğü dışa aktarma.
class AboutSettings extends ConsumerWidget {
  const AboutSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.aboutVersion,
          children: [
            ValueRow(title: l10n.aboutApp, value: rcAppVersion),
            if (!phone) const _ServiceRow(),
          ],
        ),
        const UpdateSettings(),
        SettingsGroup(
          title: l10n.aboutHelp,
          children: [
            NavRow(
              title: l10n.helpTopics,
              onTap: () => Navigator.of(
                context,
                rootNavigator: true,
              ).push(MaterialPageRoute<void>(builder: (_) => const HelpPage())),
            ),
            if (ref.watch(desktopShellProvider) != null) const _LogExportRow(),
          ],
        ),
        SettingsGroup(
          title: l10n.aboutLegal,
          children: [
            NavRow(
              title: l10n.licenses,
              onTap: () => showLicensePage(
                context: context,
                useRootNavigator: true,
                applicationVersion: rcAppVersion,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ServiceRow extends ConsumerWidget {
  const _ServiceRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final gateway = ref.watch(adminGatewayProvider);
    final version = ref.watch(agentSettingsProvider).value?.appVersion;
    return ValueRow(
      title: l10n.aboutService,
      subtitle: gateway.hasError
          ? l10n.aboutServiceStopped
          : gateway.hasValue
          ? l10n.aboutServiceRunning
          : null,
      value: gateway.hasError ? '' : version ?? '',
    );
  }
}

class _LogExportRow extends ConsumerStatefulWidget {
  const _LogExportRow();

  @override
  ConsumerState<_LogExportRow> createState() => _LogExportRowState();
}

class _LogExportRowState extends ConsumerState<_LogExportRow> {
  bool _busy = false;
  bool _unavailable = false;

  /// Her seferinde yeni ad: hizmet var olan dosyanın üzerine yazmaz.
  static String _name(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return 'RemoteControl-gunluk-${t.year}${two(t.month)}${two(t.day)}-'
        '${two(t.hour)}${two(t.minute)}${two(t.second)}.zip';
  }

  Future<void> _export() async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final shell = ref.read(desktopShellProvider)!;
    setState(() => _busy = true); // pencere açıkken ikinci kez başlatılmasın
    final String? dir;
    try {
      dir = await ref.read(folderPickerProvider)(l10n.pickFolder);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      rethrow;
    }
    if (!mounted) return;
    if (dir == null) {
      setState(() => _busy = false);
      return;
    }
    final sep = dir.endsWith(r'\') ? '' : r'\';
    final path = '$dir$sep${_name(DateTime.now())}';
    final result = await shell.exportLogs(path);
    if (mounted) {
      setState(() {
        _busy = false;
        _unavailable = result == LogExportResult.unavailable;
      });
    }
    switch (result) {
      case LogExportResult.done:
        messenger?.showSnackBar(
          SnackBar(
            content: Text(l10n.logExportDone(path)),
            duration: const Duration(seconds: 10),
            persist: false,
            action: SnackBarAction(
              label: l10n.showInFolder,
              onPressed: () => shell.showInFolder(path),
            ),
          ),
        );
      case LogExportResult.failed:
        messenger?.showSnackBar(SnackBar(content: Text(l10n.logExportFailed)));
      case LogExportResult.cancelled || LogExportResult.unavailable:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final can = ref.watch(_canExportProvider).value;
    return ActionRow(
      title: l10n.logExport,
      subtitle: l10n.logExportHint,
      label: l10n.logExportAction,
      disabledReason: can == false || _unavailable
          ? l10n.logExportUnavailable
          : null,
      onPressed: can == null || _busy ? null : _export,
    );
  }
}
