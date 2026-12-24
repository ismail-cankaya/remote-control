import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netguard_ui/netguard_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/agent_session.dart';
import '../state/panel_providers.dart';
import '../state/pc_alerts.dart';
import '../state/providers.dart';
import '../state/quick_approver.dart';
import 'error_text.dart';
import 'settings/pc_alert_settings.dart';
import 'this_device/admin_gateway.dart';

/// Güvenlik ağının sayfası (5.7.2, ADR-0085). Ekranlar `netguard_ui`'dedir; burada yalnız bağlantı,
/// parmak izi ve bildirim vardır.
class NetworkGuardSection extends ConsumerStatefulWidget {
  const NetworkGuardSection({super.key, required this.deviceId});

  /// null: bu bilgisayar.
  final String? deviceId;

  @override
  ConsumerState<NetworkGuardSection> createState() =>
      _NetworkGuardSectionState();
}

class _NetworkGuardSectionState extends ConsumerState<NetworkGuardSection> {
  final _changes = StreamController<void>.broadcast();
  StreamSubscription<void>? _events;
  late final GuardController _controller;

  @override
  void initState() {
    super.initState();
    final id = widget.deviceId;
    // Bağlantı yenilense de sayfa ve bekleyen değişiklikler durur.
    if (id != null) {
      ref.listenManual(agentSessionProvider(id), (_, next) {
        if (next.value case final AgentSession s) _listen(s.netguard);
      }, fireImmediately: true);
    } else {
      unawaited(_api().then(_listen, onError: (Object _) {}));
    }
    final approver = ref.read(quickApproverProvider);
    _controller = GuardController(
      _Link(this),
      approver: id == null || approver == null ? null : _Approver(approver, id),
      local: id == null,
    );
  }

  void _listen(NetguardApi api) {
    if (_closing) return;
    _events?.cancel();
    _events = api.changes.listen(_changes.add, onError: (Object _) {});
    _changes.add(null);
  }

  @override
  void dispose() {
    _closing = true;
    _controller.dispose();
    _events?.cancel();
    unawaited(_changes.close());
    super.dispose();
  }

  NetguardApi? _last;
  bool _closing = false;

  Future<NetguardApi> _api() async {
    // Sayfa kapanırken kilitleme isteği son bağlantıya gider.
    if (_closing) return _last ?? (throw const RcConnectionClosedException());
    if (widget.deviceId case final id?) {
      return _last = (await ref.read(agentSessionProvider(id).future)).netguard;
    }
    final gw = await ref.read(adminGatewayProvider.future);
    if (gw is! NetguardGateway) throw const RcConnectionClosedException();
    return _last = (gw as NetguardGateway).netguard;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.deviceId case final id?)
        ListenableBuilder(
          listenable: _controller,
          builder: (_, _) => _controller.status?.manager ?? false
              ? _AlertOffer(id)
              : const SizedBox.shrink(),
        ),
      GuardView(controller: _controller),
    ],
  );
}

class _Link implements GuardLink {
  _Link(this._s);
  final _NetworkGuardSectionState _s;

  @override
  Stream<void> get changes => _s._changes.stream;

  @override
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?>? params,
  ]) async {
    try {
      return await (await _s._api()).call(method, params ?? const {});
    } catch (e) {
      throw GuardException(
        e is RcRemoteException ? e.reason ?? e.code : GuardException.offline,
        // Hata gelince sayfa kapanmış olabilir.
        describeActionError(lookupRcLocalizations(const Locale('tr')), e),
        seq: switch (e) {
          RcRemoteException(data: {'seq': final int n}) => n,
          _ => null,
        },
      );
    }
  }
}

/// Dijital dengedeki onay anahtarı burada da kullanılır (ADR-0076).
class _Approver implements GuardApprover {
  _Approver(this._a, this._id);
  final QuickApprover _a;
  final String _id;

  Future<T> _try<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on QuickApproverException {
      throw const GuardException('bad_signature', 'Parmak izi kullanılamıyor');
    }
  }

  @override
  Future<bool> available() => _try(_a.available);
  @override
  Future<bool> has() => _try(() => _a.has(_id));
  @override
  Future<String> create() => _try(() => _a.create(_id));
  @override
  Future<String?> sign(
    String nonce, {
    required String title,
    required String cancel,
  }) => _try(
    () => _a.sign(
      _id,
      'rc-netguard-unlock\n$_id\n$nonce',
      title: title,
      cancel: cancel,
    ),
  );
}

/// Güvenlik ağı durunca haber verilmesini önerir; açıksa ya da dinlenemiyorsa boş.
class _AlertOffer extends ConsumerWidget {
  const _AlertOffer(this.deviceId);
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pcAlertStateProvider(deviceId)).value;
    final agent = ref.watch(pairedAgentProvider(deviceId));
    if (state == null ||
        agent == null ||
        agent.platform == 'android' ||
        state.kinds.contains(PcAlertKind.guard)) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    return Row(
      children: [
        Expanded(child: Text(l10n.networkGuardAlertOffer)),
        TextButton(
          onPressed: () =>
              setPcAlert(context, ref, agent, PcAlertKind.guard, true),
          child: Text(l10n.messagesNotifyOn),
        ),
      ],
    );
  }
}

/// Bu bilgisayarda motor kurulu mu.
final localGuardProvider = FutureProvider.autoDispose<bool>((ref) async {
  final gw = await ref.watch(adminGatewayProvider.future);
  if (gw is! NetguardGateway) return false;
  final api = (gw as NetguardGateway).netguard;
  final sub = api.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  try {
    return (await api.call('netguard.status'))['state'] != 'absent';
  } on RcClientException {
    return false; // 5.7 öncesi servis
  }
}, retry: (_, _) => null);

Future<void> openLocalNetworkGuard(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(RcLocalizations.of(context).sectionNetworkGuard),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: const [
              Align(
                alignment: AlignmentDirectional.topStart,
                child: SizedBox(
                  width: 760,
                  child: NetworkGuardSection(deviceId: null),
                ),
              ),
            ],
          ),
        ),
      ),
    );
