/// Dokunulan dosyanın nasıl açılacağı (ADR-0045).
enum OpenKind {
  image,
  video,

  /// Cihazın varsayılan uygulamasıyla açılır.
  external,

  /// Çalıştırılabilir: bir dokunuşla açılmaz, yalnız indirilebilir.
  blocked,
}

const _images = {'jpg', 'jpeg', 'jfif', 'png', 'gif', 'webp', 'bmp'};
const _videos = {
  'mp4', 'm4v', 'mov', 'mkv', 'webm', 'avi', 'wmv', '3gp', 'mpg', 'mpeg', //
};

/// Windows'un ya da Android'in açınca çalıştırdığı, kurduğu ya da ayar değiştirdiği türler.
final _blocked = {
  ...'exe com scr pif bat cmd ps1 ps1xml ps2 psc1 psd1 psm1 vb vbe vbs js jse '
          'ws wsf wsh wsc sct hta cpl msc jar jnlp py pyw pyz pyzw pl rb '
          'msi msp mst msix msixbundle appx appxbundle appinstaller application '
          'gadget reg inf ins isp lnk url website scf library-ms search-ms '
          'settingcontent-ms chm hlp cdxml diagcab mde ade adp accde app '
          'xll xlam wll ppam docm dotm xlsm xltm pptm potm ppsm sldm '
          'iso img vhd vhdx rdp theme themepack deskthemepack '
          'apk apks xapk apkm aab'
      .split(' '),
};

String extensionOf(String name) {
  // Windows ad sonundaki nokta ve boşluğu yok sayar: `a.exe.` da programdır.
  final n = name.replaceAll(RegExp(r'[. ]+$'), '');
  final dot = n.lastIndexOf('.');
  return dot < 0 ? '' : n.substring(dot + 1).toLowerCase();
}

OpenKind openKindOf(String name) => switch (extensionOf(name)) {
  final x when _images.contains(x) => OpenKind.image,
  final x when _videos.contains(x) => OpenKind.video,
  final x when _blocked.contains(x) => OpenKind.blocked,
  _ => OpenKind.external,
};
