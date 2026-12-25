import 'package:rc_core/rc_core.dart';

/// Söylenebilen eylemler (ADR-0098).
enum VoiceAction {
  lock,
  sleep,
  hibernate,
  shutdown,
  restart,
  logoff,
  cancelPower,
  volumeUp,
  volumeDown,
  volumeSet,
  mute,
  unmute,
  play,
  pause,
  next,
  previous,
  ring,
  screen,
  openApp;

  /// Kaydedilmemiş işi kaybettirebilir ya da cihaza erişimi keser: önce sorulur.
  bool get asks => switch (this) {
    sleep || hibernate || shutdown || restart || logoff => true,
    _ => false,
  };
}

/// Cümlenin geçtiği cihaz türü: "bilgisayarı kilitle", "telefonu sustur".
enum VoiceKind { computer, phone }

class VoiceCommand {
  const VoiceCommand(this.action, {this.amount, this.app, this.kind});
  final VoiceAction action;

  /// [VoiceAction.volumeSet]: 0–100; açma ve kısmada kaç birim (null: olağan adım).
  final int? amount;

  /// [VoiceAction.openApp]: söylenen uygulama adı ([foldSpeech] biçiminde).
  final String? app;
  final VoiceKind? kind;

  @override
  String toString() => [action.name, ?amount, ?app, ?kind?.name].join(':');
}

const _folds = {
  'ı': 'i', 'ş': 's', 'ğ': 'g', 'ü': 'u', 'ö': 'o', 'ç': 'c', //
  'â': 'a', 'î': 'i', 'û': 'u',
};

/// Karşılaştırma biçimi: küçük harf, Türkçe harfler sadeleşmiş, noktalama boşluk. Kesme işareti
/// ekleri ayırır: "PC'yi" → "pc yi".
String foldSpeech(String s) => s
    .replaceAll('İ', 'i')
    .replaceAll('I', 'i')
    .toLowerCase()
    .split('')
    .map((c) => _folds[c] ?? c)
    .join()
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

/// Adı cümlede geçen cihaz ve cümlenin geri kalanı; ad geçmiyorsa cihaz null. Birden çok ad
/// uyarsa uzun olan kazanır ("Salon" ile "Salon PC").
({PairedAgent? agent, String rest}) voiceDevice(
  String text,
  List<PairedAgent> agents,
) {
  final words = foldSpeech(text).split(' ');
  ({PairedAgent agent, int at, int length})? best;
  for (final a in agents) {
    final name = foldSpeech(a.displayName).split(' ');
    if (name.first.isEmpty || (best != null && name.length <= best.length)) {
      continue;
    }
    for (var i = 0; i + name.length <= words.length; i++) {
      final last = name.length - 1;
      bool same(int j) {
        final w = words[i + j], n = name[j];
        // Son sözcük kesmesiz ek almış olabilir: "laptopu".
        return w == n ||
            (j == last &&
                n.length >= 4 &&
                w.startsWith(n) &&
                w.length - n.length <= 3);
      }

      if ([for (var j = 0; j <= last; j++) j].every(same)) {
        best = (agent: a, at: i, length: name.length);
        break;
      }
    }
  }
  if (best == null) return (agent: null, rest: words.join(' '));
  return (
    agent: best.agent,
    rest: [
      ...words.take(best.at),
      ...words.skip(best.at + best.length),
    ].join(' '),
  );
}

final _computer = RegExp(
  r'\b(bilgisayar\w*|pc|laptop\w*|masaustu\w*|computer|desktop)\b',
);
final _phone = RegExp(r'\b(telefon\w*|tablet\w*|phone)\b');
final _volume = RegExp(r'\b(ses|sesi|sesini|volume|sound)\b');
final _music = RegExp(
  r'\b(muzik|muzigi|sarki|sarkiyi|sarkiya|parca|parcayi|parcaya|video|videoyu|filmi|music|song|track)\b',
);

/// Cümleyi eyleme çevirir; anlaşılmazsa null. Türkçe ve İngilizce birlikte tanınır. Sözcükler
/// tam eşleşir: "kilitleme" "kilitle" sayılmaz. [named]: cihazın adı söylendi ve cümleden
/// çıkarıldı, yani "Salon PC'yi kapat" → "yi kapat".
VoiceCommand? parseVoice(String text, {bool named = false}) {
  final t = foldSpeech(text);
  bool has(String pattern) => RegExp('\\b(?:$pattern)\\b').hasMatch(t);
  final kind = _computer.hasMatch(t)
      ? VoiceKind.computer
      : _phone.hasMatch(t)
      ? VoiceKind.phone
      : null;
  VoiceCommand cmd(VoiceAction a, {int? amount, String? app}) =>
      VoiceCommand(a, amount: amount, app: app, kind: kind);

  if (t.isEmpty || has("don t|dont|do not|never|sakin|istemiyorum|degil")) {
    return null;
  }

  final off = has('kapat|kapa|kapatir misin|turn off|power off|shut off');
  final on = has('ac|acar misin|turn on');

  if (has('iptal|iptal et|vazgec|cancel|abort')) {
    return has(
          r'kapat\w*|kapan\w*|yeniden|baslat\w*|shut ?down|restart|reboot|power',
        )
        ? cmd(VoiceAction.cancelPower)
        : null;
  }
  if (has('yeniden baslat|yeniden baslatir misin|restart|reboot')) {
    return cmd(VoiceAction.restart);
  }
  if (has('hazirda beklet|hazirda bekletme|hibernate')) {
    return cmd(VoiceAction.hibernate);
  }
  if (has('oturumu kapat|log off|log out|logout|sign out')) {
    return cmd(VoiceAction.logoff);
  }
  if (has('uyut|uykuya al|uyku moduna al|uyku moduna gecir|sleep')) {
    return cmd(VoiceAction.sleep);
  }

  if (has('sesini ac|sesi geri ac|unmute')) return cmd(VoiceAction.unmute);
  if (has('sessize al|sustur|mute')) return cmd(VoiceAction.mute);
  if (_volume.hasMatch(t)) {
    final up = has('artir|yukselt|up|raise|increase|louder');
    final down = has('azalt|kis|dusur|alcalt|down|lower|decrease');
    final number = RegExp(
      r'(\bto )?(?:\byuzde )?\b(\d{1,3})(?: ?(a|e|ya|ye)\b)?',
    ).firstMatch(t);
    final half = has('yariya|yarisina|half');
    if (number != null || half) {
      final n = half ? 50 : int.parse(number![2]!);
      if (n > 100) return null;
      final to = half || number![1] != null || number[3] != null;
      return up && !to
          ? cmd(VoiceAction.volumeUp, amount: n)
          : down && !to
          ? cmd(VoiceAction.volumeDown, amount: n)
          : cmd(VoiceAction.volumeSet, amount: n);
    }
    if (up) return cmd(VoiceAction.volumeUp);
    if (down) return cmd(VoiceAction.volumeDown);
    if (off) return cmd(VoiceAction.mute);
    if (on) return cmd(VoiceAction.unmute);
    return null;
  }

  if (has('telefonumu bul|telefonu bul|telefonumu caldir|telefonu caldir') ||
      has('find my phone|find the phone|ring my phone|ring the phone')) {
    return VoiceCommand(VoiceAction.ring, kind: VoiceKind.phone);
  }
  final music = _music.hasMatch(t);
  if (has('sonraki|siradaki|next|skip')) return cmd(VoiceAction.next);
  if (has('onceki|previous')) return cmd(VoiceAction.previous);
  if (has('durdur|duraklat|pause') || (music && (off || has('stop')))) {
    return cmd(VoiceAction.pause);
  }
  if (has('oynat|devam et|devam ettir|resume') ||
      (music && (on || has('cal|baslat|play'))) ||
      t == 'play') {
    return cmd(VoiceAction.play);
  }

  if (has('kilitle|kilitler misin|lock')) return cmd(VoiceAction.lock);
  if (has('ekrani|ekranini|screen')) {
    return on || has('goster|izle|show|watch|view')
        ? cmd(VoiceAction.screen)
        : null; // "ekranı kapat" bilgisayarı kapatmak değildir
  }

  // Kapatma yalnız cümlede başka bir şey yoksa: "ışığı kapat" ya da "Spotify'ı kapat" değil.
  final shut = has('shut ?down');
  if (off || shut) {
    final rest = t
        .replaceAll(_computer, ' ')
        .replaceAll(_phone, ' ')
        .replaceAll(
          RegExp(
            r'\b(kapat|kapa|kapatir misin|turn off|power off|shut off|shut ?down|'
            r'lutfen|please|hemen|simdi|now|the|my|i|yi|u|yu|ni|nu)\b',
          ),
          ' ',
        )
        .trim();
    return rest.isEmpty && (kind != null || named || shut)
        ? cmd(VoiceAction.shutdown)
        : null;
  }

  final app =
      RegExp(
        r'^(?:lutfen )?(.+?) (?:ac|acar misin|baslat|calistir)(?: lutfen)?$',
      ).firstMatch(t)?[1] ??
      RegExp(r'^(?:please )?(?:open|launch|start|run) (.+?)(?: please)?$')
          .firstMatch(t)?[1];
  if (app == null) return null;
  final name = app
      .replaceAll(
        RegExp(
          r'\b(bilgisayarda|bilgisayardan|telefonda|pc de|on the (computer|pc)|on my (computer|pc)|uygulamasini|programini|oyununu)\b',
        ),
        ' ',
      )
      .replaceAll(RegExp(' +'), ' ')
      .trim();
  return name.isEmpty ? null : cmd(VoiceAction.openApp, app: name);
}

final _suffix = RegExp(r' (?:i|yi|u|yu|ni|nu|a|e|ya|ye)$');
final _glued = RegExp(r'(?:yi|yu|ni|nu|i|u)$');

/// Söylenen ada en yakın uygulama: önce aynısı, sonra o adla başlayan, sonra içinde geçen.
/// Eşit uygun birden çok uygulama varsa adı en kısa olan.
AppInfo? findSpokenApp(String spoken, List<AppInfo> apps) {
  final said = foldSpeech(spoken);
  final bare = said.replaceFirst(_suffix, '');
  final names = {said, bare, bare.replaceFirst(_glued, '')}
    ..removeWhere((n) => n.length < 2);
  final folded = [for (final a in apps) (app: a, name: foldSpeech(a.name))]
    ..sort((a, b) => a.name.length.compareTo(b.name.length));
  // Boşluklar konuşmada kayar: "you tube", "vs code".
  String tight(String s) => s.replaceAll(' ', '');
  for (final test in <bool Function(String app, String n)>[
    (app, n) => tight(app) == tight(n),
    (app, n) => app.startsWith('$n '),
    (app, n) => n.length >= 3 && ' $app '.contains(' $n '),
    (app, n) => n.length >= 4 && tight(app).startsWith(tight(n)),
  ]) {
    for (final n in names) {
      for (final f in folded) {
        if (test(f.name, n)) return f.app;
      }
    }
  }
  return null;
}

/// Komutun gideceği cihaz. Sıra: adı söylenen, açık olan ([current]), son kullanılan ([last]),
/// tek uygun olan. Cihaz türü söylendiyse yalnız o türdekiler. Seçilemezse null (sorulur).
PairedAgent? voiceTarget(
  VoiceCommand c,
  List<PairedAgent> agents, {
  PairedAgent? named,
  String? current,
  String? last,
}) {
  if (named != null) return named;
  final fit = voiceCandidates(c, agents);
  PairedAgent? byId(String? id) =>
      fit.where((a) => a.deviceId == id).firstOrNull;
  return byId(current) ?? byId(last) ?? (fit.length == 1 ? fit.single : null);
}

/// Komutun gidebileceği cihazlar.
List<PairedAgent> voiceCandidates(VoiceCommand c, List<PairedAgent> agents) => [
  for (final a in agents)
    if (switch (c.kind) {
      null => true,
      VoiceKind.phone => a.platform == 'android',
      VoiceKind.computer => a.platform != 'android',
    })
      a,
];
