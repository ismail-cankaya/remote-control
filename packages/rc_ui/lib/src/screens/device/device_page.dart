import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../bluetooth_input/bt_device.dart';
import '../../help/help_here.dart';
import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../screen/screen_tab.dart';
import '../../state/elevation.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../../state/reconnect.dart';
import '../../support/call_page.dart';
import '../../voice/voice_sheet.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/link_picker.dart';
import '../../widgets/managed_device_bar.dart';
import '../../widgets/function_gate.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';
import '../../widgets/status_dot.dart';
import '../balance_page.dart';
import '../error_text.dart';
import '../files_switch.dart';
import '../messages/chat_view.dart';
import '../network_guard.dart';
import '../panel/android_controls_section.dart';
import '../panel/audio_section.dart';
import '../panel/files_tab.dart';
import '../panel/format.dart';
import '../panel/power_section.dart';
import '../section_pick.dart';
import '../settings/device_settings.dart';
import 'apps_section.dart';
import 'camera_page.dart';
import 'folder_sync_page.dart';
import 'gamepad_page.dart';
import 'guest_view.dart';
import 'input_tabs.dart';
import 'notifications_page.dart';
import 'pc_audio_box.dart';
import 'photo_backup_page.dart';
import 'presentation_page.dart';
import 'remote_input_page.dart';
import 'shortcuts_page.dart';

/// Seçili cihaz: bağlantı bu sayfa durdukça açıktır. İçerik `navProvider.section`'a göredir;
/// Genel bakış'ı kabuk verir ([overview]; telefon ve PC farklı yerleşir).
class DevicePage extends ConsumerStatefulWidget {
  const DevicePage({
    super.key,
    required this.deviceId,
    required this.overview,
    this.processes,
    this.header,
  });
  final String deviceId;
  final Widget Function(BuildContext, Capabilities?) overview;

  /// Genel bakış'ın üstünde durur, bağlantı yokken de (telefonda cihaz seçimi).
  final Widget? header;

  /// Verilirse İşlemler bunun çizdiğidir (PC'de tablo).
  final Widget Function(BuildContext, Capabilities)? processes;

  @override
  ConsumerState<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends ConsumerState<DevicePage> {
  // Uygulama ön plana dönünce bekleyen yeniden bağlanma hemen denenir (ADR-0034 §2).
  late final AppLifecycleListener _lifecycle;

  String get _id => widget.deviceId;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(agentSessionProvider(_id).notifier).retryNow(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final agent = ref.watch(pairedAgentProvider(_id));
    if (agent == null) return const SizedBox.shrink();
    final session = ref.watch(agentSessionProvider(_id));
    final link = ref.watch(linkStatusProvider(_id));
    final connected = session is AsyncData;
    final platform = session.value?.info.platform ?? agent.platform;
    ref.listen(capabilitiesProvider(_id), (_, next) {
      ref
          .read(navProvider.notifier)
          .capabilitiesChanged(next.value, session.value?.info.platform);
    });
    final caps = connected ? ref.watch(capabilitiesProvider(_id)).value : null;
    final section = ref.watch(navProvider.select((n) => n.section));
    final def = deviceSections.firstWhere((d) => d.id == section);
    final overview = section == DeviceSection.overview;
    // Cihaz ve durumu bölümün kendi çubuğundadır; bağlantı yokken de başka cihaz seçilebilir.
    final managed = _managed(section);
    Widget barred(Widget child) => managed ? _barred(section, child) : child;
    // Bağlantı yokken de Aktarımlar'a geçilebilir.
    Widget framed(Widget child) => section == DeviceSection.files
        ? FilesSwitch(transfers: false, child: child)
        : overview && widget.header != null
        ? LayoutBuilder(
            // Yatay telefonda yer yoktur; cihaz menüden seçilir.
            builder: (_, box) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (box.maxHeight >= 260) widget.header!,
                Expanded(child: child),
              ],
            ),
          )
        : child;
    final presence = ref.watch(presenceProvider(_id));
    final elevated = ref.watch(elevationProvider(_id).select((s) => s?.active));
    final strict = ref.watch(
      elevationProvider(_id).select((s) => s?.strict == true),
    );

    void openSettings() => ref
        .read(navProvider.notifier)
        .openSettings(SettingsSection.devices, deviceId: _id);

    return PageFrame(
      title: overview ? agent.displayName : def.label(l10n),
      help: helpForSection(
        section,
        android: platform == 'android',
        processes: ref.watch(
          navProvider.select((n) => n.appsView == AppsView.processes),
        ),
      ),
      subtitle: managed
          ? null
          : StatusDot(
              presence,
              detail: !overview
                  ? agent.displayName
                  : MediaQuery.sizeOf(context).width >= 900
                  ? [
                      ?agent.osVersion,
                      agent.primaryName ?? agent.host,
                    ].join(' · ')
                  : null,
            ),
      actions: [
        // Yönetici Modu yalnız açıkken (ya da sıkı mod onu beklerken) simge olarak görünür;
        // anahtarı ve denetim günlüğü cihazın ayarlarındadır.
        if (connected && elevated == true)
          IconButton(
            tooltip: l10n.adminModeIsOn,
            icon: const Icon(Icons.shield),
            onPressed: openSettings,
          )
        else if (connected && strict && elevated == false)
          IconButton(
            tooltip: l10n.adminModeOpen,
            icon: const Icon(Icons.lock_outline),
            onPressed: () {
              final api = ref.read(elevationProvider(_id).notifier).api;
              if (api != null) openElevation(context, api, deviceId: _id);
            },
          ),
        if (connected && !agent.guest) VoiceButton(deviceId: _id),
        if (connected) LinkPickerButton(deviceId: _id),
        IconButton(
          tooltip: l10n.deviceSettings,
          icon: const Icon(Icons.tune),
          onPressed: openSettings,
        ),
      ],
      child: framed(switch (session) {
        AsyncData() when agent.guest || caps?.guest == true => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (link.reconnecting)
              _ReconnectBanner(
                attempt: link.attempt,
                onRetry: () =>
                    ref.read(agentSessionProvider(_id).notifier).retryNow(),
              ),
            Expanded(child: GuestView(agent: agent)),
          ],
        ),
        AsyncData() => AdminModeActivity(
          deviceId: _id,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (link.reconnecting)
                _ReconnectBanner(
                  attempt: link.attempt,
                  onRetry: () =>
                      ref.read(agentSessionProvider(_id).notifier).retryNow(),
                ),
              if (section != DeviceSection.call) const CallBar(),
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(section),
                  // Güvenlik ağı kanıtını kendi sorar (ADR-0085).
                  child:
                      strict &&
                          elevated == false &&
                          !overview &&
                          section != DeviceSection.networkGuard
                      ? barred(_StrictNotice(_id))
                      : _section(context, agent, section, caps, platform),
                ),
              ),
            ],
          ),
        ),
        AsyncError(:final error) => barred(
          _ErrorView(
            message:
                agent.guest &&
                    error is RcPairingException &&
                    error.reason == 'revoked'
                ? l10n.guestEnded
                : describeError(l10n, error),
            help: agent.guest ? null : helpForError(error),
            // Kimlik değiştiyse veya eşleştirme iptal edildiyse yeniden bağlanmak çözmez.
            canRetry:
                error is! RcPinMismatchException &&
                !(error is RcPairingException && error.reason == 'revoked'),
            onRetry: () =>
                ref.read(agentSessionProvider(_id).notifier).reconnect(),
            onRemove: () => confirmRemoveDevice(context, ref, agent),
            bluetooth:
                ref.watch(btInputDeviceProvider) != null &&
                    agent.platform != 'android' &&
                    error is! RcPinMismatchException
                ? BluetoothFallback(deviceId: _id)
                : null,
            pending: section == DeviceSection.networkGuard
                ? NetworkGuardPending(deviceId: _id)
                : null,
          ),
        ),
        _ => barred(const Center(child: CircularProgressIndicator())),
      }),
    );
  }

  /// Üstünde cihaz çubuğu duran bölümler.
  static bool _managed(DeviceSection s) =>
      s == DeviceSection.balance || s == DeviceSection.networkGuard;

  Widget _barred(DeviceSection section, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (section == DeviceSection.balance)
        BalanceDevices(deviceId: _id)
      else
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pagePadding(context)),
          child: ManagedDeviceBar(deviceId: _id, section: section),
        ),
      Expanded(child: child),
    ],
  );

  Widget _section(
    BuildContext context,
    PairedAgent agent,
    DeviceSection section,
    Capabilities? caps,
    String? platform,
  ) {
    if (section == DeviceSection.overview) {
      return widget.overview(context, caps);
    }
    if (caps == null) return const Center(child: CircularProgressIndicator());
    final state = visibleSections(
      caps,
      platform,
      pc: widget.processes != null,
    ).where((s) => s.def.id == section).firstOrNull;
    if (state == null && tabSections.contains(section)) {
      final none = SectionUnsupported(section: section, agent: agent);
      return _managed(section) ? _barred(section, none) : none;
    }
    if (state?.locked == true) return const LockedNotice();
    // Telefon tuşları, Bildirimler ve Kamera kendi nedenini gösterir.
    if (state != null &&
        !state.enabled &&
        section != DeviceSection.keys &&
        section != DeviceSection.notifications &&
        section != DeviceSection.camera) {
      final reason = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            capabilityReason(RcLocalizations.of(context), state.state),
            textAlign: TextAlign.center,
          ),
        ),
      );
      return _managed(section) ? _barred(section, reason) : reason;
    }
    final android = platform == 'android';
    return switch (section) {
      DeviceSection.overview => const SizedBox.shrink(),
      DeviceSection.screen => ScreenTab(deviceId: _id),
      DeviceSection.input => RemoteInputPage(deviceId: _id),
      DeviceSection.apps => AppsSection(
        deviceId: _id,
        caps: caps,
        processes: widget.processes,
      ),
      DeviceSection.shortcuts => ShortcutsPage(deviceId: _id, caps: caps),
      DeviceSection.presentation => PresentationPage(deviceId: _id, caps: caps),
      DeviceSection.files => FilesTab(agent: agent, caps: caps),
      DeviceSection.messages => ChatView(chat: (device: _id, client: null)),
      DeviceSection.call => CallPage(
        deviceId: _id,
        name: agent.displayName,
        video: caps.of(Cap.supportVideo) != CapabilityState.unsupported,
        add: caps.of(Cap.supportAdd) != CapabilityState.unsupported,
      ),
      DeviceSection.photoBackup => PhotoBackupPage(deviceId: _id),
      DeviceSection.folderSync => FolderSyncPage(deviceId: _id),
      DeviceSection.gamepad when caps.bluetooth => SectionBody(
        children: [
          RcBox(
            icon: Icons.bluetooth,
            title: RcLocalizations.of(context).sectionGamepad,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Text(RcLocalizations.of(context).btPadOnly),
                const SizedBox(height: 12),
                UseBluetoothButton(deviceId: _id, tab: InputTab.pad),
              ],
            ),
          ),
        ],
      ),
      DeviceSection.gamepad => GamepadPage(deviceId: _id),
      DeviceSection.notifications => NotificationsPage(deviceId: _id),
      DeviceSection.camera => CameraPage(deviceId: _id, caps: caps),
      DeviceSection.keys => SectionBody(
        children: [
          AndroidKeysSection(deviceId: _id, caps: caps),
          // Ekranı kilitleme erişilebilirlik eylemlerinden ayrı da desteklenebilir.
          if (caps.of(Cap.androidGlobalAction) == CapabilityState.unsupported)
            PowerSection(deviceId: _id, caps: caps, hideUnsupported: true),
        ],
      ),
      DeviceSection.audio => SectionBody(
        children: [
          AudioSection(deviceId: _id, caps: caps),
          if (hasPcAudio(ref, caps))
            PcAudioBox(deviceId: _id, caps: caps, options: true),
          if (android) AndroidAudioSection(deviceId: _id, caps: caps),
        ],
      ),
      DeviceSection.balance => BalanceView(deviceId: _id),
      DeviceSection.networkGuard => NetworkGuardSection(deviceId: _id),
      DeviceSection.power => SectionBody(
        children: [
          PendingPowerBanner(deviceId: _id),
          PowerSection(deviceId: _id, caps: caps),
        ],
      ),
    };
  }
}

/// Sıkı modda bölüm yerine görünür (ADR-0065).
class _StrictNotice extends ConsumerWidget {
  const _StrictNotice(this.deviceId);
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 40),
            const SizedBox(height: 12),
            Text(l10n.strictModeRemote, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                final api = ref.read(elevationProvider(deviceId).notifier).api;
                if (api != null) {
                  openElevation(context, api, deviceId: deviceId);
                }
              },
              child: Text(l10n.adminModeOpen),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kaydırılabilen bölüm içeriği; geniş pencerede satırlar uzayıp gitmez.
class SectionBody extends StatelessWidget {
  const SectionBody({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = pagePadding(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// Bağlantı koptuğunda panelin üstünde: deneme sayısı ve "Şimdi dene".
class _ReconnectBanner extends StatelessWidget {
  const _ReconnectBanner({required this.attempt, required this.onRetry});
  final int attempt;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.reconnectingAttempt(attempt),
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
            TextButton(onPressed: onRetry, child: Text(l10n.retryNow)),
          ],
        ),
      ),
    );
  }
}

/// Wi-Fi'den ulaşılamayan bilgisayarda Bluetooth'tan çalışanlar.
class BluetoothFallback extends StatelessWidget {
  const BluetoothFallback({super.key, required this.deviceId});
  final String deviceId;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return RcBox(
      icon: Icons.bluetooth,
      title: l10n.btFallback,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text(l10n.btFallbackHint),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              UseBluetoothButton(deviceId: deviceId, label: l10n.sectionInput),
              UseBluetoothButton(
                deviceId: deviceId,
                label: l10n.sectionGamepad,
                tab: InputTab.pad,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.canRetry,
    required this.onRetry,
    required this.onRemove,
    this.help,
    this.bluetooth,
    this.pending,
  });

  /// Cihaz dönünce gidecek değişiklikler.
  final Widget? pending;

  /// Ağ olmadan çalışanlar.
  final Widget? bluetooth;
  final String message;

  /// Hatayı çözen anlatım.
  final String? help;
  final bool canRetry;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (canRetry)
              FilledButton(onPressed: onRetry, child: Text(l10n.reconnect))
            else
              OutlinedButton(
                onPressed: onRemove,
                child: Text(l10n.removeDevice),
              ),
            HelpLinkButton(help),
            if (pending case final p?) ...[
              const SizedBox(height: 32),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: p,
              ),
            ],
            if (bluetooth case final b?) ...[const SizedBox(height: 32), b],
          ],
        ),
      ),
    );
  }
}
