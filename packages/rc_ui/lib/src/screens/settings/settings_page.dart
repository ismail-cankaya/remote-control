import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../help/help_page.dart';
import '../../nav/nav_state.dart';
import '../../state/app_prefs.dart';
import '../../state/chat.dart';
import '../../state/providers.dart';
import '../../version.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../../widgets/side_item.dart';
import '../../widgets/unread_badge.dart';
import '../this_device/this_device_screen.dart';
import 'about_settings.dart';
import 'access_settings.dart';
import 'app_settings.dart';
import 'connection_settings.dart';
import 'device_settings.dart';
import 'look_settings.dart';
import 'screen_settings.dart';

/// İki uygulamada ortak bölümler.
Map<SettingsSection, WidgetBuilder> _common(bool wide) => {
  SettingsSection.look: (_) => const LookSettings(),
  SettingsSection.app: (_) => const AppSettings(),
  SettingsSection.connection: (_) => const ConnectionSettings(),
  SettingsSection.screen: (_) => const ScreenSettings(),
  SettingsSection.devices: (_) => DevicesSettings(wide: wide),
  SettingsSection.about: (_) => const AboutSettings(),
};

/// Bölüm listesindeki kümeler (dar yerleşimde ayrı kutular).
const _clusters = [
  [SettingsSection.thisDevice],
  [
    SettingsSection.look,
    SettingsSection.app,
    SettingsSection.connection,
    SettingsSection.screen,
  ],
  [SettingsSection.devices, SettingsSection.access],
  [SettingsSection.about],
];

/// Ayarlar. Dar yerleşimde bölüm listesi ve bölüm sayfası, geniş yerleşimde bölümler solda,
/// içerik sağda.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({
    super.key,
    required this.wide,
    this.thisDevice = const ThisDeviceScreen(),
    this.access = const AccessSettings(),
  });
  final bool wide;

  /// "Bu cihaz" bölümü; telefonda uygulamanın kendi durum satırları da vardır.
  final Widget thisDevice;

  /// "Bu PC'ye / telefona erişim" bölümü: telefonda uygulamanın kendi satırları da vardır.
  final Widget access;

  static IconData _icon(SettingsSection s, bool phone) => switch (s) {
    SettingsSection.thisDevice => phone ? Icons.smartphone : Icons.computer,
    SettingsSection.look => Icons.palette_outlined,
    SettingsSection.app => Icons.tune,
    SettingsSection.connection => Icons.wifi,
    SettingsSection.screen => Icons.desktop_windows_outlined,
    SettingsSection.devices => Icons.devices,
    SettingsSection.access => Icons.shield_outlined,
    SettingsSection.about => Icons.info_outline,
  };

  static String _label(RcLocalizations l, SettingsSection s, bool phone) =>
      switch (s) {
        SettingsSection.thisDevice => l.thisDeviceTitle,
        SettingsSection.look => l.settingsLook,
        SettingsSection.app => l.settingsApp,
        SettingsSection.connection => l.settingsConnection,
        SettingsSection.screen => l.settingsScreen,
        SettingsSection.devices => l.devicesTitle,
        SettingsSection.access =>
          phone ? l.settingsAccessPhone : l.settingsAccessPc,
        SettingsSection.about => l.settingsAbout,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final nav = ref.watch(navProvider);
    final go = ref.read(navProvider.notifier);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final content = {
      ..._common(wide),
      SettingsSection.thisDevice: (_) => thisDevice,
      SettingsSection.access: (_) => access,
    };
    final p = pagePadding(context);
    final open = nav.settings;

    if (wide) {
      final now = open ?? SettingsSection.values.first;
      return PageFrame(
        title: l10n.settingsTitle,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 230,
              child: ListView(
                padding: EdgeInsets.fromLTRB(p - 8, 0, 8, 24),
                children: [
                  SideItem(
                    icon: Icons.help_outline,
                    label: l10n.aboutHelp,
                    selected: false,
                    onTap: () => openHelp(context),
                  ),
                  const SizedBox(height: 8),
                  for (final s in SettingsSection.values)
                    SideItem(
                      icon: _icon(s, phone),
                      label: _label(l10n, s, phone),
                      selected: s == now,
                      trailing: s == SettingsSection.thisDevice
                          ? UnreadBadge(ref.watch(unreadChatsProvider))
                          : null,
                      onTap: () => go.openSettings(s),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey(now), // bölüm değişince kaydırma başa döner
                padding: EdgeInsets.fromLTRB(16, 4, p, 24),
                children: [
                  Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: HelpTitle(
                              _label(l10n, now, phone),
                              topic: helpForSettings(now, phone: phone),
                              maxLines: 2,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Builder(builder: content[now]!),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (open != null) {
      final device = open == SettingsSection.devices
          ? ref
                .watch(pairedAgentsProvider)
                .value
                ?.where((a) => a.deviceId == nav.settingsDeviceId)
                .firstOrNull
          : null;
      return PageFrame(
        title: device != null && nav.settingsAddresses
            ? l10n.addressesTitle
            : device?.displayName ?? _label(l10n, open, phone),
        help: device != null && nav.settingsAddresses
            ? 'second-address'
            : helpForSettings(open, phone: phone),
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: go.back,
        ),
        child: ListView(
          key: ValueKey((open, nav.settingsDeviceId, nav.settingsAddresses)),
          padding: EdgeInsets.fromLTRB(p, 0, p, 24),
          children: [Builder(builder: content[open]!)],
        ),
      );
    }

    final prefs = ref.watch(appPrefsProvider);
    String hint(SettingsSection s) => switch (s) {
      SettingsSection.thisDevice => l10n.thisDeviceHint,
      SettingsSection.look =>
        '${themeModeLabel(l10n, prefs.mode)}, ${themeLabel(l10n, prefs.theme)}',
      SettingsSection.app => l10n.settingsAppHint,
      SettingsSection.connection => l10n.settingsConnectionHint,
      SettingsSection.screen => l10n.settingsScreenHint,
      SettingsSection.devices => l10n.settingsDevicesHint(
        ref.watch(pairedAgentsProvider).value?.length ?? 0,
      ),
      SettingsSection.access =>
        phone ? l10n.settingsAccessPhoneHint : l10n.settingsAccessPcHint,
      SettingsSection.about => l10n.settingsAboutHint(rcAppVersion),
    };
    return PageFrame(
      title: l10n.settingsTitle,
      child: ListView(
        padding: EdgeInsets.fromLTRB(p, 0, p, 24),
        children: [
          SettingsGroup(
            children: [
              NavRow(
                icon: Icons.help_outline,
                title: l10n.aboutHelp,
                onTap: () => openHelp(context),
              ),
            ],
          ),
          for (final cluster in _clusters)
            SettingsGroup(
              children: [
                for (final s in cluster)
                  NavRow(
                    icon: _icon(s, phone),
                    title: _label(l10n, s, phone),
                    subtitle: hint(s),
                    onTap: () => go.openSettings(s),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
