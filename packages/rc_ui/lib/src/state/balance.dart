import 'dart:async';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/balance/balance_text.dart';
import '../screens/this_device/admin_gateway.dart';
import 'elevation.dart';
import 'panel_providers.dart';

/// Bilgisayarın yapabildiği eylemler; 5.2 öncesi yalnız uyarır ve kilitler.
List<BalanceAction> balanceActions(WidgetRef ref, String? deviceId) =>
    deviceId == null ||
        ref.read(capabilitiesProvider(deviceId)).value?.of(Cap.balanceDim) ==
            CapabilityState.available
    ? BalanceAction.values
    : const [BalanceAction.warn, BalanceAction.lock];

/// Ortak hesapta kilit ve uyku yoktur: ekranı ebeveynin parolası açar.
const balanceSharedActions = [BalanceAction.warn, BalanceAction.dim];

/// Bir bilgisayarın ([deviceId]) ya da bu bilgisayarın (null) süre sayacı; null: desteklenmiyor.
class BalanceNotifier extends AsyncNotifier<BalanceList?> {
  BalanceNotifier(this.deviceId);
  final String? deviceId;

  /// Kullanılan süre bu sıklıkta tazelenir; değişiklikler olayla hemen gelir.
  static const refreshEvery = Duration(seconds: 30);

  Future<BalanceApi?> _api() async {
    if (deviceId case final id?) {
      final ok = ref.watch(
        capabilitiesProvider(id).select(
          (c) => c.value?.of(Cap.balanceLimit) == CapabilityState.available,
        ),
      );
      if (!ok) return null;
      return (await ref.watch(agentSessionProvider(id).future)).balance;
    }
    final gw = await ref.watch(adminGatewayProvider.future);
    return gw is BalanceGateway ? (gw as BalanceGateway).balance : null;
  }

  BalanceApi? _source;
  int _changes = 0;

  @override
  Future<BalanceList?> build() async {
    _source = null;
    final api = await _api();
    if (api == null || !ref.mounted) return null;
    _source = api;
    final sub = api.changes.listen(
      (_) => unawaited(_refresh(api)),
      onError: (Object _) {},
    );
    if (deviceId == null) {
      // Yönetici Modu açılınca öteki hesapların kullanımı da gelir, kapanınca kalkar.
      ref.listen(
        elevationProvider(null).select((s) => s?.active),
        (_, _) => unawaited(_refresh(api)),
      );
    }
    final timer = Timer.periodic(refreshEvery, (_) => unawaited(_refresh(api)));
    ref.onDispose(() {
      sub.cancel();
      timer.cancel();
    });
    try {
      return await api.get();
    } on RcRemoteException catch (e) {
      // 5.0 öncesi servis ya da sayaç açılamadı.
      if (e.code == 'unknown_method' || e.reason == 'unsupported') return null;
      rethrow;
    }
  }

  Future<void> _refresh(BalanceApi api) async {
    final at = ++_changes;
    try {
      final next = await api.get();
      if (ref.mounted && identical(api, _source) && at == _changes) {
        state = AsyncData(next);
      }
    } catch (_) {} // sonraki tazelemede yeniden denenir
  }

  Future<AppList> apps() async {
    final api = _source;
    if (api == null) throw const RcConnectionClosedException();
    return api.apps();
  }

  Future<BalanceWeek> week(String sid, int back) async {
    final api = _source;
    if (api == null) throw const RcConnectionClosedException();
    return api.week(sid, back);
  }

  Future<void> change(Future<BalanceList> Function(BalanceApi api) f) async {
    final api = _source;
    if (api == null) throw const RcConnectionClosedException();
    final next = await f(api);
    _changes++; // süren tazeleme eski olabilir
    if (ref.mounted && identical(api, _source)) state = AsyncData(next);
  }
}

final balanceProvider = AsyncNotifierProvider.autoDispose
    .family<BalanceNotifier, BalanceList?, String?>(
      BalanceNotifier.new,
      retry: (_, _) => null,
    );

/// Süresi işleyen hesap: ekrandaki çocuk profili, yoksa Windows hesabı.
BalanceAccount? balanceOnScreen(List<BalanceAccount>? accounts) =>
    accounts?.where((a) => a.current && a.kid).firstOrNull ??
    accounts?.where((a) => a.current).firstOrNull;

/// Ekrandaki hesapta "Şimdi çocuk kullanıyor" varsa hesap; yoksa null.
BalanceAccount? balanceTrayChild(List<BalanceAccount>? accounts) =>
    switch (accounts?.where((a) => a.current && !a.kid).firstOrNull) {
      final a? when a.child == BalanceChild.on || a.child == BalanceChild.off =>
        a,
      _ => null,
    };

/// Menüden dokununca sayfa açılır: kapatmak parola ister, birden çok çocukta kim olduğu seçilir.
bool balanceTrayOpens(List<BalanceAccount>? accounts) =>
    balanceTrayChild(accounts)?.child == BalanceChild.on ||
    (accounts?.where((a) => a.kid).length ?? 0) > 1;

/// Bu bilgisayarda ekrandaki hesabın tepsi satırı; sınırı yoksa null.
String? balanceTrayLine(List<BalanceAccount>? accounts) {
  final l10n = lookupRcLocalizations(const Locale('tr'));
  switch (balanceOnScreen(accounts)?.now?.reason) {
    case BalanceReason.parent:
      return l10n.balanceNowParent;
    case BalanceReason.paused:
      return l10n.balanceNowPaused;
    case _:
  }
  final rule = balanceTrayRule(accounts);
  return rule == null
      ? null
      : balanceTrayText(l10n, rule, balanceOnScreen(accounts)!.day);
}

/// Bu kural için ek süre istenebilir: bugün uygulanıyor, istek beklemiyor.
bool balanceCanAsk(BalanceRule r) =>
    !r.skipped &&
    !r.off &&
    !r.exempt &&
    !r.asking &&
    !(r.isHours && r.until == null);

/// Tepside gösterilen, menüden ek süre istenen sınır.
BalanceRule? balanceTrayRule(List<BalanceAccount>? accounts) {
  final account = balanceOnScreen(accounts);
  if (account?.now?.reason == BalanceReason.parent) return null; // işlemiyor
  // Bilgisayarda uygulanan kural; bildirmiyorsa (eski servis, istisna) bilgisayarın sınırı.
  final now = account?.allRules
      .where((r) => r.id == account.now?.rule)
      .firstOrNull;
  if (now != null) return now;
  final apps = [...?account?.appRules.where((r) => !r.skipped)]
    ..sort((a, b) => a.remaining.compareTo(b.remaining));
  return account?.limit ?? account?.hours ?? apps.firstOrNull;
}
