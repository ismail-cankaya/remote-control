import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import '../state/incoming_calls.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';

/// Telefon çalarken pencerenin üstünde, açık sayfa ne olursa olsun görünen şerit (ADR-0060).
class IncomingCallBar extends ConsumerStatefulWidget {
  const IncomingCallBar({super.key});

  @override
  ConsumerState<IncomingCallBar> createState() => _IncomingCallBarState();
}

class _IncomingCallBarState extends ConsumerState<IncomingCallBar> {
  /// Kullanıcının gizlediği aramalar.
  final _hidden = <String>{};

  @override
  Widget build(BuildContext context) {
    final calls = [
      for (final c in ref.watch(ringingCallsProvider))
        if (!_hidden.contains(c.$2.id)) c,
    ];
    if (calls.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (id, c) in calls)
                _CallCard(
                  key: ValueKey(c.id),
                  deviceId: id,
                  call: c,
                  onHide: () => setState(() => _hidden.add(c.id)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallCard extends ConsumerStatefulWidget {
  const _CallCard({
    super.key,
    required this.deviceId,
    required this.call,
    required this.onHide,
  });
  final String deviceId;
  final PhoneCall call;
  final VoidCallback onHide;

  @override
  ConsumerState<_CallCard> createState() => _CallCardState();
}

class _CallCardState extends ConsumerState<_CallCard> {
  var _busy = false;
  Object? _error;

  Future<void> _run(Future<void> Function(IncomingCallsNotifier) f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f(ref.read(incomingCallsProvider(widget.deviceId).notifier));
    } catch (e) {
      // Bu arada biten aramanın şeridi zaten kalkar.
      if (mounted && !(e is RcRemoteException && e.reason == 'ended')) {
        setState(() => _error = e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final call = widget.call;
    final caller = call.caller.isEmpty ? l10n.callUnknown : call.caller;
    final device =
        ref.watch(pairedAgentProvider(widget.deviceId))?.displayName ?? '';
    final error = _error;
    Widget button(
      String label,
      String say,
      Future<void> Function(IncomingCallsNotifier) f, {
      bool filled = false,
    }) {
      final child = Text(label, semanticsLabel: say);
      final press = _busy ? null : () => _run(f);
      return filled
          ? FilledButton(onPressed: press, child: child)
          : TextButton(onPressed: press, child: child);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Card(
        elevation: 8,
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
          child: Row(
            children: [
              const ExcludeSemantics(child: Icon(Icons.ring_volume)),
              const SizedBox(width: 14),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.callTitle,
                          style: text.bodySmall?.copyWith(color: c.muted),
                        ),
                        Text(
                          caller,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleMedium,
                        ),
                        Text(
                          call.silenced
                              ? l10n.callSilenced
                              : l10n.callDetail(call.app, device),
                          style: text.bodySmall?.copyWith(color: c.muted),
                        ),
                        if (error != null)
                          Text(
                            switch (error) {
                              RcRemoteException(reason: 'not_silenced') =>
                                l10n.callSilenceFailed,
                              RcRemoteException(reason: 'not_done') =>
                                l10n.callActionFailed,
                              _ => describeActionError(l10n, error),
                            },
                            style: text.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [
                    if (!call.silenced)
                      button(
                        l10n.callSilence,
                        l10n.callSilenceLabel(caller),
                        (n) => n.silence(call.id),
                        filled: !call.canAnswer,
                      ),
                    if (call.canDecline)
                      button(
                        l10n.callDecline,
                        l10n.callDeclineLabel(caller),
                        (n) => n.decline(call.id),
                      ),
                    if (call.canAnswer)
                      button(
                        l10n.callAnswer,
                        l10n.callAnswerLabel(caller),
                        (n) => n.answer(call.id),
                        filled: true,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.callHide,
                icon: const Icon(Icons.close),
                onPressed: widget.onHide,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
