import 'package:material_ui/material_ui.dart';

import '../scene.dart';
import '../topic.dart';

/// Konuların resimlerinde tekrar eden parçalar.
extension HelpScenes on HelpText {
  /// Örneklerdeki cihazların adları.
  String get pcName => this('Masaüstü', 'Desktop');
  String get otherPc => this('Dizüstü', 'Laptop');
  String get phoneName => this('Telefonum', 'My phone');

  /// Yalnız bilgisayar parlak.
  HelpScene onPc(HelpScreen pc, {HelpScreen? phone}) =>
      HelpScene(pc, phone, rightOn: false);

  /// Yalnız telefon parlak.
  HelpScene onPhone(HelpScreen phone, {HelpScreen? pc}) =>
      HelpScene(pc, phone, leftOn: false);

  /// İki bilgisayar: solda yöneten, sağda yönetilen.
  HelpScene onPcs(
    HelpScreen? left,
    HelpScreen? right, {
    bool leftOn = true,
    bool rightOn = true,
    HelpLink link = HelpLink.none,
  }) => HelpScene(
    left,
    right,
    leftOn: leftOn,
    rightOn: rightOn,
    link: link,
    rightKind: HelpDevice.pc,
  );

  /// Ayarlar listesi, [hit] satırı seçili; [before] ve [after] komşu satırlar.
  HelpScreen settings(
    String hit, {
    List<String> before = const [],
    List<String> after = const [],
  }) => HelpScreen([
    for (final x in before) HRow(x),
    HRow(hit, hit: true),
    for (final x in after) HRow(x),
  ], title: l.settingsTitle);

  /// Eşleştirme kodunu gösteren cihaz.
  HelpScreen get codeScreen =>
      HelpScreen(const [HQr(), HText.big('418 203')], title: l.thisDeviceTitle);

  /// Cihazlar sayfasında bir cihazın kartı, [hit] düğmesi.
  HelpScreen deviceCard(
    String name, {
    bool screen = false,
    bool files = false,
  }) => HelpScreen([
    HRow(name, icon: Icons.computer),
    HPair(
      HButton(l.panelScreenTab, hit: screen),
      HButton(l.panelFilesTab, soft: true, hit: files),
    ),
  ], title: l.devicesTitle);

  String get controlling =>
      this('Yöneten cihazda', 'On the controlling device');
  String get controlled =>
      this('Yönetilen cihazda', 'On the controlled device');

  /// Yönetilen cihazın sayfasında [section] bölümü seçilir.
  HelpScreen sections(
    String section, {
    String? name,
    List<String> before = const [],
    List<String> after = const [],
  }) => HelpScreen([
    for (final x in before) HRow(x),
    HRow(section, hit: true),
    for (final x in after) HRow(x),
  ], title: name ?? pcName);

  /// İlk adım: telefonda bilgisayarın bir bölümünü açmak.
  HelpStep openOnPhone(
    String section, {
    List<String> before = const [],
    List<String> after = const [],
  }) => HelpStep.phone(
    this(
      'Bilgisayarı açın ve menüden **$section** bölümüne girin.',
      'Open the computer and choose **$section** from the menu.',
    ),
    onPhone(sections(section, before: before, after: after)),
  );

  /// İlk adım: bilgisayarda telefonun bir bölümünü açmak.
  HelpStep openOnPc(
    String section, {
    List<String> before = const [],
    List<String> after = const [],
  }) => HelpStep.pc(
    this(
      'Listeden telefonunuzu seçin ve **$section** bölümüne girin.',
      'Choose your phone from the list and open **$section**.',
    ),
    onPc(sections(section, name: phoneName, before: before, after: after)),
  );

  /// Ayarlar'da bu cihaza erişim bölümü.
  HelpStep accessOnPc() => HelpStep.pc(
    this(
      'Ayarlar’da **${l.settingsAccessPc}** bölümünü açın.',
      'Open **${l.settingsAccessPc}** in Settings.',
    ),
    onPc(settings(l.settingsAccessPc, before: [l.devicesTitle])),
  );

  HelpStep accessOnPhone() => HelpStep.phone(
    this(
      'Ayarlar’da **${l.settingsAccessPhone}** bölümünü açın.',
      'Open **${l.settingsAccessPhone}** in Settings.',
    ),
    onPhone(settings(l.settingsAccessPhone, before: [l.devicesTitle])),
  );

  /// Telefonda açık duran bilgisayar ekranı, üstünde çubuktaki düğmeler; [hit] dokunulacak olan.
  HelpScreen live(List<IconData> bar, {int? hit, HDesk desk = const HDesk()}) =>
      HelpScreen([
        if (bar.length == 2)
          HPair(
            HIcon(bar[0], size: 18, hit: hit == 0),
            HIcon(bar[1], size: 18, hit: hit == 1),
          )
        else
          HIcon(bar.single, size: 18, hit: hit == 0),
        desk,
      ]);
}
