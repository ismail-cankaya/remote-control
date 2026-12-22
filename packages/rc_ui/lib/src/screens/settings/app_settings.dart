import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/desktop_tray.dart';
import '../../state/notification_mirror.dart';
import '../../state/providers.dart';
import '../../widgets/settings_group.dart';
import '../client_name_dialog.dart';
import 'look_settings.dart';

/// Verilen başlıkla klasör seçme penceresi; seçilmezse null.
final folderPickerProvider = Provider<Future<String?> Function(String title)>(
  (ref) =>
      (title) async => (await FilePicker.pickDirectory(
        dialogTitle: title,
        windowsOptions: const WindowsOptions(lockParentWindow: true),
      ))?.toFilePath(),
);

/// "Windows açılınca başlat" (kayıt defterinde durur).
final autoStartProvider = FutureProvider.autoDispose<bool>(
  (ref) async => await ref.watch(desktopTrayProvider)?.autoStart() ?? false,
  retry: (_, _) => null,
);

/// Yalnız masaüstünde: bildirim uyarıları ve açılışta başlatma (ADR-0039).
class NotificationSettingsGroup extends ConsumerWidget {
  const NotificationSettingsGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tray = ref.watch(desktopTrayProvider);
    if (tray == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    final auto = ref.watch(autoStartProvider).value;
    final mirroring = ref.watch(backgroundDevicesProvider).isNotEmpty;
    return SettingsGroup(
      title: l10n.notificationSettings,
      children: [
        SwitchRow(
          title: l10n.hideNotificationContent,
          subtitle: l10n.hideNotificationContentHint,
          value: ref.watch(
            appPrefsProvider.select((p) => p.hideNotificationContent),
          ),
          onChanged: (v) => savePref(
            context,
            ref,
            (p) => p.copyWith(hideNotificationContent: v),
          ),
        ),
        SwitchRow(
          title: l10n.startWithWindows,
          subtitle: mirroring || (auto ?? false)
              ? l10n.startWithWindowsHint
              : l10n.startWithWindowsNeedsMirror,
          value: auto ?? false,
          // Arka planda iş yokken yalnız kapatılabilir.
          onChanged: auto == null || !(mirroring || auto)
              ? null
              : (v) async {
                  final container = ProviderScope.containerOf(context);
                  await saveSetting(context, () => tray.setAutoStart(v));
                  container.invalidate(autoStartProvider);
                },
        ),
      ],
    );
  }
}

/// Ayarlar → Uygulama: ad, açılış sayfası, indirme klasörü (PC), sıralama.
class AppSettings extends ConsumerWidget {
  const AppSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = ref.watch(appPrefsProvider);
    final pc = ref.watch(clientDescriptionProvider).platform == 'windows';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: l10n.appGeneral,
          children: [
            NavRow(
              title: l10n.clientNameTitle,
              subtitle: l10n.clientNameSubtitle,
              value: ref.watch(clientNameProvider).value,
              onTap: () =>
                  saveSetting(context, () => showClientNameDialog(context)),
            ),
            ChoiceRow<StartPage>(
              title: l10n.startPageTitle,
              options: {
                StartPage.devices: l10n.startPageDevices,
                StartPage.lastDevice: l10n.startPageLast,
              },
              value: p.startPage,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(startPage: v)),
            ),
          ],
        ),
        SettingsGroup(
          title: l10n.appFiles,
          children: [
            if (pc) ...[
              NavRow(
                title: l10n.downloadDirTitle,
                subtitle: l10n.downloadDirSubtitle,
                value: p.downloadDir ?? l10n.downloadDirDefault,
                onTap: () async {
                  final dir = await ref.read(folderPickerProvider)(
                    l10n.pickFolder,
                  );
                  if (dir == null || !context.mounted) return;
                  await savePref(
                    context,
                    ref,
                    (p) => p.copyWith(downloadDir: () => dir),
                  );
                },
              ),
              if (p.downloadDir != null)
                ActionRow(
                  title: l10n.downloadDirReset,
                  label: l10n.downloadDirResetAction,
                  onPressed: () => savePref(
                    context,
                    ref,
                    (p) => p.copyWith(downloadDir: () => null),
                  ),
                ),
            ],
            ChoiceRow<FileSort>(
              title: l10n.fileSortTitle,
              subtitle: l10n.fileSortSubtitle,
              options: {
                FileSort.name: l10n.filesSortName,
                FileSort.size: l10n.filesSortSize,
                FileSort.date: l10n.filesSortDate,
              },
              value: p.fileSort,
              onChanged: (v) =>
                  savePref(context, ref, (p) => p.copyWith(fileSort: v)),
            ),
          ],
        ),
        const NotificationSettingsGroup(),
      ],
    );
  }
}
