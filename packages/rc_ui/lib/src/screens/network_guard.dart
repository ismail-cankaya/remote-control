import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:netguard_ui/netguard_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../nav/device_sections.dart';
import '../state/agent_session.dart';
import '../state/app_prefs.dart';
import '../state/guard_installer.dart';
import '../state/guard_store.dart';
import '../state/panel_providers.dart';
import '../state/pc_alerts.dart';
import '../state/phone_approval.dart';
import '../state/providers.dart';
import '../state/quick_approver.dart';
import '../widgets/managed_device_bar.dart';
import '../widgets/motion.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_group.dart';
import 'error_text.dart';
import 'guard_hub.dart';
import 'settings/pc_alert_settings.dart';
import 'this_device/admin_gateway.dart';

/// Güvenlik ağının sayfası (5.7.2, ADR-0085). Ekranlar `netguard_ui`'dedir; burada yalnız bağlantı,
/// parmak izi, bildirim ve cihaz seçimi vardır. Kendi kayar; sınırlı yükseklik ister.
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
  Widget build(BuildContext context) {
    _setLanguage(context);
    return _page();
  }

  Widget _page() {
    final l10n = RcLocalizations.of(context);
    final id = widget.deviceId;
    final p = pagePadding(context);
    final agent = id == null ? null : ref.watch(pairedAgentProvider(id));
    final bar = ListenableBuilder(
      listenable: _controller,
      builder: (_, _) => ManagedDeviceBar(
        deviceId: id,
        section: DeviceSection.networkGuard,
        detail: _role(l10n, _controller.status),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: EdgeInsets.fromLTRB(p, 0, p, 12), child: bar),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(p, 0, p, 24),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (id != null)
                      ListenableBuilder(
                        listenable: _controller,
                        builder: (_, _) => _controller.status?.manager ?? false
                            ? _AlertOffer(id)
                            : const SizedBox.shrink(),
                      ),
                    GuardView(
                      // Dil değişince yeniden kurulur.
                      key: ValueKey(guardLanguage),
                      controller: _controller,
                      name: id == null
                          ? l10n.thisDeviceTitle
                          : agent?.displayName ?? '',
                      bar: bar,
                      peers: id == null ? null : _Peers(ref, id),
                      onSetup: _setup,
                      onRetry: id == null
                          ? null
                          : () => ref
                                .read(agentSessionProvider(id).notifier)
                                .reconnect(),
                      installer: id == null
                          ? ref.watch(guardInstallerProvider)
                          : null,
                    ),
                    if (id == null) _Remove(_controller),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Bu cihazın oradaki yetkisi; henüz bilinmiyorsa null.
  static String? _role(RcLocalizations l10n, GuardStatus? s) => switch (s) {
    null => null,
    GuardStatus(ready: false) => guardGlanceText(l10n, switch (s.state) {
      'absent' => GuardGlance.absent,
      'update' => GuardGlance.update,
      _ => GuardGlance.stopped,
    }),
    GuardStatus(manager: true) => l10n.managedGuardYou,
    GuardStatus(hasManager: false) => l10n.guardHubNoManager,
    _ => l10n.managedGuardNo,
  };
}

/// Cihaza bağlanılamazken gönderilmeyi bekleyen değişiklikler; yoksa boş.
class NetworkGuardPending extends ConsumerStatefulWidget {
  const NetworkGuardPending({super.key, required this.deviceId});
  final String deviceId;

  @override
  ConsumerState<NetworkGuardPending> createState() =>
      _NetworkGuardPendingState();
}

class _NetworkGuardPendingState extends ConsumerState<NetworkGuardPending> {
  late final GuardController _controller;

  @override
  void initState() {
    super.initState();
    _controller = _openGuard(ref, widget.deviceId);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _setLanguage(context);
    return GuardPending(_controller);
  }
}

void _setLanguage(BuildContext context) =>
    guardLanguage = Localizations.localeOf(context).languageCode == 'en'
    ? GuardLanguage.en
    : GuardLanguage.tr;

/// [id] null: bu cihaz. Bağlantı yenilense de sayfa ve bekleyen değişiklikler durur.
GuardController _openGuard(WidgetRef ref, String? id) {
  final approver = ref.read(quickApproverProvider);
  return _Controller(
    _Link(ref, id),
    id: id ?? '',
    approver: id == null || approver == null
        ? null
        : _Approver(
            approver,
            id,
            ref.read(pairedAgentProvider(id))?.displayName,
            () => ref.read(l10nProvider),
            () => ref.read(appPrefsProvider).approveBy == ApproveBy.fingerprint,
          ),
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
    for (final a in ownAgents(
      _ref.read(pairedAgentsProvider).value ?? const [],
    ))
      if (a.deviceId != _id) (id: a.deviceId, name: a.displayName),
  ];

  @override
  GuardController open(String id) => _openGuard(_ref, id);
}

class _Link implements GuardLink {
  _Link(this._ref, this._id) {
    _container;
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

  /// Sayfa kapanırken de okunur.
  late final ProviderContainer _container = ProviderScope.containerOf(
    _ref.context,
    listen: false,
  );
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

  /// Parolayla açılınca telefonu tanıtır, sayfadaki parmak izi açılınca ayarı da açar (ADR-0114).
  /// true: durum değişti.
  Future<bool> _approval(String method, Map<String, Object?>? params) async {
    final id = _id;
    if (id == null || closing) return false;
    if (params case {'password': final String pw}
        when method == 'netguard.unlock') {
      return introduceApproval(
        _container,
        id,
        _container.read(agentSessionProvider(id)).value?.elevation,
        pw,
        params['account'] as String?,
      );
    }
    if (method == 'netguard.key') await turnOnApproval(_container);
    return false;
  }

  @override
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?>? params,
  ]) async {
    try {
      final api = await _api();
      final r = await api.call(method, params ?? const {});
      return await _approval(method, params)
          ? await api.call('netguard.status')
          : r;
    } catch (e) {
      throw GuardException(
        e is RcRemoteException ? e.reason ?? e.code : GuardException.offline,
        // Hata gelince sayfa kapanmış olabilir.
        describeActionError(_ref.read(l10nProvider), e),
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
  _Approver(this._a, this._id, this._name, this._l10n, this._onlyFingerprint);
  final QuickApprover _a;
  final String _id;
  final String? _name;
  final RcLocalizations Function() _l10n;
  final bool Function() _onlyFingerprint;

  Future<T> _try<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on QuickApproverException {
      throw GuardException('bad_signature', _l10n().quickApproveUnavailable);
    }
  }

  @override
  Future<bool> available() => _try(_a.available);
  @override
  Future<bool> has() => _try(() => _a.has(_id));
  @override
  Future<String> create() =>
      _try(() => _a.create(_id, onlyFingerprint: _onlyFingerprint()));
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
      subtitle: _name,
      cancel: cancel,
    ),
  );
}

/// Eklentiyi bu cihazdan kaldırır; kurulu değilse ya da uygulamadan kaldırılamıyorsa boş.
class _Remove extends ConsumerStatefulWidget {
  const _Remove(this.controller);
  final GuardController controller;

  @override
  ConsumerState<_Remove> createState() => _RemoveState();
}

class _RemoveState extends ConsumerState<_Remove> {
  var _busy = false;

  Future<void> _run(GuardRemover r) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await showRcDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.guardRemoveTitle),
        content: Text(l10n.guardRemoveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.guardRemoveYes),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await r.uninstall();
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.guardRemoveFailed)));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    ref.invalidate(guardSetupProvider);
    ref.invalidate(localGuardProvider);
    await widget.controller.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final installer = ref.watch(guardInstallerProvider);
    // Kurma kartı aynı sayfada: motorun durumu değişince kurulum yeniden okunur.
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (installer case final GuardRemover r
            when widget.controller.status != null &&
                widget.controller.status!.state != 'absent') {
          final l10n = RcLocalizations.of(context);
          return SettingsGroup(
            children: [
              ActionRow(
                title: l10n.guardRemove,
                subtitle: l10n.guardRemoveHint,
                label: l10n.guardRemoveYes,
                danger: true,
                onPressed: _busy ? null : () => _run(r),
              ),
            ],
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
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

String localGuardTitle(RcLocalizations l, bool local, GuardSetup? s) =>
    s?.outdated ?? false
    ? l.networkGuardUpdate
    : local || s?.installed != null
    ? l.guardHubInstalled
    : l.guardHubInstall;

String localGuardHint(RcLocalizations l, bool local, GuardSetup? s) =>
    s?.outdated ?? false
    ? l.networkGuardUpdate
    : local || s?.installed != null
    ? l.networkGuardLocal
    : l.networkGuardInstall;

Future<void> openLocalNetworkGuard(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: HelpTitle(
              RcLocalizations.of(context).sectionNetworkGuard,
              topic: 'guard-block',
            ),
          ),
          body: const NetworkGuardSection(deviceId: null),
        ),
      ),
    );
