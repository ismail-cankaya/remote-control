import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../bluetooth_input/bt_device.dart';
import '../../bluetooth_input/remote_input.dart';
import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../state/panel_providers.dart';
import '../../state/providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/motion.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../bluetooth_input_page.dart';
import '../error_text.dart';
import 'input_tabs.dart';

/// Bilgisayarın "Fare ve klavye" bölümü (yalnız telefonda, ADR-0056): olaylar açık bağlantıdan
/// gider, ekran yayını gerekmez.
class RemoteInputPage extends ConsumerStatefulWidget {
  const RemoteInputPage({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<RemoteInputPage> createState() => _RemoteInputPageState();
}

class _RemoteInputPageState extends ConsumerState<RemoteInputPage> {
  late final AppLifecycleListener _lifecycle;
  NetInputSender? _sender;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: () => _sender?.releaseAll());
    ref.listenManual(
      agentSessionProvider(widget.deviceId).select((s) => s.value),
      (_, s) => _use(s),
      fireImmediately: true,
    );
  }

  /// Yeniden bağlanınca olaylar yeni oturuma gider.
  void _use(AgentSession? s) {
    _sender?.close();
    _sender = s == null
        ? null
        : NetInputSender(
            s.sendInput,
            onResult: (e) {
              if (!mounted || (e == null && _error == null)) return;
              setState(() => _error = e);
            },
          );
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sender?.close();
    super.dispose();
  }

  String _message(RcLocalizations l10n, Object e) => switch (e) {
    RcRemoteException(reason: 'input_blocked') => l10n.inputBlocked,
    _ => describeActionError(l10n, e),
  };

  /// Yönetici pencereleri girişi sessizce atar; ajan bunu bilemez, kullanıcıya söylenir.
  Future<void> _help() => showRcDialog<void>(
    context: context,
    builder: (context) {
      final l10n = RcLocalizations.of(context);
      return AlertDialog(
        scrollable: true,
        title: Text(l10n.inputNotWorking),
        content: Text(l10n.inputNetHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.filesOk),
          ),
          UseBluetoothButton(deviceId: widget.deviceId, replace: true),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final p = pagePadding(context);
    final sender = _sender;
    if (sender == null) return const SizedBox.shrink();
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: EdgeInsets.fromLTRB(p, 0, p, 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _message(l10n, error),
                style: TextStyle(color: c.danger),
              ),
            ),
          ),
        Expanded(
          child: InputTabs(key: ObjectKey(sender), sender: sender),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 4),
          child: TextButton(
            onPressed: _help,
            child: Text(l10n.inputNotWorking),
          ),
        ),
      ],
    );
  }
}

/// Aynı işi Bluetooth'tan yapan sayfayı açar; Bluetooth'suz kurulumda görünmez.
class UseBluetoothButton extends ConsumerWidget {
  const UseBluetoothButton({
    super.key,
    required this.deviceId,
    this.tab = InputTab.mouse,
    this.label,
    this.replace = false,
  });
  final String deviceId;
  final InputTab tab;
  final String? label;

  /// Açık pencere önce kapanır.
  final bool replace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(btInputDeviceProvider) == null) {
      return const SizedBox.shrink();
    }
    final agent = ref.watch(pairedAgentProvider(deviceId));
    return SoftButton(
      icon: Icons.bluetooth,
      label: label ?? RcLocalizations.of(context).useBluetooth,
      onPressed: () {
        final nav = Navigator.of(context, rootNavigator: true);
        if (replace) nav.pop();
        openBluetoothInput(
          nav.context,
          computer: agent?.name,
          title: agent?.displayName,
          tab: tab,
        );
      },
    );
  }
}
