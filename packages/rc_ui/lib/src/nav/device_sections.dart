import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/panel/format.dart';

/// Cihaz bölümleri; sıra menüdeki ve kutulardaki sıradır.
enum DeviceSection {
  overview,
  screen,
  input,
  apps,
  shortcuts,
  presentation,
  files,
  messages,
  call,
  photoBackup,
  folderSync,
  gamepad,
  notifications,
  camera,
  keys,
  audio,
  balance,
  networkGuard,
  power,
}

/// Bir bölümün tanımı: kutusu ve menü satırı buradan üretilir (ADR-0036 §2).
@immutable
class SectionDef {
  const SectionDef({
    required this.id,
    required this.icon,
    required this.label,
    this.caps = const [],
    this.platforms = const {'windows', 'android'},
    this.pcOnly = false,
    this.phoneOnly = false,
  });
  final DeviceSection id;
  final IconData icon;
  final String Function(RcLocalizations) label;

  /// Herhangi biri kullanılabiliyorsa bölüm açıktır; boşsa her zaman açık.
  final List<String> caps;
  final Set<String> platforms;

  /// Yalnız PC'deki kumandada görünür.
  final bool pcOnly;

  /// Yalnız telefondaki kumandada görünür.
  final bool phoneOnly;
}

/// Bütün bölümler. Yeni özellik buraya, **yapıldığında** eklenir.
final deviceSections = <SectionDef>[
  SectionDef(
    id: DeviceSection.overview,
    icon: Icons.grid_view_outlined,
    label: (l) => l.sectionOverview,
  ),
  SectionDef(
    id: DeviceSection.screen,
    icon: Icons.desktop_windows_outlined,
    label: (l) => l.panelScreenTab,
    caps: const [Cap.screenView],
  ),
  SectionDef(
    id: DeviceSection.input,
    icon: Icons.mouse_outlined,
    label: (l) => l.sectionInput,
    caps: const [Cap.inputSend],
    platforms: const {'windows'},
    phoneOnly: true,
  ),
  SectionDef(
    id: DeviceSection.apps,
    icon: Icons.apps,
    label: (l) => l.sectionApps,
    // İşlemler bu sayfanın ikinci görünümüdür; eski ajanda yalnız o vardır.
    caps: const [Cap.appLaunch, Cap.windowControl, Cap.processList],
    platforms: const {'windows'},
  ),
  SectionDef(
    id: DeviceSection.shortcuts,
    icon: Icons.bolt_outlined,
    label: (l) => l.sectionShortcuts,
    caps: const [Cap.appLaunch, Cap.inputKeys],
    platforms: const {'windows'},
  ),
  SectionDef(
    id: DeviceSection.presentation,
    icon: Icons.co_present_outlined,
    label: (l) => l.sectionPresentation,
    caps: const [Cap.inputKeys],
    platforms: const {'windows'},
    phoneOnly: true,
  ),
  SectionDef(
    id: DeviceSection.files,
    icon: Icons.folder_outlined,
    label: (l) => l.panelFilesTab,
    caps: const [Cap.fsRead],
  ),
  SectionDef(
    id: DeviceSection.messages,
    icon: Icons.chat_outlined,
    label: (l) => l.sectionMessages,
    caps: const [Cap.messageChat],
    platforms: const {'windows'},
  ),
  SectionDef(
    id: DeviceSection.call,
    icon: Icons.call_outlined,
    label: (l) => l.sectionCall,
    caps: const [Cap.supportCall],
    platforms: const {'windows'},
  ),
  SectionDef(
    id: DeviceSection.photoBackup,
    icon: Icons.photo_library_outlined,
    label: (l) => l.sectionPhotoBackup,
    caps: const [Cap.backupPhotos],
    platforms: const {'windows'},
    phoneOnly: true,
  ),
  SectionDef(
    id: DeviceSection.folderSync,
    icon: Icons.sync,
    label: (l) => l.sectionFolderSync,
    caps: const [Cap.syncFolder],
    platforms: const {'windows'},
    phoneOnly: true,
  ),
  SectionDef(
    id: DeviceSection.gamepad,
    icon: Icons.sports_esports_outlined,
    label: (l) => l.sectionGamepad,
    caps: const [Cap.gamepadControl],
    platforms: const {'windows'},
    phoneOnly: true,
  ),
  SectionDef(
    id: DeviceSection.notifications,
    icon: Icons.notifications_outlined,
    label: (l) => l.sectionNotifications,
    // Yalnız aramaları paylaşan telefonda da açıktır (ADR-0060).
    caps: const [Cap.notificationRead, Cap.callIncoming],
    platforms: const {'android'},
    pcOnly: true,
  ),
  SectionDef(
    id: DeviceSection.camera,
    icon: Icons.photo_camera_outlined,
    label: (l) => l.sectionCamera,
    caps: const [Cap.cameraStream],
    platforms: const {'android'},
    pcOnly: true,
  ),
  SectionDef(
    id: DeviceSection.keys,
    icon: Icons.touch_app_outlined,
    label: (l) => l.sectionKeys,
    caps: const [Cap.androidGlobalAction, Cap.powerLock],
    platforms: const {'android'},
  ),
  SectionDef(
    id: DeviceSection.audio,
    icon: Icons.volume_up_outlined,
    label: (l) => l.sectionAudio,
    caps: const [
      Cap.audioVolume,
      Cap.audioMedia,
      Cap.audioStreams,
      Cap.audioRinger,
    ],
  ),
  SectionDef(
    id: DeviceSection.balance,
    icon: Icons.hourglass_bottom_outlined,
    label: (l) => l.sectionBalance,
    caps: const [Cap.balanceLimit],
    platforms: const {'windows'},
  ),
  SectionDef(
    id: DeviceSection.networkGuard,
    icon: Icons.shield_outlined,
    label: (l) => l.sectionNetworkGuard,
    caps: const [Cap.netguard],
  ),
  SectionDef(
    id: DeviceSection.power,
    icon: Icons.power_settings_new,
    label: (l) => l.powerSection,
    caps: const [
      Cap.powerShutdown,
      Cap.powerRestart,
      Cap.powerSleep,
      Cap.powerHibernate,
      Cap.powerLogoff,
      Cap.powerLock,
    ],
    platforms: const {'windows'},
  ),
];

/// Görünen bir bölüm ve durumu; [state] `available` değilse pasiftir ve nedeni yazılır.
@immutable
class SectionState {
  const SectionState(this.def, this.state);
  final SectionDef def;
  final CapabilityState state;
  bool get enabled => state == CapabilityState.available;

  /// Bu cihazda kilitli (ADR-0109); açılır ama kilidi gösterir.
  bool get locked => state == CapabilityState.locked;

  /// Bölüm açılamıyorsa nedeni.
  String? blocked(RcLocalizations l10n) =>
      enabled || locked ? null : capabilityReason(l10n, state);
}

/// Ajanın desteklemediği bölüm görünmez; geçici olarak kullanılamayan (oturum ya da izin yok)
/// nedeniyle görünür. Yetenekler bilinmiyorken yalnız Genel bakış. [pc]: kumanda PC mi (null: ikisinin
/// bölümleri de).
List<SectionState> visibleSections(
  Capabilities? caps,
  String? platform, {
  bool? pc = true,
}) => [
  for (final d in deviceSections)
    if ((pc != false || !d.pcOnly) &&
        (pc != true || !d.phoneOnly) &&
        (platform == null || d.platforms.contains(platform)))
      if (_state(d, caps) case final s when s != CapabilityState.unsupported)
        SectionState(d, s),
];

CapabilityState _state(SectionDef d, Capabilities? caps) {
  if (d.caps.isEmpty) return CapabilityState.available;
  if (caps == null) return CapabilityState.unsupported;
  final all = [for (final c in d.caps) caps.of(c)];
  if (all.contains(CapabilityState.available)) return CapabilityState.available;
  // Bluetooth'ta kol, telefonun kendi Bluetooth koludur (ADR-0041).
  if (d.id == DeviceSection.gamepad &&
      all.contains(CapabilityState.needsNetwork)) {
    return CapabilityState.available;
  }
  return all.firstWhere(
    (s) => s != CapabilityState.unsupported,
    orElse: () => CapabilityState.unsupported,
  );
}
