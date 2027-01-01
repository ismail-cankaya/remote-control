import 'package:flutter/foundation.dart';

import '../guide/guide_page.dart' show GuideEnd;
import '../l10n/rc_localizations.dart';
import '../nav/device_sections.dart';
import '../nav/nav_state.dart';
import 'scene.dart';

/// Konu yazarken seçili dil ve uygulamanın kendi metinleri (ADR-0118). Düğme adları [l]'den gelir,
/// böylece anlatım ve resim uygulamadaki yazıyla aynı kalır.
class HelpText {
  const HelpText(this.l);
  final RcLocalizations l;
  bool get english => l.localeName == 'en';

  /// Seçili dildeki metin. Kesme işareti uygulamadaki gibi düz yazılır.
  String call(String tr, String en) => (english ? en : tr).replaceAll('’', "'");
}

/// Yardımın başlıkları, listedeki sırayla.
enum HelpCategory {
  setup,
  devices,
  screen,
  input,
  files,
  apps,
  sound,
  phone,
  chat,
  balance,
  guard,
  security,
  trouble,
}

/// Adımın yapıldığı cihaz.
enum HelpAt { pc, phone, both }

/// Bir adım. [text] içinde `**Cihaz ekle**` uygulamadaki, `{{Paylaş}}` başka yerdeki (Windows,
/// Android) bir düğmenin adıdır. İkisi de kalın yazılır; ilkinin uygulamada var olduğu test edilir.
@immutable
class HelpStep {
  const HelpStep(this.at, this.text, this.scene, {this.tag});
  const HelpStep.pc(this.text, this.scene, {this.tag}) : at = HelpAt.pc;
  const HelpStep.phone(this.text, this.scene, {this.tag}) : at = HelpAt.phone;
  const HelpStep.both(this.text, this.scene, {this.tag}) : at = HelpAt.both;
  final HelpAt at;
  final String text;
  final HelpScene scene;

  /// "Bilgisayarda" yerine yazılacak: iki bilgisayarlı konularda hangisi olduğu.
  final String? tag;
}

/// Konunun altındaki düğmenin gideceği yer.
@immutable
class HelpGo {
  /// Cihaz ekleme sayfası.
  const HelpGo.addDevice()
    : settings = null,
      section = null,
      onPhone = false,
      guide = GuideEnd.addDevice,
      only = null;

  /// Bu cihazın eşleştirme kodu.
  const HelpGo.showCode({this.only})
    : settings = null,
      section = null,
      onPhone = false,
      guide = GuideEnd.showCode;

  /// Ayarlar'ın bir bölümü.
  const HelpGo.settings(SettingsSection this.settings, {this.only})
    : section = null,
      onPhone = false,
      guide = null;

  /// Yönetilen cihazın bir bölümü; [onPhone]: yönetilen cihaz telefon.
  const HelpGo.device(
    DeviceSection this.section, {
    this.onPhone = false,
    this.only,
  }) : settings = null,
       guide = null;

  final GuideEnd? guide;
  final SettingsSection? settings;
  final DeviceSection? section;
  final bool onPhone;

  /// Verilirse düğme yalnız bu cihazdaki uygulamada görünür.
  final HelpAt? only;
}

@immutable
class HelpTopic {
  const HelpTopic({
    required this.id,
    required this.title,
    required this.intro,
    required this.steps,
    this.note,
    this.related = const [],
    this.go,
    this.words = '',
  });

  /// Kısa İngilizce ad; `related` bununla bağlanır.
  final String id;
  final String title;

  /// Başlığın altındaki bir ya da iki kısa cümle.
  final String intro;
  final List<HelpStep> steps;
  final String? note;
  final List<String> related;
  final HelpGo? go;

  /// Aramada bulunması için başka sözcükler.
  final String words;
}
