import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../state/panel_providers.dart';
import '../../widgets/rc_box.dart';
import '../panel/panel_common.dart';

bool hasFindPhone(Capabilities? caps) =>
    caps != null && caps.of(Cap.androidRing) != CapabilityState.unsupported;

/// **Telefonumu bul** kutusu (ADR-0054): telefonu çaldırır; telefonda susturulunca düğme döner.
class FindPhoneBox extends ConsumerStatefulWidget {
  const FindPhoneBox({
    super.key,
    required this.deviceId,
    required this.caps,
    this.showIcon = true,
  });
  final String deviceId;
  final Capabilities caps;
  final bool showIcon;

  @override
  ConsumerState<FindPhoneBox> createState() => _FindPhoneBoxState();
}

class _FindPhoneBoxState extends ConsumerState<FindPhoneBox> {
  var _ringing = false;
  var _busy = false;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _set(bool ringing) {
    _poll?.cancel();
    if (ringing) {
      _poll = Timer(const Duration(seconds: 2), () async {
        var still = false;
        try {
          still = await _session?.ring() ?? false;
        } catch (_) {
          // Bağlantı koptu: durum bilinmiyor, düğme başa döner.
        }
        if (mounted && !_busy) _set(still);
      });
    }
    setState(() => _ringing = ringing);
  }

  AgentSession? get _session =>
      ref.read(agentSessionProvider(widget.deviceId)).value;

  Future<void> _press() async {
    final s = _session;
    if (s == null || _busy) return;
    final on = !_ringing;
    _busy = true;
    var now = _ringing;
    await runAction(context, () async => now = await s.ring(on: on));
    _busy = false;
    if (mounted) _set(now);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final icon = widget.showIcon ? Icons.phonelink_ring_outlined : null;
    if (widget.caps.of(Cap.androidRing) != CapabilityState.available) {
      return RcBox(
        icon: icon,
        title: l10n.findPhone,
        disabledReason: l10n.findPhoneOff,
      );
    }
    return RcBox(
      icon: icon,
      title: l10n.findPhone,
      subtitle: _ringing ? l10n.findPhoneRinging : l10n.findPhoneHint,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonal(
            onPressed: () => unawaited(_press()),
            child: Text(_ringing ? l10n.findPhoneStop : l10n.findPhoneStart),
          ),
        ),
      ),
    );
  }
}
