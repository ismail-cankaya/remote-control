import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';
import 'agent_header.dart';
import 'approver.dart';
import 'child_mode.dart';
import 'download_sink_android.dart';
import 'file_opener_android.dart';
import 'phone_camera.dart';
import 'qr_scanner_page.dart';
import 'support_host.dart';

export 'qr_scanner_page.dart' show isPairingQr;

/// Bildirimlerin ve araçların dili (`AppLanguage.kt`).
const _language = MethodChannel('rc/language');

/// Dokununca açılan dosyalar ve önbelleği (ADR-0045).
final mobileFileOpener = AndroidFileOpener();

/// Uygulamaya özgü bağımlılıklar (main.dart `ProviderScope`'a verir).
final mobileOverrides = [
  downloadSinkProvider.overrideWithValue(AndroidDownloadSink()),
  localFileOpenerProvider.overrideWithValue(mobileFileOpener),
  mobileAdminGateway,
  mobileGuardInstaller,
  mobileChildMode,
  mobileUpdater,
  mobileRemoteControl,
  qrScannerProvider.overrideWithValue(scanPairingQr),
  btInputDeviceProvider.overrideWithValue(const ChannelBtInputDevice()),
  bluetoothTunnelProvider.overrideWithValue(const ChannelBluetoothTunnel()),
  quickApproverProvider.overrideWithValue(const ChannelQuickApprover()),
  pcAlertsProvider.overrideWithValue(const ChannelPcAlerts()),
  homeShortcutsProvider.overrideWithValue(const ChannelHomeShortcuts()),
  photoBackupProvider.overrideWithValue(const ChannelPhotoBackup()),
  folderSyncProvider.overrideWithValue(const ChannelFolderSync()),
  pcAudioPlayerProvider.overrideWithValue(const ChannelPcAudioPlayer()),
  speechInputProvider.overrideWithValue(const ChannelSpeechInput()),
  supportHostProvider.overrideWith((_) => ChannelSupportHost()),
  meteredProvider.overrideWith(
    (ref) => ref.watch(agentChannelProvider).metered,
  ),
  languageSyncProvider.overrideWith((ref) {
    final language = ref.watch(appPrefsProvider.select((p) => p.language));
    unawaited(
      _language
          .invokeMethod<void>('set', language.name)
          .catchError((Object _) {}),
    );
  }),
  // Uzaktan kontrol kapalıyken port dinlenmez.
  localPortProvider.overrideWith((ref) async {
    final s = await ref.watch(agentStatusProvider.future);
    return s.running && s.port > 0 ? s.port : null;
  }),
];

/// Android uygulamasının kökü: tema, dil, telefon kabuğu.
/// `ProviderScope` içinde çalışır (bkz. main.dart).
class RcMobileApp extends StatelessWidget {
  const RcMobileApp({super.key});

  @override
  Widget build(BuildContext context) => const RcApp(
    home: FirstOpen(
      child: PhoneShell(
        qrScanner: scanPairingQr,
        settings: SettingsPage(
          wide: false,
          thisDevice: ThisDeviceScreen(
            status: Column(
              children: [AgentStatusRow(), PhoneCameraRow(), ChildModeRow()],
            ),
          ),
          access: AccessSettings(header: AgentAccessRows()),
        ),
      ),
    ),
  );
}
