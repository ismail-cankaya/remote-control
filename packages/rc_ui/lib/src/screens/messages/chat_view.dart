import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/app_prefs.dart';
import '../../state/chat.dart';
import '../../state/pc_alerts.dart';
import '../../state/providers.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import '../settings/pc_alert_settings.dart';

/// Bir konuşma: mesajlar, bekleyenler ve yazma alanı. Ekranda göründükçe gelenler okundu sayılır.
class ChatView extends ConsumerStatefulWidget {
  const ChatView({super.key, required this.chat});
  final ChatId chat;

  @override
  ConsumerState<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<ChatView> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;
  bool _loadingOlder = false;

  ChatNotifier get _n => ref.read(chatProvider(widget.chat).notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _markSeen);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Yalnız gerçekten görünen sayfa okundu sayılır: uygulama önde ve sayfa üstte.
  void _markSeen() {
    if (!mounted) return;
    final life = WidgetsBinding.instance.lifecycleState;
    if (life != null && life != AppLifecycleState.resumed) return;
    if (!TickerMode.valuesOf(context).enabled) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    unawaited(_n.seen());
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || text.runes.length > kMaxMessageLength) return;
    // Yazılamazsa metin yerinde kalır.
    final ok = await saveSetting(context, () => _n.send(text));
    if (ok && mounted && _text.text.trim() == text) _text.clear();
    if (mounted) _focus.requestFocus();
  }

  Future<void> _older() async {
    setState(() => _loadingOlder = true);
    try {
      await _n.older();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(describeActionError(RcLocalizations.of(context), e)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    // Bilgisayarda Enter gönderir, Shift+Enter satır açar. Telefon klavyesi buraya düşmez.
    if (e is! KeyDownEvent ||
        (e.logicalKey != LogicalKeyboardKey.enter &&
            e.logicalKey != LogicalKeyboardKey.numpadEnter) ||
        HardwareKeyboard.instance.isShiftPressed ||
        _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    unawaited(_send());
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final st = ref.watch(chatProvider(widget.chat));
    final p = pagePadding(context);
    if (st.unread > 0 || st.messages.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
    }
    // Sondan başa: en yenisi altta ve yeni mesajda liste kaymaz.
    final rows = <Widget>[
      for (final m in st.outbox.reversed)
        _Bubble.waiting(
          m,
          key: ValueKey(m.key),
          failed: st.sendError != null && m == st.outbox.first,
        ),
      for (final (i, m) in st.messages.indexed.toList().reversed) ...[
        _Bubble(m, mine: m.fromPc == st.isPc, key: ValueKey(m.key)),
        if (i == 0 || !_sameDay(st.messages[i - 1].at, m.at)) _Day(m.at),
      ],
      if (st.more)
        Center(
          child: TextButton(
            onPressed: _loadingOlder ? null : _older,
            child: Text(l10n.messagesOlder),
          ),
        ),
    ];
    return Column(
      children: [
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: st.loading
                      ? const CircularProgressIndicator()
                      : Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            st.error == null
                                ? l10n.messagesEmpty
                                : describeActionError(l10n, st.error!),
                            textAlign: TextAlign.center,
                          ),
                        ),
                )
              : ListView.builder(
                  reverse: true,
                  padding: EdgeInsets.fromLTRB(p, 8, p, 8),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => rows[i],
                ),
        ),
        if (widget.chat.device case final id?) _NotifyOffer(id),
        if (st.sendError case final e?)
          _SendProblem(
            text: describeActionError(l10n, e),
            onRetry: _n.retry,
            onDiscard: st.outbox.isEmpty
                ? null
                : () => saveSetting(
                    context,
                    () => _n.discard(st.outbox.first.key),
                  ),
          )
        else if (st.error != null && rows.isNotEmpty)
          _SendProblem(
            text: describeActionError(l10n, st.error!),
            onRetry: _n.retry,
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(p, 4, p, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Focus(
                  onKeyEvent: _onKey,
                  canRequestFocus: false,
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: kMaxMessageLength,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: l10n.messagesHint,
                      constraints: const BoxConstraints(
                        minHeight: kTouchTarget,
                      ),
                    ),
                    // Sayaç yalnız sınıra yaklaşınca görünür.
                    buildCounter:
                        (
                          _, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => currentLength > kMaxMessageLength - 200
                        ? Text('$currentLength/$maxLength')
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: l10n.messagesSend,
                onPressed: _send,
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    DateUtils.isSameDay(a.toLocal(), b.toLocal());

class _Day extends StatelessWidget {
  const _Day(this.at);
  final DateTime at;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Center(
      child: Text(
        DateFormat('dd.MM.yyyy').format(at.toLocal()),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: RcColors.of(context).muted),
      ),
    ),
  );
}

class _Bubble extends StatelessWidget {
  _Bubble(ChatMessage m, {super.key, required this.mine})
    : text = m.text,
      at = m.at,
      read = m.read,
      waiting = false,
      failed = false;
  _Bubble.waiting(OutgoingMessage m, {super.key, required this.failed})
    : text = m.text,
      at = null,
      read = false,
      mine = true,
      waiting = true;
  final String text;
  final DateTime? at;
  final bool mine;
  final bool read;
  final bool waiting;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final ink = mine ? c.onSelected : c.ink;
    final small = Theme.of(context).textTheme.bodySmall?.copyWith(color: ink);
    final status = !mine
        ? null
        : failed
        ? l10n.messagesFailed
        : waiting
        ? l10n.messagesWaiting
        : read
        ? l10n.messagesRead
        : l10n.messagesSent;
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: LayoutBuilder(
        builder: (context, box) => Container(
          constraints: BoxConstraints(
            maxWidth: (box.maxWidth * .8).clamp(0, 560),
          ),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: mine ? c.selected : c.raised,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(text, style: TextStyle(color: ink)),
              const SizedBox(height: 2),
              Text(
                [
                  if (at case final t?) DateFormat('HH:mm').format(t.toLocal()),
                  ?status,
                ].join(' · '),
                style: small,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Telefonda bilgisayarın mesaj bildirimi kapalıysa açmayı önerir.
class _NotifyOffer extends ConsumerWidget {
  const _NotifyOffer(this.deviceId);
  final String deviceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pcAlertStateProvider(deviceId)).value;
    final agent = ref.watch(pairedAgentProvider(deviceId));
    if (state == null ||
        agent == null ||
        state.kinds.contains(PcAlertKind.message)) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: p),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.messagesNotifyOffer,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: RcColors.of(context).muted),
            ),
          ),
          TextButton(
            onPressed: () =>
                setPcAlert(context, ref, agent, PcAlertKind.message, true),
            child: Text(l10n.messagesNotifyOn),
          ),
        ],
      ),
    );
  }
}

class _SendProblem extends StatelessWidget {
  const _SendProblem({
    required this.text,
    required this.onRetry,
    this.onDiscard,
  });
  final String text;
  final VoidCallback onRetry;
  final VoidCallback? onDiscard;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: p),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: RcColors.of(context).danger),
            ),
          ),
          if (onDiscard != null)
            TextButton(onPressed: onDiscard, child: Text(l10n.messagesDiscard)),
          TextButton(onPressed: onRetry, child: Text(l10n.retry)),
        ],
      ),
    );
  }
}
