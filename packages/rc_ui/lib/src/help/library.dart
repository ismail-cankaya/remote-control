import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import 'topic.dart';
import 'topics/apps.dart';
import 'topics/balance.dart';
import 'topics/chat.dart';
import 'topics/devices.dart';
import 'topics/files.dart';
import 'topics/guard.dart';
import 'topics/input.dart';
import 'topics/phone.dart';
import 'topics/screen.dart';
import 'topics/security.dart';
import 'topics/setup.dart';
import 'topics/sound.dart';
import 'topics/trouble.dart';

/// Yardımın bütün konuları, seçili dilde. İnternet gerektirmez.
class HelpLibrary {
  HelpLibrary(RcLocalizations l) : this._(HelpText(l));
  HelpLibrary._(HelpText t)
    : topics = {
        HelpCategory.setup: setupTopics(t),
        HelpCategory.devices: devicesTopics(t),
        HelpCategory.screen: screenTopics(t),
        HelpCategory.input: inputTopics(t),
        HelpCategory.files: filesTopics(t),
        HelpCategory.apps: appsTopics(t),
        HelpCategory.sound: soundTopics(t),
        HelpCategory.phone: phoneTopics(t),
        HelpCategory.chat: chatTopics(t),
        HelpCategory.balance: balanceTopics(t),
        HelpCategory.guard: guardTopics(t),
        HelpCategory.security: securityTopics(t),
        HelpCategory.trouble: troubleTopics(t),
      };

  final Map<HelpCategory, List<HelpTopic>> topics;

  Iterable<HelpTopic> get all => topics.values.expand((x) => x);

  HelpTopic? byId(String id) => all.where((t) => t.id == id).firstOrNull;

  /// Bütün sözcükleri içeren konular: önce başlığında geçenler. Büyük harf ve Türkçe harf fark etmez.
  List<HelpTopic> search(RcLocalizations l, String query) {
    final words = foldHelp(query)
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return const [];
    final found = <(int, HelpTopic)>[];
    for (final MapEntry(key: category, value: list) in topics.entries) {
      for (final t in list) {
        final title = foldHelp(t.title);
        final near = '$title ${foldHelp('${t.words} ${t.intro}')}';
        final full =
            '$near ${foldHelp([helpCategoryLabel(l, category), for (final s in t.steps) s.text, t.note ?? ''].join(' '))}';
        final rank = words.every(title.contains)
            ? 0
            : words.every(near.contains)
            ? 1
            : words.every(full.contains)
            ? 2
            : null;
        if (rank != null) found.add((rank, t));
      }
    }
    return [
      for (var r = 0; r < 3; r++)
        for (final (rank, t) in found)
          if (rank == r) t,
    ];
  }
}

/// Arama için sadeleştirir: küçük harf, Türkçe harfler ve kesme işareti farkı yok.
String foldHelp(String s) {
  const from = 'İIıŞşĞğÜüÖöÇçÂâÎî';
  const to = 'iiissgguuooccaaii';
  final out = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    if (i >= 0) {
      out.write(to[i]);
    } else if (!'’\'"“”*{}'.contains(ch)) {
      out.write(ch.toLowerCase());
    }
  }
  return out.toString();
}

String helpCategoryLabel(RcLocalizations l, HelpCategory c) => switch (c) {
  HelpCategory.setup => l.helpCatSetup,
  HelpCategory.devices => l.helpCatDevices,
  HelpCategory.screen => l.panelScreenTab,
  HelpCategory.input => l.helpCatInput,
  HelpCategory.files => l.panelFilesTab,
  HelpCategory.apps => l.helpCatApps,
  HelpCategory.sound => l.guideFxPower,
  HelpCategory.phone => l.helpCatPhone,
  HelpCategory.chat => l.helpCatChat,
  HelpCategory.balance => l.sectionBalance,
  HelpCategory.guard => l.sectionNetworkGuard,
  HelpCategory.security => l.helpCatSecurity,
  HelpCategory.trouble => l.helpCatTrouble,
};

IconData helpCategoryIcon(HelpCategory c) => switch (c) {
  HelpCategory.setup => Icons.download_outlined,
  HelpCategory.devices => Icons.devices,
  HelpCategory.screen => Icons.desktop_windows_outlined,
  HelpCategory.input => Icons.mouse_outlined,
  HelpCategory.files => Icons.folder_outlined,
  HelpCategory.apps => Icons.apps,
  HelpCategory.sound => Icons.volume_up_outlined,
  HelpCategory.phone => Icons.smartphone,
  HelpCategory.chat => Icons.chat_outlined,
  HelpCategory.balance => Icons.hourglass_bottom_outlined,
  HelpCategory.guard => Icons.shield_outlined,
  HelpCategory.security => Icons.key_outlined,
  HelpCategory.trouble => Icons.build_outlined,
};
