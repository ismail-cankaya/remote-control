import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import '../screens/device/device_page.dart' show SectionBody;
import '../theme/rc_colors.dart';
import '../widgets/admin_mode.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'call_text.dart';
import 'support_call.dart';

/// Yöneticinin görüşme sayfası (ADR-0067): ortamlar seçilir, bilgisayarda kabul beklenir.
class CallPage extends ConsumerStatefulWidget {
  const CallPage({super.key, required this.deviceId, required this.name});
  final String deviceId;
  final String name;

  @override
  ConsumerState<CallPage> createState() => _CallPageState();
}

class _CallPageState extends ConsumerState<CallPage> {
  final _media = {...SupportMedium.values};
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
      return SectionBody(children: [_LiveCall(call)]);
    }
    final other = call != null && call.live;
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
          ],
        ),
        const SizedBox(height: 16),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.icon(
            icon: const Icon(Icons.call),
            label: Text(l10n.callRequest),
            onPressed: _busy || other || _media.isEmpty ? null : _start,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          other ? l10n.callOther(call.name) : l10n.callHint,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: c.muted),
        ),
      ],
    );
  }
}

class _LiveCall extends ConsumerWidget {
  const _LiveCall(this.call);
  final SupportCall call;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final n = ref.read(supportCallProvider.notifier);
    final asking = call.state == SupportState.asking;
    return RcBox(
      icon: Icons.call,
      title: call.name,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CallStatus(call),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              if (!asking)
                for (final m in call.media)
                  CloseMediumButton(
                    label: switch (m) {
                      SupportMedium.pcMic => l10n.callStopReceive,
                      SupportMedium.adminMic => l10n.callStopSend,
                    },
                    icon: switch (m) {
                      SupportMedium.pcMic => Icons.volume_off_outlined,
                      SupportMedium.adminMic => Icons.mic_off_outlined,
                    },
                    onClose: () => n.close(m),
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

/// Bir ortamı kapatır; sonuncusu görüşmeyi de bitirir.
class CloseMediumButton extends StatelessWidget {
  const CloseMediumButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onClose,
  });
  final String label;
  final IconData icon;
  final Future<void> Function() onClose;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: Icon(icon),
    label: Text(label),
    onPressed: () async {
      final l10n = RcLocalizations.of(context);
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await onClose();
      } catch (e) {
        messenger?.showSnackBar(
          SnackBar(content: Text(describeCallError(l10n, e))),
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

/// Durum yazısı; bağlanınca geçen süre de.
class CallStatus extends StatefulWidget {
  const CallStatus(this.call, {super.key});
  final SupportCall call;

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
    final text = callStateText(RcLocalizations.of(context), widget.call.state);
    final since = widget.call.since;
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
        subtitle: callStateText(l10n, call.state),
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
