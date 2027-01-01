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
}
