import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../state/app_prefs.dart';
import '../state/desktop_tray.dart';
import '../widgets/page_frame.dart';
import 'call_page.dart';
import 'call_text.dart';
import 'call_video.dart';
import 'support_call.dart';
import 'support_peer.dart';

const _route = 'pcCall';

/// Kabul edilen görüşmeye katılır ve penceresini açar. Süren sayfa kapanmaz: görüşme üstüne
/// gelir. Pencere kapatılsa da görüşme sürer; ekranın üstündeki gösterge ve Bitir düğmesi durur.
Future<void> joinRequestedCall(
  ProviderContainer container,
  NavigatorState nav,
  DesktopTray tray,
) async {
  final ticket = await tray.takeCall();
  if (ticket == null) return;
  final joined = await container
      .read(pcSupportCallProvider.notifier)
      .join(ticket);
  if (!joined || !nav.mounted) return;
  var open = false;
  nav.popUntil((r) {
    open = r.settings.name == _route;
    return true;
  });
  if (open) return;
  unawaited(
    nav.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: _route),
        builder: (_) => const PcCallPage(),
      ),
    ),
  );
}

/// Bilgisayardaki görüşme penceresi: kiminle, hangi ortamlar açık, kapatma düğmeleri.
class PcCallPage extends ConsumerWidget {
  const PcCallPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final p = pagePadding(context);
    final call = ref.watch(pcSupportCallProvider);
    final n = ref.read(pcSupportCallProvider.notifier);
    if (call == null) return Scaffold(appBar: AppBar());
    final cam = call.media.contains(SupportMedium.pcCam);
    final mic = call.media.contains(SupportMedium.pcMic);
    return Scaffold(
      appBar: AppBar(
        title: HelpTitle(l10n.callPcTitle(call.name), topic: 'voice-call'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(p, 8, p, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (call.ended case final e?)
                Semantics(
                  liveRegion: true,
                  child: Text(callEndText(l10n, e), style: text.titleMedium),
                )
              else ...[
                CallVideo(call, pcSide: true),
                DefaultTextStyle.merge(
                  style: text.titleMedium,
                  child: CallStatus(call),
                ),
                CallNotes(call),
                const SizedBox(height: 16),
                _Line(
                  icon: mic ? Icons.mic : Icons.mic_off_outlined,
                  text: mic ? l10n.callPcMicOn(call.name) : l10n.callPcMicOff,
                ),
                if (cam)
                  _Line(
                    icon: Icons.videocam,
                    text: l10n.callPcCamOn(call.name),
                  ),
                if (call.media.contains(SupportMedium.adminMic))
                  _Line(
                    icon: Icons.volume_up_outlined,
                    text: l10n.callPcSoundOn(call.name),
                  ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (mic)
                      CallActionButton(
                        label: l10n.callPcStopMic,
                        icon: Icons.mic_off_outlined,
                        action: () => n.close(SupportMedium.pcMic),
                      ),
                    if (call.media.contains(SupportMedium.adminMic))
                      CallActionButton(
                        label: l10n.callPcStopSound,
                        icon: Icons.volume_off_outlined,
                        action: () => n.close(SupportMedium.adminMic),
                      ),
                    if (cam) ...[
                      CallActionButton(
                        label: l10n.callPcStopCam,
                        icon: Icons.videocam_off_outlined,
                        action: () => n.close(SupportMedium.pcCam),
                      ),
                      if (call.peer case final peer?) CallCameraButton(peer),
                    ],
                    if (call.media.contains(SupportMedium.adminCam))
                      CallActionButton(
                        label: l10n.callPcStopVideo,
                        icon: Icons.hide_image_outlined,
                        action: () => n.close(SupportMedium.adminCam),
                      ),
                    EndCallButton(label: l10n.callEnd, onEnd: n.end),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kamera seçimi; tek kamera varken yer kaplamaz. Seçim sonraki görüşmede de kullanılır.
class CallCameraButton extends ConsumerStatefulWidget {
  const CallCameraButton(this.peer, {super.key});
  final SupportPeer peer;

  @override
  ConsumerState<CallCameraButton> createState() => _CallCameraButtonState();
}

class _CallCameraButtonState extends ConsumerState<CallCameraButton> {
  late final Future<List<SupportCamera>> _all = widget.peer
      .cameras()
      .catchError((Object _) => const <SupportCamera>[]);

  Future<void> _pick(String id) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final prefs = ref.read(appPrefsProvider.notifier);
    try {
      await widget.peer.useCamera(id);
      await prefs.change((p) => p.copyWith(callCamera: id));
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.callCameraFailed)));
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _all,
    builder: (context, all) {
      final list = all.data ?? const [];
      if (list.length < 2) return const SizedBox.shrink();
      return MenuAnchor(
        menuChildren: [
          for (final c in list)
            MenuItemButton(
              leadingIcon: Icon(
                c.id == widget.peer.camera ? Icons.check : null,
              ),
              onPressed: () => unawaited(_pick(c.id)),
              child: Text(c.name),
            ),
        ],
        builder: (context, menu, _) => OutlinedButton.icon(
          icon: const Icon(Icons.cameraswitch_outlined),
          label: Text(RcLocalizations.of(context).callPickCamera),
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        ),
      );
    },
  );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, size: 22),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
