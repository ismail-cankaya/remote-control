import 'errors.dart';
import 'pc_models.dart' show asObject;

/// Telefonda o an çalan arama (protocol/README.md §5.17). `toString` arayanı yazmaz.
class PhoneCall {
  const PhoneCall({
    required this.id,
    required this.app,
    required this.caller,
    this.silenced = false,
    this.canAnswer = false,
    this.canDecline = false,
  });

  factory PhoneCall.fromJson(Object? json) => switch (asObject(json, 'arama')) {
    {
      'id': final String id,
      'app': final String app,
      'caller': final String caller,
      'silenced': final bool silenced,
    }
        when id.isNotEmpty =>
      PhoneCall(
        id: id,
        app: app,
        caller: caller,
        silenced: silenced,
        canAnswer: _has(json, 'answer'),
        canDecline: _has(json, 'decline'),
      ),
    _ => throw const RcProtocolMismatchException('arama: eksik alan'),
  };

  static bool _has(Object? json, String action) =>
      switch (asObject(json, 'arama')['actions']) {
        final List<Object?> l => l.contains(action),
        _ => false,
      };

  static PhoneCall? tryFromJson(Object? json) {
    try {
      return PhoneCall.fromJson(json);
    } on RcProtocolMismatchException {
      return null;
    }
  }

  /// `call.subscribe` sonucu: o an çalanlar; bozuk kayıt atlanır.
  static List<PhoneCall> listFromJson(Object? json) {
    final list = asObject(json, 'call.subscribe')['calls'];
    if (list is! List) {
      throw const RcProtocolMismatchException('calls liste değil');
    }
    return [for (final e in list.take(maxCalls)) ?tryFromJson(e)];
  }

  static const maxCalls = 10;

  /// Telefonun verdiği opak kimlik; aynı kimlikle gelen yenisi günceller.
  final String id;

  /// Aramayı gösteren uygulama (Telefon, WhatsApp…).
  final String app;

  /// Telefonun gösterdiği ad ya da numara; boş olabilir.
  final String caller;

  /// Zili susturulmuş.
  final bool silenced;

  /// Telefon izin verdi ve bu aramayı uzaktan yanıtlayabiliyor (ADR-0091).
  final bool canAnswer;
  final bool canDecline;

  @override
  String toString() => 'PhoneCall($id)';
}

/// `call.incoming` ve `call.ended` olayları.
sealed class CallEvent {
  const CallEvent();
}

/// Yeni ya da güncellenen arama.
class CallIncoming extends CallEvent {
  const CallIncoming(this.call);
  final PhoneCall call;
}

/// Yanıtlandı, reddedildi ya da kapandı.
class CallEnded extends CallEvent {
  const CallEnded(this.id);
  final String id;
}

/// Arama olayı değilse ya da veri bozuksa null.
CallEvent? parseCallEvent(String event, Map<String, Object?>? data) {
  switch (event) {
    case 'call.incoming':
      final c = PhoneCall.tryFromJson(data);
      return c == null ? null : CallIncoming(c);
    case 'call.ended':
      final id = data?['id'];
      return id is String ? CallEnded(id) : null;
  }
  return null;
}
