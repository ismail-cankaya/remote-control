import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show immutable;
import 'package:rc_core/rc_core.dart';

import '../screens/this_device/admin_gateway.dart';
import 'app_prefs.dart';
import 'elevation.dart';
import 'panel_providers.dart';
import 'pc_alerts.dart';
import 'reconnect.dart';

/// Bir konuşma: ya eşleşmiş bilgisayarla ([device]) ya da bu bilgisayardan bir kumandayla
/// ([client]).
typedef ChatId = ({String? device, String? client});

extension ChatIdKey on ChatId {
  /// Bekleyen mesajların saklandığı anahtar.
  String get outboxKey => device == null ? 'client:$client' : 'device:$device';
}

@immutable
class ChatState {
  const ChatState({
    this.isPc = false,
    this.messages = const [],
    this.outbox = const [],
    this.more = false,
    this.unread = 0,
    this.loading = true,
    this.error,
    this.sendError,
  });

  /// Bu taraf bilgisayar.
  final bool isPc;

  /// Eskiden yeniye.
  final List<ChatMessage> messages;

  /// Karşıya henüz ulaşmamış mesajlar, yazılış sırasıyla.
  final List<OutgoingMessage> outbox;
  final bool more;
  final int unread;
  final bool loading;

  /// Liste okunamadı.
  final Object? error;

  /// İlk bekleyen mesajı karşı taraf reddetti; kendiliğinden yinelenmez.
  final Object? sendError;
}

/// Bir konuşmanın durumu. Mesajlar numarasına göre sıralanır; bağlantı yenilenince son sayfa
/// yeniden okunur ve bekleyenler aynı anahtarla yeniden gönderilir.
class ChatNotifier extends Notifier<ChatState> {
  ChatNotifier(this.id);
  final ChatId id;

  static const retryAfter = Duration(seconds: 5);

  final _known = <int, ChatMessage>{};
  MessageApi? _api;
  late AppPrefsNotifier _prefs;
  Timer? _retry;
  var _run = 0;
  var _sending = false;
  var _more = false;
  var _unread = 0;
  var _loading = true;
  Object? _error;
  Object? _sendError;
  int _readUpTo = 0;

  MessageApi? _find() {
    if (id.device case final d?) {
      // Yetki açılınca (sıkı mod) konuşma yeniden okunur.
      ref.watch(elevationProvider(d).select((s) => s?.active));
      return ref.watch(
        agentSessionProvider(d).select((s) => s.value?.messages),
      );
    }
    final gw = ref.watch(adminGatewayProvider).value;
    return gw is MessageGateway
        ? (gw as MessageGateway).chat(id.client!)
        : null;
  }

  List<OutgoingMessage> get _outbox => [
    for (final m
        in ref.read(appPrefsProvider).outbox[id.outboxKey] ??
            const <OutgoingMessage>[])
      // Yanıtı gelmeden olayı gelen mesaj iki kez görünmesin.
      if (!_known.values.any((k) => k.key == m.key && _mine(k))) m,
  ];

  bool _mine(ChatMessage m) => m.fromPc == (id.device == null);

  ChatState _snapshot() => ChatState(
    isPc: id.device == null,
    messages: [for (final k in _known.keys.toList()..sort()) _known[k]!],
    outbox: _outbox,
    more: _more,
    unread: _unread,
    loading: _loading,
    error: _error,
    sendError: _sendError,
  );

  void _emit() {
    if (ref.mounted) state = _snapshot();
  }

  @override
  ChatState build() {
    final run = ++_run;
    _prefs = ref.read(appPrefsProvider.notifier);
    ref.listen(
      appPrefsProvider.select((p) => p.outbox[id.outboxKey]),
      (_, _) => _emit(),
    );
    ref.onDispose(() => _retry?.cancel());
    final api = _api = _find();
    _readUpTo = 0;
    _sending = false;
    if (api == null) return _snapshot();
    _loading = true;
    final live = <int>{}; // liste okunurken gelenler
    final sub = api.events.listen(
      (e) => _onEvent(e, live),
      onError: (Object _) {},
    );
    ref.onDispose(sub.cancel);
    unawaited(_load(api, run, live));
    return _snapshot();
  }

  void _onEvent(ChatEvent e, Set<int> live) {
    switch (e) {
      case ChatReceived(:final message):
        live.add(message.id);
        _add(message);
      case ChatRead(:final byPc, :final upTo):
        for (final m in _known.values.toList()) {
          if (m.id <= upTo && m.fromPc != byPc) _known[m.id] = m.asRead();
        }
        if (byPc == (id.device == null)) {
          // Bu taraf başka bir pencerede okudu.
          _unread = _known.values.where((m) => !_mine(m) && !m.read).length;
        }
    }
    _emit();
  }

  /// Yeni mesajsa sayıma katar.
  void _add(ChatMessage m) {
    if (_known.containsKey(m.id)) return;
    _known[m.id] = m;
    if (!_mine(m) && !m.read) _unread++;
  }

  Future<void> _load(MessageApi api, int run, Set<int> live) async {
    try {
      final page = await api.list();
      if (run != _run || !ref.mounted) return;
      final last = page.messages.lastOrNull?.id ?? 0;
      final first = page.messages.firstOrNull?.id ?? 0;
      // Eldekiler sayfaya bitişikse eskiler kalır; kopukken sayfadan çok mesaj geldiyse arada
      // boşluk kalmasın diye atılır ("Daha eski mesajlar" yeniden getirir).
      final older =
          page.more &&
          _known.keys.any((k) => k >= first && !live.contains(k)) &&
          _known.keys.any((k) => k < first);
      _known.removeWhere(
        (k, _) => k > last ? !live.contains(k) : !(older && k < first),
      );
      if (!older) _more = page.more;
      for (final m in page.messages) {
        _known[m.id] = m;
      }
      _unread =
          page.unread +
          _known.values
              .where((m) => m.id > last && !_mine(m) && !m.read)
              .length;
      _loading = false;
      _error = null;
      _sendError = null;
      _emit();
      unawaited(_flush());
    } catch (e) {
      if (run != _run || !ref.mounted) return;
      _loading = false;
      _error = e;
      _emit();
      if (isTransient(e)) _later(ref.invalidateSelf);
    }
  }

  void _later(void Function() f) {
    _retry?.cancel();
    _retry = Timer(retryAfter, f);
  }

  /// Yeniden dene: liste okunamadıysa listeyi, yoksa bekleyenleri.
  void retry() {
    _sendError = null;
    if (_error != null || _api == null) return ref.invalidateSelf();
    _emit();
    unawaited(_flush());
  }

  Future<void> older() async {
    final api = _api;
    final run = _run;
    if (api == null || !_more || _known.isEmpty) return;
    final page = await api.list(
      before: _known.keys.reduce((a, b) => a < b ? a : b),
    );
    if (run != _run || !ref.mounted) return;
    for (final m in page.messages) {
      _known[m.id] = m;
    }
    _more = page.more;
    _emit();
  }

  /// Mesajı bekleyenlere yazar, sonra gönderir. Yazılamazsa hata verir ve mesaj eklenmez.
  Future<void> send(String text) async {
    final m = OutgoingMessage(newMessageKey(), text);
    await _changeOutbox((l) => [...l, m]);
    if (ref.mounted) unawaited(_flush());
  }

  /// Reddedilen mesajı bekleyenlerden siler.
  Future<void> discard(String key) async {
    await _changeOutbox(
      (l) => [
        for (final m in l)
          if (m.key != key) m,
      ],
    );
    if (ref.mounted) retry();
  }

  Future<void> _changeOutbox(
    List<OutgoingMessage> Function(List<OutgoingMessage>) f,
  ) {
    final key = id.outboxKey;
    return _prefs.change((p) {
      final next = f(p.outbox[key] ?? const []);
      final all = {...p.outbox}..remove(key);
      return p.copyWith(outbox: {...all, if (next.isNotEmpty) key: next});
    });
  }

  /// Bekleyenleri sırayla yollar; geçici hatada durur ve sonra aynı anahtarla yineler.
  Future<void> _flush() async {
    final api = _api;
    final run = _run;
    if (api == null || _loading || _error != null || _sending) return;
    _sending = true;
    try {
      while (run == _run && ref.mounted && _sendError == null) {
        final next = _outbox.firstOrNull;
        if (next == null) break;
        final sent = await api.send(next.key, next.text);
        // Sayfa kapanmış olsa da bekleyenlerden çıkar; silinemezse yineleme zararsızdır.
        unawaited(
          _changeOutbox(
            (l) => [
              for (final m in l)
                if (m.key != next.key) m,
            ],
          ).catchError((Object _) {}),
        );
        if (run != _run || !ref.mounted) return;
        _add(sent);
        _emit();
      }
    } catch (e) {
      if (run != _run || !ref.mounted) return;
      if (isTransient(e)) {
        _later(() => unawaited(_flush()));
      } else {
        _sendError = e;
        _emit();
      }
    } finally {
      if (run == _run) _sending = false;
    }
  }

  /// Konuşma ekranda görünüyor: gelenler okundu sayılır.
  Future<void> seen() async {
    final api = _api;
    final last = _known.values
        .where((m) => !_mine(m) && !m.read)
        .fold(0, (a, m) => m.id > a ? m.id : a);
    if (api == null || last <= _readUpTo) return;
    final before = _readUpTo;
    final run = _run;
    _readUpTo = last;
    try {
      final left = await api.read(last);
      if (run != _run || !ref.mounted) return;
      for (final m in _known.values.toList()) {
        if (m.id <= last && !_mine(m)) _known[m.id] = m.asRead();
      }
      _unread = left;
      _emit();
      if (id.device case final d?) {
        unawaited(
          ref
              .read(pcAlertsProvider)
              ?.messagesRead(d, last)
              .catchError((Object _) {}),
        );
      }
    } catch (_) {
      if (run == _run) _readUpTo = before; // sonraki mesajda yeniden denenir
    }
  }
}

final chatProvider = NotifierProvider.autoDispose
    .family<ChatNotifier, ChatState, ChatId>(ChatNotifier.new);

/// Bilgisayardan gelen okunmamış mesaj sayısı; mesajlaşma yoksa ya da sıkı modda yetki
/// kapalıysa 0. İzlendiği sürece konuşma canlıdır.
final unreadProvider = Provider.autoDispose.family<int, String>((ref, id) {
  final on = ref.watch(
    capabilitiesProvider(
      id,
    ).select((c) => c.value?.of(Cap.messageChat) == CapabilityState.available),
  );
  if (!on) return 0;
  final closed = ref.watch(
    elevationProvider(id).select((s) => s != null && s.strict && !s.active),
  );
  if (closed) return 0;
  return ref.watch(
    chatProvider((device: id, client: null)).select((s) => s.unread),
  );
});

/// Bu bilgisayara gelen okunmamış mesajlar (Ayarlar → Bu cihaz rozeti).
final unreadChatsProvider = Provider.autoDispose<int>(
  (ref) => (ref.watch(conversationsProvider).value ?? const []).fold(
    0,
    (n, c) => n + c.unread,
  ),
);

/// Bu bilgisayara eşleşmiş kumandalarla konuşmalar; null: servis desteklemiyor.
final conversationsProvider =
    FutureProvider.autoDispose<List<ChatConversation>?>((ref) async {
      final gw = await ref.watch(adminGatewayProvider.future);
      if (gw is! MessageGateway) return null;
      final sub = gw.events.listen((e) {
        if (e.event.startsWith('message.') ||
            e.event == AdminChange.devices.event) {
          ref.invalidateSelf();
        }
      }, onError: (Object _) {});
      ref.onDispose(sub.cancel);
      final list = await (gw as MessageGateway).conversations();
      if (list != null && ref.mounted) {
        // Eşleşmesi kaldırılan cihazın bekleyen mesajı yeniden eşleşince gitmesin.
        final keep = {for (final c in list) 'client:${c.clientId}'};
        bool gone(String k) => k.startsWith('client:') && !keep.contains(k);
        if (ref.read(appPrefsProvider).outbox.keys.any(gone)) {
          ref
              .read(appPrefsProvider.notifier)
              .changeQuietly(
                (p) => p.copyWith(
                  outbox: {...p.outbox}..removeWhere((k, _) => gone(k)),
                ),
              );
        }
      }
      return list;
    }, retry: (_, _) => null);
