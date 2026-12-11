import 'package:collection/collection.dart';

/// Bu paketin konuştuğu protokol sürümü.
const int kProtocolVersion = 1;

const _deep = DeepCollectionEquality();

/// Protokol mesaj zarfı: istek, başarılı yanıt, hata yanıtı veya olay.
sealed class RcMessage {
  const RcMessage();
}

/// `{"id", "method", "params"}`
final class RcRequest extends RcMessage {
  const RcRequest(this.id, this.method, [this.params = const {}]);

  final int id;
  final String method;
  final Map<String, Object?> params;

  @override
  bool operator ==(Object other) =>
      other is RcRequest &&
      other.id == id &&
      other.method == method &&
      _deep.equals(other.params, params);

  @override
  int get hashCode => Object.hash(id, method, _deep.hash(params));

  @override
  String toString() => 'RcRequest($id, $method, $params)';
}

/// `{"id", "result"}` — `result` `null` olabilir.
final class RcResponse extends RcMessage {
  const RcResponse(this.id, this.result);

  final int id;
  final Object? result;

  @override
  bool operator ==(Object other) =>
      other is RcResponse &&
      other.id == id &&
      _deep.equals(other.result, result);

  @override
  int get hashCode => Object.hash(id, _deep.hash(result));

  @override
  String toString() => 'RcResponse($id, $result)';
}

/// `{"id", "error": {"code", "message", "data"?}}`
final class RcErrorResponse extends RcMessage {
  const RcErrorResponse(this.id, this.error);

  final int id;
  final RcError error;

  @override
  bool operator ==(Object other) =>
      other is RcErrorResponse && other.id == id && other.error == error;

  @override
  int get hashCode => Object.hash(id, error);

  @override
  String toString() => 'RcErrorResponse($id, $error)';
}

/// Hata yanıtının gövdesi. Kodlar: `RcErrorCode`.
final class RcError {
  const RcError(this.code, this.message, [this.data]);

  final String code;
  final String message;
  final Object? data;

  @override
  bool operator ==(Object other) =>
      other is RcError &&
      other.code == code &&
      other.message == message &&
      _deep.equals(other.data, data);

  @override
  int get hashCode => Object.hash(code, message, _deep.hash(data));

  @override
  String toString() => 'RcError($code, $message, $data)';
}

/// `{"event", "data"}`
final class RcEvent extends RcMessage {
  const RcEvent(this.event, [this.data = const {}]);

  final String event;
  final Map<String, Object?> data;

  @override
  bool operator ==(Object other) =>
      other is RcEvent &&
      other.event == event &&
      _deep.equals(other.data, data);

  @override
  int get hashCode => Object.hash(event, _deep.hash(data));

  @override
  String toString() => 'RcEvent($event, $data)';
}

/// Mesaj protokole uymadığında fırlatılır.
final class RcProtocolException implements Exception {
  const RcProtocolException(this.message);

  final String message;

  @override
  String toString() => 'RcProtocolException: $message';
}
