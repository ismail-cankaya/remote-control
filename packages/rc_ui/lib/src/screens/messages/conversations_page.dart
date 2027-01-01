import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../help/help_here.dart';
import '../../state/chat.dart';
import '../../state/desktop_tray.dart';
import '../../widgets/function_gate.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/settings_group.dart';
import '../error_text.dart';
import 'chat_view.dart';

/// Bu bilgisayardan bir kumandayla konuşma.
Future<void> openLocalChat(
  BuildContext context,
  String clientId,
  String name,
) => _push(Navigator.of(context), clientId, name);

String _routeName(String clientId) => 'chat:$clientId';

Future<void> _push(NavigatorState nav, String clientId, String name) =>
    nav.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: _routeName(clientId)),
        builder: (_) => FunctionGate(
          LockFunction.messages,
          title: name,
          child: Scaffold(
            appBar: AppBar(title: HelpTitle(name, topic: 'chat')),
            body: SafeArea(
              child: ChatView(chat: (device: null, client: clientId)),
            ),
          ),
        ),
      ),
    );

/// Mesaj bildirimine tıklanınca konuşmayı açar. Süren yayın kapanmaz: konuşma üstüne gelir.
Future<void> openRequestedChat(
  ProviderContainer container,
  NavigatorState nav,
  DesktopTray tray,
) async {
  final id = await tray.takeChat();
  if (id == null) return;
  final sub = container.listen(conversationsProvider, (_, _) {});
  try {
    final list = await container.read(conversationsProvider.future);
    final c = list?.where((c) => c.clientId == id).firstOrNull;
    if (c == null || !nav.mounted) return;
    var top = '';
    nav.popUntil((r) {
      top = r.settings.name ?? '';
      return true;
    });
    if (top != _routeName(id)) unawaited(_push(nav, id, c.name));
  } catch (_) {
    // Hizmete ulaşılamıyor: pencere yine açıldı, "Bu cihaz" nedenini gösterir.
  } finally {
    sub.close();
  }
}

/// "Bu cihaz" sayfasındaki satır; servis mesajlaşmayı desteklemiyorsa görünmez.
class ConversationsRow extends ConsumerWidget {
  const ConversationsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final list = ref.watch(conversationsProvider).value;
    if (list == null || list.isEmpty) return const SizedBox.shrink();
    final unread = list.fold(0, (n, c) => n + c.unread);
    return SettingsGroup(
      children: [
        NavRow(
          icon: Icons.chat_outlined,
          title: l10n.sectionMessages,
          value: unread == 0 ? null : l10n.messagesUnread(unread),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ConversationsPage()),
          ),
        ),
      ],
    );
  }
}

/// Bilgisayara eşleşmiş kumandalar ve son mesajları.
class ConversationsPage extends ConsumerWidget {
  const ConversationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final list = ref.watch(conversationsProvider);
    // Son konuşulan üstte, hiç konuşulmayan altta.
    final rows = [...?list.value]
      ..sort((a, b) => (b.last?.id ?? 0).compareTo(a.last?.id ?? 0));
    return Scaffold(
      appBar: AppBar(title: HelpTitle(l10n.sectionMessages, topic: 'chat')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(p, 8, p, 24),
          children: [
            if (list.hasError && !list.hasValue)
              Text(describeError(l10n, list.error!))
            else if (list.hasValue && rows.isEmpty)
              Text(l10n.messagesNoDevice)
            else if (rows.isNotEmpty)
              SettingsGroup(
                children: [
                  for (final c in rows)
                    NavRow(
                      icon: c.platform == 'android'
                          ? Icons.smartphone
                          : Icons.computer,
                      title: c.name,
                      subtitle: _preview(l10n, c.last),
                      value: c.unread == 0
                          ? null
                          : l10n.messagesUnread(c.unread),
                      onTap: () => openLocalChat(context, c.clientId, c.name),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

String _preview(RcLocalizations l10n, ChatMessage? m) {
  if (m == null) return l10n.messagesEmpty;
  final line = m.text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final short = line.runes.length > 80
      ? '${String.fromCharCodes(line.runes.take(80))}…'
      : line;
  return '${DateFormat('dd.MM HH:mm').format(m.at.toLocal())} · $short';
}
