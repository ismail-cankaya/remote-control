import '../protocol/message.dart';
import 'elevation.dart' show RcRequestFn;

/// Güvenlik ağı motoruna giden yol (protokol §5.24, ADR-0085). İçeriğin biçimi network-guard
/// sözleşmesindedir; burada çözülmez.
abstract interface class NetguardApi {
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const {},
  ]);

  /// `netguard.changed`: durum, liste ya da yönetici değişti.
  Stream<void> get changes;
}

class NetguardClient implements NetguardApi {
  NetguardClient(this._request, this._events);
  final RcRequestFn _request;
  final Stream<RcEvent> _events;

  @override
  Future<Map<String, Object?>> call(
    String method, [
    Map<String, Object?> params = const {},
  ]) async {
    final r = await _request(method, params, const Duration(seconds: 15));
    return r is Map ? r.cast<String, Object?>() : const {};
  }

  @override
  Stream<void> get changes =>
      _events.where((e) => e.event == 'netguard.changed').map<void>((_) {});
}
