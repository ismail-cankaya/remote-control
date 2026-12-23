import 'dart:async';
import 'dart:io';

import '../protocol/codec.dart';
import '../protocol/message.dart';
import 'errors.dart';

/// WebSocket üzerinde istek/yanıt eşleştirmesi ve olay akışı.
class RpcChannel {
  RpcChannel(this._ws, {this.defaultTimeout = const Duration(seconds: 10)}) {
    _ws.listen(
      _onData,
      onDone: _onDone,
      onError: (_) => _onDone(),
      cancelOnError: true,
    );
  }

  final WebSocket _ws;
  final Duration defaultTimeout;
  final _pending = <int, Completer<Object?>>{};
  final _events = StreamController<RcEvent>.broadcast();
  final _done = Completer<void>();
  var _nextId = 0;
  var _closed = false;

  Stream<RcEvent> get events => _events.stream;
  bool get isClosed => _closed;
  Future<void> get done => _done.future;

  void _onData(dynamic data) {
    if (data is! String) return;
    final RcMessage msg;
    try {
      msg = decodeMessage(data);
    } on RcProtocolException {
      return; // bozuk mesaj yok sayılır
    }
    switch (msg) {
      case RcResponse(:final id, :final result):
        _pending.remove(id)?.complete(result);
      case RcErrorResponse(:final id, :final error):
        _pending
            .remove(id)
            ?.completeError(
              RcRemoteException(error.code, error.message, error.data),
            );
      case RcEvent():
        if (!_events.isClosed) _events.add(msg); // kapanırken gelen son olay
      case RcRequest():
        break; // ajan kumandaya istek göndermez
    }
  }

  void _onDone() {
    if (_closed) return;
    _closed = true;
    for (final c in _pending.values) {
      c.completeError(const RcConnectionClosedException());
    }
    _pending.clear();
    _events.close();
    _done.complete();
  }

  Future<Object?> request(
    String method, [
    Map<String, Object?> params = const {},
    Duration? timeout,
  ]) {
    if (_closed) return Future.error(const RcConnectionClosedException());
    final id = ++_nextId;
    final text = encodeMessage(RcRequest(id, method, params));
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _ws.add(text);
    return completer.future.timeout(
      timeout ?? defaultTimeout,
      onTimeout: () {
        _pending.remove(id);
        throw RcTimeoutException(method);
      },
    );
  }

  Future<void> close() async {
    await _ws.close();
    _onDone();
  }
}
