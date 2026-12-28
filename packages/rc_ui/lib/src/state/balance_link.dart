import 'package:digital_balance_ui/digital_balance_ui.dart';
import 'package:rc_core/rc_core.dart';

/// Bağlantının üstünde Dijital denge istekleri (ADR-0099).
BalanceApi balanceApi(BalanceChannel channel) => BalanceClient(_Link(channel));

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
