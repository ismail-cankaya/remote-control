import 'dart:math';

import '../protocol/message.dart';
import 'elevation.dart';
import 'errors.dart';
import 'pc_models.dart';

/// Bir mesajın en çok karakter sayısı (§5.21).
const kMaxMessageLength = 4000;

/// Gönderenin seçtiği tekrar anahtarı: aynı anahtarla yinelenen gönderim ikinci mesaj olmaz.
String newMessageKey() {
  final r = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Bilgisayar ile kumanda arasındaki düz metin mesaj (ADR-0066).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.key,
    required this.fromPc,
    required this.text,
    required this.at,
    this.read = false,
  });

  /// Bilgisayarın verdiği numara; konuşmanın sırası budur.
  final int id;
  final String key;
  final bool fromPc;
  final String text;
  final DateTime at;

  /// Karşı taraf okudu.
  final bool read;

  ChatMessage asRead() => ChatMessage(
    id: id,
    key: key,
    fromPc: fromPc,
    text: text,
    at: at,
    read: true,
  );

  static ChatMessage? tryParse(Object? json) => switch (json) {
    {
      'id': final int id,
      'key': final String key,
      'from': final String from,
      'text': final String text,
      'at': final String at,
    }
        when from == 'pc' || from == 'client' =>
      ChatMessage(
        id: id,
        key: key,
        fromPc: from == 'pc',
        text: text,
        at: parseTime(at, 'message.at'),
        read: json['read'] == true,
      ),
    _ => null,
  };
}

class ChatPage {
  const ChatPage(this.messages, {this.more = false, this.unread = 0});

  /// Eskiden yeniye.
  final List<ChatMessage> messages;

  /// Daha eskisi var.
  final bool more;
  final int unread;
}

/// Bir kumandayla konuşmanın özeti (yalnız bilgisayardaki uygulama görür).
class ChatConversation {
  const ChatConversation({
    required this.clientId,
    required this.name,
    this.platform,
    this.last,
    this.unread = 0,
  });
  final String clientId;
  final String name;
  final String? platform;
  final ChatMessage? last;
  final int unread;
}

sealed class ChatEvent {
  const ChatEvent();
}

final class ChatReceived extends ChatEvent {
  const ChatReceived(this.message);
  final ChatMessage message;
}

/// [byPc] taraf [upTo] numarasına kadar okudu.
final class ChatRead extends ChatEvent {
  const ChatRead({required this.byPc, required this.upTo});
  final bool byPc;
  final int upTo;
}

/// Bir konuşmanın işlemleri; kumandada ve bilgisayardaki uygulamada aynıdır.
abstract interface class MessageApi {
  /// Bu taraf bilgisayar mı.
  bool get isPc;
  Stream<ChatEvent> get events;
  Future<ChatMessage> send(String key, String text);

  /// En yeni sayfa ya da [before] numarasından eskiler.
  Future<ChatPage> list({int? before});

  /// Kalan okunmamış sayısını döner.
  Future<int> read(int upTo);
}

/// [MessageApi]'nin kanal üzerindeki uygulaması. [clientId] yalnız yerel kanalda verilir.
class MessageClient implements MessageApi {
  MessageClient(this._request, this._events, {this.clientId});
  final RcRequestFn _request;
  final Stream<RcEvent> _events;
  final String? clientId;

  static const _timeout = Duration(seconds: 10);

  @override
  bool get isPc => clientId != null;

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> params,
  ) async => asObject(
    await _request(method, {'clientId': ?clientId, ...params}, _timeout),
    method,
  );

  @override
  Stream<ChatEvent> get events => _events.expand((e) {
    final d = e.data;
    if (clientId != null && d['clientId'] != clientId) return const [];
    return [
      ?switch (e.event) {
        'message.received' => switch (ChatMessage.tryParse(d['message'])) {
          final m? => ChatReceived(m),
          null => null, // sıkı mod: içerik gelmez
        },
        'message.read' => switch (d) {
          {'by': final String by, 'upTo': final int upTo} => ChatRead(
            byPc: by == 'pc',
            upTo: upTo,
          ),
          _ => null,
        },
        _ => null,
      },
    ];
  });

  @override
  Future<ChatMessage> send(String key, String text) async {
    final r = await _call('message.send', {'key': key, 'text': text});
    return ChatMessage.tryParse(r['message']) ??
        (throw const RcProtocolMismatchException('message.send'));
  }

  @override
  Future<ChatPage> list({int? before}) async {
    final r = await _call('message.list', {'before': ?before});
    if (r['messages'] case final List<Object?> list) {
      return ChatPage(
        [for (final m in list) ?ChatMessage.tryParse(m)],
        more: r['more'] == true,
        unread: _count(r['unread']),
      );
    }
    throw const RcProtocolMismatchException('message.list');
  }

  @override
  Future<int> read(int upTo) async =>
      _count((await _call('message.read', {'upTo': upTo}))['unread']);

  /// Bütün konuşmalar; yalnız yerel kanalda.
  static Future<List<ChatConversation>> conversations(
    RcRequestFn request,
  ) async {
    final r = asObject(
      await request('message.conversations', const {}, _timeout),
      'message.conversations',
    );
    return [
      if (r['conversations'] case final List<Object?> list)
        for (final c in list)
          if (c case {'clientId': final String id, 'name': final String name})
            ChatConversation(
              clientId: id,
              name: name,
              platform: switch (c['platform']) {
                final String p => p,
                _ => null,
              },
              last: ChatMessage.tryParse(c['last']),
              unread: _count(c['unread']),
            ),
    ];
  }
}

int _count(Object? v) => v is int && v > 0 ? v : 0;
