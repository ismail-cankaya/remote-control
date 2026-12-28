import '../protocol/message.dart';
import 'elevation.dart' show RcRequestFn;

/// Dijital denge motoruna giden yol (protokol §5.23, ADR-0099). İçeriğin biçimi digital-balance
/// sözleşmesindedir; burada çözülmez.
class BalanceChannel {
  BalanceChannel(this.request, this._events);
  final RcRequestFn request;
  final Stream<RcEvent> _events;

  /// `balance.changed`: bir şey değişti, yeniden okunur.
  Stream<void> get changes =>
      _events.where((e) => e.event == 'balance.changed').map<void>((_) {});
}
