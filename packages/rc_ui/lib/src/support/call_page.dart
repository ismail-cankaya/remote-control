import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/device/device_page.dart' show SectionBody;
import '../state/device_admin.dart';
import '../state/elevation.dart';
import '../theme/rc_colors.dart';
import '../widgets/admin_mode.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'call_text.dart';
import 'call_video.dart';
import 'support_call.dart';

/// Görüşme bilgisayarda sorulmadan başlar: Yönetici Modu açık ve bilgisayar izin veriyor
/// (ADR-0116). Kararı istek gelince bilgisayar verir, bu yalnız sayfanın yazılarıdır.
final directCallProvider = Provider.autoDispose.family<bool, String>(
  (ref, id) =>
      ref.watch(elevationProvider(id).select((s) => s?.active == true)) &&
      ref.watch(deviceSettingsProvider(id)).value?.allowDirectCall == true,
);

/// Görüşme sayfası (ADR-0067): ortamlar seçilir, görüşme istenir ya da başlatılır.
class CallPage extends ConsumerStatefulWidget {
  const CallPage({
    super.key,
    required this.deviceId,
    required this.name,
    this.video = false,
    this.add = false,
  });
  final String deviceId;
  final String name;

  /// Bilgisayar görüntülü görüşmeyi de destekliyor.
  final bool video;

  /// Süren görüşmeye ortam eklenebiliyor.
  final bool add;

  @override
  ConsumerState<CallPage> createState() => _CallPageState();
}

class _CallPageState extends ConsumerState<CallPage> {
  final _media = {SupportMedium.pcMic, SupportMedium.adminMic};
  var _busy = false;

  /// Reddedilen istek gibi, görüşme başlamadan gelen hata.
  Object? _error;

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final n = ref.read(supportCallProvider.notifier);
    try {
      await withAdminMode(
        context,
        widget.deviceId,
        () => n.start(widget.deviceId, widget.name, {..._media}),
      );
    } on RcRemoteException catch (e) {
      // Yönetici Modu penceresi kapatıldıysa söylenecek bir şey yok.
      if (mounted && e.reason != 'admin_required') setState(() => _error = e);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final call = ref.watch(supportCallProvider);
    final mine = call?.deviceId == widget.deviceId;
    if (call != null && call.live && mine) {
      return SectionBody(
        children: [_LiveCall(call, video: widget.video, add: widget.add)],
      );
    }
    final other = call != null && call.live;
    final direct = ref.watch(directCallProvider(widget.deviceId));
    final why = switch ((_error, call)) {
      (final Object e, _) => describeCallError(l10n, e),
      (_, SupportCall(:final ended?)) when mine => callEndText(l10n, ended),
      _ => null,
    };
    void toggle(SupportMedium m, bool on) =>
        setState(() => on ? _media.add(m) : _media.remove(m));
    return SectionBody(
      children: [
        if (why != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(liveRegion: true, child: Text(why)),
          ),
        SettingsGroup(
          children: [
            SwitchRow(
              title: l10n.callReceive,
              subtitle: l10n.callReceiveHint,
              value: _media.contains(SupportMedium.pcMic),
              onChanged: (v) => toggle(SupportMedium.pcMic, v),
            ),
            SwitchRow(
              title: l10n.callSend,
              subtitle: l10n.callSendHint,
              value: _media.contains(SupportMedium.adminMic),
              onChanged: (v) => toggle(SupportMedium.adminMic, v),
            ),
            if (widget.video) ...[
              SwitchRow(
                title: l10n.callVideoReceive,
                subtitle: l10n.callVideoReceiveHint,
                value: _media.contains(SupportMedium.pcCam),
                onChanged: (v) => toggle(SupportMedium.pcCam, v),
              ),
              SwitchRow(
                title: l10n.callVideoSend,
                subtitle: l10n.callVideoSendHint,
                value: _media.contains(SupportMedium.adminCam),
                onChanged: (v) => toggle(SupportMedium.adminCam, v),
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            icon: const Icon(Icons.call),
            label: Text(direct ? l10n.callStart : l10n.callRequest),
            onPressed: _busy || other || _media.isEmpty ? null : _start,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          other
              ? l10n.callOther(call.name)
              : direct
              ? l10n.callStartHint
              : l10n.callHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: c.muted),
        ),
      ],
    );
  }
}

class _LiveCall extends ConsumerWidget {
  const _LiveCall(this.call, {required this.video, required this.add});
  final SupportCall call;
  final bool video;
  final bool add;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final n = ref.read(supportCallProvider.notifier);
    final asking = call.state == SupportState.asking;
    final addable =
        add && call.state == SupportState.active && call.adding.isEmpty
        ? {
            for (final m in SupportMedium.values)
              if (!call.media.contains(m) && (video || !m.video)) m,
          }
        : const <SupportMedium>{};
    return RcBox(
      icon: Icons.call,
      title: call.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CallVideo(call, pcSide: false),
          CallStatus(call),
          CallNotes(call),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (!asking)
                for (final m in call.media)
                  CallActionButton(
                    label: switch (m) {
                      SupportMedium.pcMic => l10n.callStopReceive,
                      SupportMedium.adminMic => l10n.callStopSend,
                      SupportMedium.pcCam => l10n.callStopSee,
                      SupportMedium.adminCam => l10n.callStopShow,
                    },
                    icon: switch (m) {
                      SupportMedium.pcMic => Icons.volume_off_outlined,
                      SupportMedium.adminMic => Icons.mic_off_outlined,
                      SupportMedium.pcCam ||
                      SupportMedium.adminCam => Icons.videocam_off_outlined,
                    },
                    action: () => n.close(m),
                  ),
              for (final m in addable)
                CallActionButton(
                  label: mediumName(l10n, m.name),
                  icon: switch (m) {
                    SupportMedium.pcMic => Icons.volume_up_outlined,
                    SupportMedium.adminMic => Icons.mic_none,
                    SupportMedium.pcCam ||
                    SupportMedium.adminCam => Icons.videocam_outlined,
                  },
                  action: () =>
                      withAdminMode(context, call.deviceId, () => n.add({m})),
                ),
              if (call.peer case final peer?
                  when call.media.contains(SupportMedium.adminCam))
                CallActionButton(
                  label: l10n.callFlip,
                  icon: Icons.cameraswitch_outlined,
                  error: l10n.callCameraFailed,
                  action: peer.flipCamera,
                ),
              EndCallButton(
                label: asking ? l10n.callCancel : l10n.callEnd,
                onEnd: n.end,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Görüşmenin bir düğmesi; hata olursa altta yazılır ([error] verilmemişse nedeniyle).
class CallActionButton extends StatelessWidget {
  const CallActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.action,
    this.error,
  });
  final String label;
  final IconData icon;
  final Future<void> Function() action;
  final String? error;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: Icon(icon),
    label: Text(label),
    onPressed: () async {
      final l10n = RcLocalizations.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await action();
      } catch (e) {
        // Yönetici Modu penceresi kapatıldıysa söylenecek bir şey yok.
        if (e is RcRemoteException && e.reason == 'admin_required') return;
        messenger?.showSnackBar(
          SnackBar(content: Text(error ?? describeCallError(l10n, e))),
        );
      }
    },
  );
}

class EndCallButton extends StatelessWidget {
  const EndCallButton({super.key, required this.label, required this.onEnd});
  final String label;
  final Future<void> Function() onEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: scheme.error,
        foregroundColor: scheme.onError,
      ),
      icon: const Icon(Icons.call_end),
      label: Text(label),
      onPressed: () => unawaited(onEnd()),
    );
  }
}

/// Kabulü beklenen, kabul edilmeyen ve açılamayan ortamlar.
class CallNotes extends StatelessWidget {
  const CallNotes(this.call, {super.key});
  final SupportCall call;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final n in callNotes(RcLocalizations.of(context), call))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(liveRegion: true, child: Text(n)),
        ),
    ],
  );
}

/// Durum yazısı; bağlanınca geçen süre de.
class CallStatus extends StatefulWidget {
  const CallStatus(this.call, {super.key, this.compact = false});
  final SupportCall call;

  /// Tek satır: bağlanınca yalnız süre.
  final bool compact;

  @override
  State<CallStatus> createState() => _CallStatusState();
}

class _CallStatusState extends State<CallStatus> {
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.call.since != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = callStateText(RcLocalizations.of(context), widget.call);
    final since = widget.call.since;
    if (widget.compact) {
      return Semantics(
        label: text,
        liveRegion: true,
        excludeSemantics: true,
        child: Text(
          since == null ? text : callClock(DateTime.now().difference(since)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    return Row(
      children: [
        // Yalnız durum değişince okunur; süre her saniye okunmaz.
        Flexible(child: Semantics(liveRegion: true, child: Text(text))),
        if (since != null)
          ExcludeSemantics(
            child: Text(' · ${callClock(DateTime.now().difference(since))}'),
          ),
      ],
    );
  }
}

/// Görüşme sürerken öteki sayfaların üstündeki satır; dokununca görüşme sayfası açılır.
class CallBar extends ConsumerWidget {
  const CallBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final call = ref.watch(supportCallProvider);
    if (call == null || !call.live) return const SizedBox.shrink();
    final p = pagePadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 0, p, 8),
      child: NavRow(
        icon: Icons.call,
        title: call.name,
        subtitle: callStateText(l10n, call),
        onTap: () {
          final nav = ref.read(navProvider.notifier);
          if (call.deviceId case final id?
              when id != ref.read(navProvider).deviceId) {
            nav.openDevice(id);
          }
          nav.openSection(DeviceSection.call);
        },
      ),
    );
  }
}
