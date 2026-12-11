import 'dart:convert';

import 'limits.dart';
import 'message.dart';

const int _maxId = 9007199254740991; // 2^53 - 1

/// Ham JSON metnini bir [RcMessage]'a çözer.
///
/// Protokole uymayan her girdi için [RcProtocolException] fırlatır
/// (sınıflandırma kuralları: `protocol/README.md` §2).
RcMessage decodeMessage(String raw) {
  checkDepth(raw);
  final Object? root;
  try {
    root = jsonDecode(raw);
  } on FormatException catch (e) {
    throw RcProtocolException('JSON çözülemedi: ${e.message}');
  }
  if (root is! Map<String, Object?>) {
    throw const RcProtocolException('Kök değer JSON nesnesi olmalı');
  }

  final hasMethod = root.containsKey('method');
  final hasEvent = root.containsKey('event');
  if (hasMethod && hasEvent) {
    throw const RcProtocolException('method ve event birlikte olamaz');
  }
  if (hasMethod) {
    return RcRequest(_id(root), _name(root, 'method'), _object(root, 'params'));
  }
  if (hasEvent) {
    return RcEvent(_name(root, 'event'), _object(root, 'data'));
  }

  final hasResult = root.containsKey('result');
  final hasError = root.containsKey('error');
  if (hasResult == hasError) {
    throw const RcProtocolException(
      'Yanıtta result veya error alanlarından tam olarak biri olmalı',
    );
  }
  final id = _id(root);
  if (hasResult) return RcResponse(id, root['result']);
  return RcErrorResponse(id, _error(root['error']));
}

/// Mesajı kanonik JSON metnine kodlar.
///
/// Geçersiz mesajda (id aralık dışı, boş method/event/hata kodu, JSON'a çevrilemeyen değer)
/// [RcProtocolException] fırlatır.
String encodeMessage(RcMessage message) {
  final Map<String, Object?> json = switch (message) {
    RcRequest(:final id, :final method, :final params) => {
      'id': _checkId(id),
      'method': _checkName('method', method),
      'params': params,
    },
    RcResponse(:final id, :final result) => {
      'id': _checkId(id),
      'result': result,
    },
    RcErrorResponse(:final id, :final error) => {
      'id': _checkId(id),
      'error': {
        'code': _checkName('error.code', error.code),
        'message': error.message,
        if (error.data != null) 'data': error.data,
      },
    },
    RcEvent(:final event, :final data) => {
      'event': _checkName('event', event),
      'data': data,
    },
  };
  try {
    return jsonEncode(json);
  } on JsonUnsupportedObjectError catch (e) {
    throw RcProtocolException(
      'JSON\'a çevrilemeyen değer: ${e.unsupportedObject.runtimeType}',
    );
  }
}

int _checkId(int id) {
  if (id < 0 || id > _maxId) throw RcProtocolException('Geçersiz id: $id');
  return id;
}

String _checkName(String key, String value) {
  if (value.isEmpty) throw RcProtocolException('$key boş olamaz');
  return value;
}

int _id(Map<String, Object?> root) {
  final id = root['id'];
  if (id is! int || id < 0 || id > _maxId) {
    throw RcProtocolException('Geçersiz id: $id');
  }
  return id;
}

String _name(Map<String, Object?> root, String key) {
  final value = root[key];
  if (value is! String || value.isEmpty) {
    throw RcProtocolException('$key boş olmayan string olmalı');
  }
  return value;
}

Map<String, Object?> _object(Map<String, Object?> root, String key) {
  if (!root.containsKey(key)) {
    return Map.unmodifiable(const <String, Object?>{});
  }
  final value = root[key];
  if (value is! Map<String, Object?>) {
    throw RcProtocolException('$key JSON nesnesi olmalı');
  }
  return Map.unmodifiable(value);
}

RcError _error(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const RcProtocolException('error JSON nesnesi olmalı');
  }
  final code = value['code'];
  final message = value['message'];
  if (code is! String || message is! String) {
    throw const RcProtocolException(
      'error.code ve error.message string olmalı',
    );
  }
  return RcError(code, message, value['data']);
}
