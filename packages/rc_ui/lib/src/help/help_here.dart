import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import 'help_page.dart';

/// Cihaz bölümünün anlatımı. [android]: yönetilen cihaz telefon.
String helpForSection(
  DeviceSection s, {
  required bool android,
  bool processes = false,
}) => switch (s) {
  DeviceSection.overview => 'switch-device',
  DeviceSection.screen => android ? 'open-phone-screen' : 'open-pc-screen',
  DeviceSection.input => 'phone-mouse',
  DeviceSection.apps => processes ? 'processes' : 'open-app',
  DeviceSection.shortcuts => 'shortcuts',
  DeviceSection.presentation => 'slides',
  DeviceSection.files => 'browse-files',
  DeviceSection.messages => 'chat',
  DeviceSection.call => 'voice-call',
  DeviceSection.photoBackup => 'photo-backup',
  DeviceSection.folderSync => 'folder-sync',
  DeviceSection.gamepad => 'phone-gamepad',
  DeviceSection.notifications => 'mirror-notifications',
  DeviceSection.camera => 'phone-camera',
  DeviceSection.keys => 'phone-buttons',
  DeviceSection.audio => android ? 'silence-phone' : 'volume',
  DeviceSection.balance => android ? 'phone-time' : 'add-person',
  DeviceSection.networkGuard => 'guard-block',
  DeviceSection.power => 'shutdown',
};

/// Ayarlar bölümünün anlatımı. [phone]: uygulama telefonda.
String helpForSettings(SettingsSection s, {required bool phone}) => switch (s) {
  SettingsSection.thisDevice => phone ? 'add-phone' : 'add-pc',
  SettingsSection.look => 'language-theme',
  SettingsSection.app => 'start-page',
  SettingsSection.connection => 'outside',
  SettingsSection.screen => phone ? 'open-pc-screen' : 'full-screen',
  SettingsSection.devices => 'rename-device',
  SettingsSection.access => phone ? 'allow-phone' : 'admin-mode',
  SettingsSection.about => 'update',
};

/// Hatayı çözen anlatım; yoksa null. [pairing]: eşleştirirken `unauthorized` yanlış koddur,
/// başka yerde eşleşmenin silindiğini söyler.
String? helpForError(Object? e, {bool pairing = false}) => switch (e) {
  RcUnreachableException() ||
  RcTimeoutException() ||
  RcConnectionClosedException() => 'unreachable',
  RcPinMismatchException() => 'identity-changed',
  RcProtocolMismatchException() => 'update',
  RcPairingException(reason: 'revoked') => 'not-recognized',
  RcRemoteException(reason: 'admin_required') => 'admin-mode',
  RcRemoteException(reason: 'locked') => 'ask-permission',
  RcRemoteException(reason: 'sas_not_allowed') => 'cad-fails',
  RcRemoteException(code: RcErrorCode.unsupportedVersion) => 'update',
  RcRemoteException(code: RcErrorCode.transportUnsupported) => 'link-path',
  RcRemoteException(code: RcErrorCode.unauthorized) when !pairing =>
    'not-recognized',
  _ => null,
};

/// Ekran yayını başlamadığında çözen anlatım.
String? helpForScreenError(Object? e, {required bool android}) => switch (e) {
  RcRemoteException(reason: 'consent_denied' || 'consent_timeout') =>
    'phone-screen-fails',
  RcRemoteException(code: RcErrorCode.internal) => helpForNoPicture(android),
  _ => helpForError(e),
};

/// Görüntü gelmiyor.
String helpForNoPicture(bool android) =>
    android ? 'phone-screen-fails' : 'black-screen';

/// Yayın kendiliğinden durduğunda nedenini çözen anlatım.
String? helpForStop(String? reason, {required bool android}) =>
    switch (reason) {
      'connection' || 'ice' => android ? 'screen-off-drops' : 'unreachable',
      'projection_revoked' => 'phone-screen-fails',
      'admin_required' => 'admin-mode',
      _ => null,
    };

/// Yanında küçük soru işareti duran sayfa başlığı. Başlığın her yeri [topic] anlatımını açar,
/// böylece dar ekranda düğmelere ayrıca yer gerekmez.
class HelpTitle extends StatelessWidget {
  const HelpTitle(
    this.title, {
    super.key,
    required this.topic,
    this.style,
    this.maxLines = 1,
    this.subtitle,
  });
  final String title;
  final String topic;
  final TextStyle? style;
  final int maxLines;

  /// Başlığın altındaki durum; aynı dokunma alanındadır, başlığın yeri değişmez.
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: RcLocalizations.of(context).helpHere,
    child: Semantics(
      button: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => openHelp(context, topic: topic),
          borderRadius: BorderRadius.circular(kButtonRadius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: kTouchTarget,
              minHeight: kTouchTarget,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.help_outline,
                      size: 18,
                      color: RcColors.of(context).muted,
                    ),
                  ],
                ),
                ?subtitle,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Hatanın altındaki "Ne yapabilirim?" düğmesi; [topic] yoksa yer kaplamaz.
class HelpLinkButton extends StatelessWidget {
  const HelpLinkButton(this.topic, {super.key, this.color});
  final String? topic;
  final Color? color;

  @override
  Widget build(BuildContext context) => switch (topic) {
    null => const SizedBox.shrink(),
    final t => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextButton.icon(
        style: TextButton.styleFrom(foregroundColor: color),
        onPressed: () => openHelp(context, topic: t),
        icon: const Icon(Icons.help_outline, size: 18),
        label: Text(
          RcLocalizations.of(context).helpWhatToDo,
          textAlign: TextAlign.center,
        ),
      ),
    ),
  };
}

/// Alttaki kısa hata yazısı; çözümü Yardım'da varsa düğmesi onu açar. [nav] uygulamanın kök
/// gezginidir: düğmeye basıldığında hatayı gösteren sayfa kapanmış olabilir.
SnackBar helpSnackBar(
  RcLocalizations l10n,
  NavigatorState? nav,
  String text,
  String? topic,
) {
  if (topic == null || nav == null) return SnackBar(content: Text(text));
  return SnackBar(
    content: Text(text),
    persist: false,
    duration: const Duration(seconds: 8),
    action: SnackBarAction(
      label: l10n.helpWhatToDo,
      onPressed: () {
        if (nav.mounted) openHelp(nav.context, topic: topic);
      },
    ),
  );
}
