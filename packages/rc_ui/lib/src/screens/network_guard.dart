import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netguard_ui/netguard_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/agent_session.dart';
import '../state/guard_installer.dart';
import '../state/guard_store.dart';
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
  late final GuardController _controller;
  Future<void> Function()? _setup;

  @override
  void initState() {
    super.initState();
    _controller = _openGuard(ref, widget.deviceId);
    if (widget.deviceId == null) unawaited(_findSetup());
  }

  Future<void> _findSetup() async {
    try {
      final gw = await ref.read(adminGatewayProvider.future);
      if (gw case final NetguardSetupGateway g when mounted) {
        setState(() => _setup = g.openNetguardSetup);
      }
    } on Object {
      return; // sayfa hatayı kendi gösterir
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
      GuardView(
        controller: _controller,
        peers: switch (widget.deviceId) {
          final id? => _Peers(ref, id),
          null => null,
        },
        onSetup: _setup,
        installer: widget.deviceId == null
            ? ref.watch(guardInstallerProvider)
            : null,
      ),
    ],
  );
}

/// [id] null: bu cihaz. Bağlantı yenilense de sayfa ve bekleyen değişiklikler durur.
GuardController _openGuard(WidgetRef ref, String? id) {
  final approver = ref.read(quickApproverProvider);
  return _Controller(
    _Link(ref, id),
    id: id ?? '',
    approver: id == null || approver == null ? null : _Approver(approver, id),
    // Cihazın başındaki sayfa kural değiştirmez; bekleyeni olmaz.
    store: id == null ? null : ref.read(guardStoreProvider),
    local: id == null,
  );
}

class _Controller extends GuardController {
  _Controller(
    _Link super.link, {
    super.id,
    super.approver,
    super.store,
    super.local,
  });

  @override
  void dispose() {
    final l = link as _Link;
    l.closing = true;
    super.dispose(); // son bağlantıya kilitleme isteğini yollar
    l.close();
  }
}

/// Kuralların ortak olabileceği öteki eşli cihazlar.
class _Peers implements GuardPeers {
  _Peers(this._ref, this._id);
  final WidgetRef _ref;
  final String _id;

  @override
  List<({String id, String name})> get others => [
    for (final a in _ref.read(pairedAgentsProvider).value ?? const [])
      if (a.deviceId != _id) (id: a.deviceId, name: a.displayName),
  ];

  @override
  GuardController open(String id) => _openGuard(_ref, id);
}

class _Link implements GuardLink {
  _Link(this._ref, this._id) {
    if (_id case final id?) {
      _session = _ref.listenManual<AsyncValue<AgentSession>>(
        agentSessionProvider(id),
        (_, next) {
          if (next.value case final s?) _listen(s.netguard);
        },
        fireImmediately: true,
      );
    } else {
      unawaited(_api().then(_listen, onError: (Object _) {}));
    }
  }
  final WidgetRef _ref;
  final String? _id;
  final _changes = StreamController<void>.broadcast();
  ProviderSubscription<Object?>? _session;
  StreamSubscription<void>? _events;
  NetguardApi? _last;
  bool closing = false;

  @override
  Stream<void> get changes => _changes.stream;

  void _listen(NetguardApi api) {
    if (closing) return;
    _events?.cancel();
    _events = api.changes.listen(_changes.add, onError: (Object _) {});
    _changes.add(null);
  }

  void close() {
    _session?.close();
    _events?.cancel();
    unawaited(_changes.close());
  }

  Future<NetguardApi> _api() async {
    // Sayfa kapanırken kilitleme isteği son bağlantıya gider.
    if (closing) return _last ?? (throw const RcConnectionClosedException());
    if (_id case final id?) {
      return _last = (await _ref.read(agentSessionProvider(id).future))
          .netguard;
    }
    final gw = await _ref.read(adminGatewayProvider.future);
    if (gw is! NetguardGateway) throw const RcConnectionClosedException();
    return _last = (gw as NetguardGateway).netguard;
  }

  @override
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?>? params,
  ]) async {
    try {
      return await (await _api()).call(method, params ?? const {});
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
