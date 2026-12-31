import 'package:digital_balance_ui/digital_balance_ui.dart';
import 'package:rc_core/rc_core.dart';

const _timeout = Duration(seconds: 10);

/// Bağlantının üstünde Dijital denge istekleri (ADR-0099).
BalanceApi balanceApi(BalanceChannel channel) => _Client(_Link(channel));

/// Dijital denge isteklerinin parmak iziyle onaya (ADR-0114) dokunan yerleri.
abstract interface class ApprovalHook {
  /// Hızlı işlem parolayla yapıldı.
  Future<void> proven(String password, String? account);

  /// Bilgisayar bu telefonu zaten tanıyor: sayfanın ürettiği anahtar eskidir, gönderilmez.
  Future<bool> known();

  /// Sayfadaki anahtar bilgisayara tanıtıldı.
  Future<void> registered();
}

class _Client extends BalanceClient with ApprovalHooks {
  _Client(super._link);

  @override
  Future<BalanceList> quickKey(String key) =>
      hookedKey(key, () => super.quickKey(key));

  @override
  Future<BalanceList> quick(
    BalanceQuick q, {
    String? signature,
    String? account,
    String? password,
  }) => hookedQuick(
    password,
    account,
    () => super.quick(
      q,
      signature: signature,
      account: account,
      password: password,
    ),
  );
}

/// [hook]'u çağıran istemci; testin sahtesi de kullanır.
mixin ApprovalHooks implements BalanceApi {
  ApprovalHook? hook;

  Future<BalanceList> hookedKey(
    String key,
    Future<BalanceList> Function() send,
  ) async {
    if (key.isEmpty) return send();
    if (await hook?.known() ?? false) return get();
    final r = await send();
    await hook?.registered();
    return r;
  }

  Future<BalanceList> hookedQuick(
    String? password,
    String? account,
    Future<BalanceList> Function() send,
  ) async {
    final r = await send();
    if (password != null) await hook?.proven(password, account);
    return r;
  }
}

class _Link implements BalanceLink {
  const _Link(this._c);
  final BalanceChannel _c;

  @override
  Future<Object?> request(
    String method,
    Map<String, Object?> params,
    Duration timeout,
  ) => _c.request(method, params, timeout);

  @override
  Stream<void> get changes => _c.changes;
}

/// Telefonun günlük süresi (protokol §5.26, ADR-0111).
class PhoneTimeClient implements PhoneLimitApi {
  const PhoneTimeClient(this._c);
  final BalanceChannel _c;

  Future<Map<String, Object?>> _ask(
    String method, [
    Map<String, Object?> params = const {},
  ]) async =>
      switch (await _c.request('balance.phone.$method', params, _timeout)) {
        final Map<String, Object?> m => m,
        _ => throw const BalanceFormatError('sonuç'),
      };

  Future<PhoneLimit> _change(
    String method,
    Map<String, Object?> params,
  ) async => PhoneLimit.fromJson(await _ask(method, params));

  @override
  Future<PhoneLimit> get() => _change('get', const {});

  @override
  Future<PhoneLimit> set({
    required List<int> days,
    required int from,
    required int to,
    required Set<String> apps,
  }) => _change('set', {
    'days': days,
    'from': from,
    'to': to,
    'apps': [...apps],
  });

  @override
  Future<PhoneLimit> give(int minutes) => _change('give', {'minutes': minutes});

  @override
  Future<PhoneLimit> free(bool on) => _change('free', {'on': on});

  @override
  Future<List<ChildModeApp>> apps() async => [
    if ((await _ask('apps'))['apps'] case final List<Object?> l)
      for (final a in l)
        if (a case {'id': final String id, 'name': final String name})
          (package: id, label: name),
  ];
}
