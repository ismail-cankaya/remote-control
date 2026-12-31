import 'package:digital_balance_ui/digital_balance_ui.dart' as ui;
import 'package:digital_balance_ui/digital_balance_ui.dart'
    hide balanceProvider;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import '../screens/balance_page.dart' show BalanceAskOffer, balanceComputers;
import '../screens/error_text.dart';
import '../screens/this_device/admin_gateway.dart';
import '../widgets/admin_mode.dart';
import 'app_prefs.dart';
import 'balance_link.dart';
import 'elevation.dart';
import 'panel_providers.dart';
import 'phone_approval.dart';
import 'providers.dart';
import 'quick_approver.dart';

/// Bir bilgisayarın ([deviceId]) ya da bu bilgisayarın (null) süre sayacı; değeri null:
/// desteklenmiyor.
AsyncNotifierProvider<BalanceNotifier, BalanceList?> balanceProvider(
  String? deviceId,
) => ui.balanceProvider(RcBalanceHost(deviceId));

/// Cihaz, günlük süre konabilen bir telefon (ADR-0111).
final phoneTimeProvider = Provider.autoDispose.family<bool, String>(
  (ref, id) => ref.watch(
    capabilitiesProvider(
      id,
    ).select((c) => c.value?.of(Cap.balancePhone) == CapabilityState.available),
  ),
);

/// Dijital denge motorunu bu bilgisayara kuran taraf; masaüstü uygulaması override eder.
final balanceInstallerProvider = Provider<BalanceInstaller?>((_) => null);

/// Dijital denge ekranlarının uygulamadan istedikleri (ADR-0099): bağlantı, Yönetici Modu, hata
/// metinleri ve telefonun onayı.
class RcBalanceHost extends BalanceHost {
  const RcBalanceHost(this.deviceId);

  /// null: bu bilgisayar.
  final String? deviceId;

  @override
  bool operator ==(Object other) =>
      other is RcBalanceHost && other.deviceId == deviceId;
  @override
  int get hashCode => Object.hash(RcBalanceHost, deviceId);

  @override
  bool get local => deviceId == null;

  @override
  String name(BuildContext context) => switch (deviceId) {
    final id? =>
      ProviderScope.containerOf(
            context,
            listen: false,
          ).read(pairedAgentProvider(id))?.displayName ??
          '',
    null => RcLocalizations.of(context).thisDeviceTitle,
  };

  @override
  Future<BalanceApi?> api(Ref ref) async {
    if (deviceId case final id?) {
      final ok = ref.watch(
        capabilitiesProvider(id).select(
          (c) => c.value?.of(Cap.balanceLimit) == CapabilityState.available,
        ),
      );
      if (!ok) return null;
      final s = await ref.watch(agentSessionProvider(id).future);
      if (s.balance case final ApprovalHooks b) {
        b.hook = _Hook(ref.container, id, s.elevation);
      }
      return s.balance;
    }
    final gw = await ref.watch(adminGatewayProvider.future);
    return gw is BalanceGateway ? (gw as BalanceGateway).balance : null;
  }

  @override
  Future<PhoneLimitApi?> phone(Ref ref) async {
    final id = deviceId;
    if (id == null || !ref.watch(phoneTimeProvider(id))) return null;
    return (await ref.watch(agentSessionProvider(id).future)).phoneTime;
  }

  /// Eşli bilgisayarlar ve masaüstü uygulamasında bu bilgisayarın kendisi.
  @override
  List<BalancePeer> peers(WidgetRef ref) {
    final paired = ref.watch(pairedAgentsProvider).value ?? const [];
    return [
      if (deviceId != null && ref.watch(balanceInstallerProvider) != null)
        (
          host: const RcBalanceHost(null),
          name: RcLocalizations.of(ref.context).thisDeviceTitle,
        ),
      for (final a in balanceComputers(ownAgents(paired)))
        if (a.deviceId != deviceId)
          (host: RcBalanceHost(a.deviceId), name: a.displayName),
    ];
  }

  @override
  void listenAdmin(Ref ref, void Function() changed) {
    if (!local) return;
    ref.listen(
      elevationProvider(null).select((s) => s?.active),
      (_, _) => changed(),
    );
  }

  @override
  bool canDim(WidgetRef ref) => switch (deviceId) {
    final id? =>
      ref.read(capabilitiesProvider(id)).value?.of(Cap.balanceDim) ==
          CapabilityState.available,
    null => true,
  };

  @override
  Future<T> admin<T>(BuildContext context, Future<T> Function() op) =>
      withAdminMode(context, deviceId, op);

  @override
  Future<bool> openAdmin(BuildContext context) async {
    final api = elevationApiOf(context, deviceId);
    return api != null && await openElevation(context, api, deviceId: deviceId);
  }

  @override
  Future<void> beginAdmin(
    BuildContext context, {
    required String password,
    String? account,
  }) async {
    final api = elevationApiOf(context, deviceId);
    if (api == null) return;
    final st = await api.status();
    if (!st.active && (account != null || st.parentPassword)) {
      await api.begin(password: password, account: account);
    }
  }

  @override
  Widget activity({required Widget child}) =>
      AdminModeActivity(deviceId: deviceId, child: child);

  /// Paketin kendi hataları bağlantının hatalarıyla aynı metni alır.
  static Object _error(Object e) => switch (e) {
    BalanceClosedError() => const RcConnectionClosedException(),
    BalanceFormatError(:final what) => RcProtocolMismatchException(what),
    _ => e,
  };

  @override
  String errorText(String language, Object error) => describeActionError(
    lookupRcLocalizations(Locale(language)),
    _error(error),
  );

  @override
  String proofErrorText(String language, Object error) =>
      describeElevationError(
        lookupRcLocalizations(Locale(language)),
        _error(error),
      );

  @override
  String? reasonOf(Object error) =>
      error is RcRemoteException ? error.reason : null;

  @override
  bool unsupported(Object error) =>
      error is RcRemoteException &&
      (error.code == 'unknown_method' || error.reason == 'unsupported');

  @override
  BalanceApprover? approver(WidgetRef ref) =>
      switch ((deviceId, ref.read(quickApproverProvider))) {
        (final id?, final a?) => _Approver(
          a,
          id,
          ref.read(pairedAgentProvider(id))?.displayName,
          ref.read(appPrefsProvider).approveBy == ApproveBy.fingerprint,
        ),
        _ => null,
      };

  @override
  Widget askOffer(String text) => switch (deviceId) {
    final id? => BalanceAskOffer(id, text),
    null => const SizedBox.shrink(),
  };
}

class _Hook implements ApprovalHook {
  const _Hook(this._ref, this._id, this._elevation);
  final ProviderContainer _ref;
  final String _id;
  final ElevationApi _elevation;

  @override
  Future<void> proven(String password, String? account) =>
      introduceApproval(_ref, _id, _elevation, password, account);

  /// Ayar açıkken Yönetici Modu'nun parolası telefonu tanıtmıştır.
  @override
  Future<bool> known() async =>
      _ref.read(appPrefsProvider).approveBy != ApproveBy.off &&
      (await _elevation.status()).key == true;

  @override
  Future<void> registered() => turnOnApproval(_ref);
}

class _Approver implements BalanceApprover {
  const _Approver(this._approver, this._id, this._name, this._onlyFingerprint);
  final QuickApprover _approver;
  final String _id;

  /// Onay penceresindeki bilgisayar adı.
  final String? _name;
  final bool _onlyFingerprint;

  /// Anahtar geçersizse ekranlar parola sorar.
  static Future<T> _guard<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on QuickApproverException {
      throw const BalanceApproverError();
    }
  }

  @override
  bool ready(WidgetRef ref) =>
      ref.watch(quickApproverReadyProvider).value == true;
  @override
  Future<bool> has() => _guard(() => _approver.has(_id));
  @override
  Future<String> create() =>
      _guard(() => _approver.create(_id, onlyFingerprint: _onlyFingerprint));
  @override
  Future<void> delete() => _guard(() => _approver.delete(_id));
  @override
  Future<String?> sign(
    BalanceQuick q,
    String nonce, {
    required String title,
    required String cancel,
  }) => _guard(
    () => _approver.sign(
      _id,
      q.signedText(_id, nonce),
      title: title,
      subtitle: _name,
      cancel: cancel,
    ),
  );
}
