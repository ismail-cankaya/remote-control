import 'package:material_ui/material_ui.dart';

import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> setupTopics(HelpText t) {
  final l = t.l;
  return [
    HelpTopic(
      id: 'install-pc',
      title: t('Bilgisayara kurmak', 'Installing on the computer'),
      intro: t(
        'Kurulum birkaç dakika sürer. Windows yönetici onayı ister.',
        'Setup takes a few minutes. Windows asks for administrator approval.',
      ),
      words: t('yükle indir exe kurulum', 'download exe setup'),
      steps: [
        HelpStep.pc(
          t(
            'İndirdiğiniz kurulum dosyasını açın ve Windows’un sorusuna {{Evet}} deyin.',
            'Open the setup file you downloaded and answer {{Yes}} when Windows asks.',
          ),
          t.onPc(
            HelpScreen([
              HText(t('Bu uygulamaya izin verilsin mi?', 'Allow this app?')),
              HPair(
                HButton(t('Evet', 'Yes'), hit: true),
                HButton(t('Hayır', 'No'), soft: true),
              ),
            ], centered: true),
          ),
        ),
        HelpStep.pc(
          t(
            'Eklentileri seçin. Hepsini sonradan uygulamadan da kurabilirsiniz.',
            'Choose the add-ons. You can also install them later from the app.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.sectionBalance, on: true),
              HRow(l.sectionNetworkGuard, on: true),
              HRow(t('Oyun kolu sürücüsü', 'Gamepad driver'), on: false),
            ], title: t('Kurulum', 'Setup')),
          ),
        ),
        HelpStep.pc(
          t(
            'Kurulum bitince Başlat menüsünden Remote Control’ü açın.',
            'When setup finishes, open Remote Control from the Start menu.',
          ),
          t.onPc(
            HelpScreen([
              HRow(
                'Remote Control',
                icon: Icons.desktop_windows_outlined,
                hit: true,
              ),
              HRow(t('Takvim', 'Calendar'), icon: Icons.calendar_today),
              HRow(t('Fotoğraflar', 'Photos'), icon: Icons.photo_outlined),
            ], title: t('Başlat', 'Start')),
          ),
        ),
      ],
      note: t(
        'Güvenlik ağını ya da oyun kolu sürücüsünü kuracaksanız önce bir Windows geri yükleme noktası oluşturun.',
        'If you’ll install the network guard or the gamepad driver, create a Windows restore point first.',
      ),
      related: ['windows-warning', 'install-phone', 'add-pc'],
    ),
    HelpTopic(
      id: 'windows-warning',
      title: t('Windows uyarısını geçmek', 'Getting past the Windows warning'),
      intro: t(
        'Windows, az indirilen kurulum dosyalarında bu uyarıyı gösterir. Dosyayı uygulamanın kendi sayfasından indirdiyseniz devam edin.',
        'Windows shows this for setup files that few people have downloaded. Continue if you got the file from the app’s own page.',
      ),
      words: t(
        'smartscreen kişisel bilgisayarınızı korudu virüs',
        'smartscreen protected your PC virus',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Uyarıda {{Ek bilgi}} yazısına tıklayın.',
            'Click {{More info}} in the warning.',
          ),
          t.onPc(
            HelpScreen([
              HText(
                t(
                  'Windows kişisel bilgisayarınızı korudu',
                  'Windows protected your PC',
                ),
              ),
              HButton(t('Ek bilgi', 'More info'), soft: true, hit: true),
              const HFill(),
              HButton(t('Çalıştırma', 'Don’t run'), soft: true),
            ]),
          ),
        ),
        HelpStep.pc(
          t(
            'Alttaki {{Yine de çalıştır}} düğmesine basın.',
            'Press {{Run anyway}} at the bottom.',
          ),
          t.onPc(
            HelpScreen([
              HText(
                t(
                  'Windows kişisel bilgisayarınızı korudu',
                  'Windows protected your PC',
                ),
              ),
              const HText.muted('RemoteControl-Setup.exe'),
              const HFill(),
              HPair(
                HButton(t('Yine de çalıştır', 'Run anyway'), hit: true),
                HButton(t('Çalıştırma', 'Don’t run'), soft: true),
              ),
            ]),
          ),
        ),
      ],
      note: t(
        'Dosya size başka biri tarafından gönderildiyse çalıştırmayın.',
        'Don’t run the file if someone else sent it to you.',
      ),
      related: ['install-pc'],
    ),
    HelpTopic(
      id: 'install-phone',
      title: t('Telefona kurmak', 'Installing on the phone'),
      intro: t(
        'Uygulama bir APK dosyasıyla kurulur. Android ilk seferde izin ister.',
        'The app is installed from an APK file. Android asks for permission the first time.',
      ),
      words: t('apk yükle indir bilinmeyen', 'apk download unknown'),
      steps: [
        HelpStep.phone(
          t(
            'İndirdiğiniz APK dosyasına dokunun.',
            'Tap the APK file you downloaded.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow('RemoteControl.apk', hit: true),
              HRow(t('Tatil.jpg', 'Holiday.jpg')),
            ], title: t('İndirilenler', 'Downloads')),
          ),
        ),
        HelpStep.phone(
          t(
            'Android sorarsa {{Ayarlar}}’a girip bu kaynağa izin verin, sonra geri dönün.',
            'If Android asks, open {{Settings}}, allow this source, then go back.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(
                t('Bu kaynağa izin ver', 'Allow from this source'),
                on: true,
                hit: true,
              ),
            ], title: t('Bilinmeyen uygulamalar', 'Unknown apps')),
          ),
        ),
        HelpStep.phone(
          t(
            '{{Yükle}}’ye dokunun, bitince uygulamayı açın.',
            'Tap {{Install}}, then open the app.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.install_mobile),
              HText(l.appTitle, center: true),
              HButton(t('Yükle', 'Install'), hit: true),
            ], centered: true),
          ),
        ),
      ],
      related: ['permissions', 'add-pc', 'allow-phone'],
    ),
    HelpTopic(
      id: 'permissions',
      title: t('Telefonda izin vermek', 'Granting permissions on the phone'),
      intro: t(
        'İzinler, telefonu bilgisayardan yönetirken gerekir. Yalnız kullanacağınız işlevlerinkini verin.',
        'Permissions are needed to control the phone from the computer. Grant only the ones you’ll use.',
      ),
      words: t(
        'erişilebilirlik pil dosya bildirim rahatsız etmeyin',
        'accessibility battery files notification do not disturb',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’da **${l.settingsAccessPhone}** bölümünü açın.',
            'Open **${l.settingsAccessPhone}** in Settings.',
          ),
          t.onPhone(
            t.settings(
              l.settingsAccessPhone,
              before: [l.devicesTitle],
              after: [l.settingsAbout],
            ),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.permissionsTitle}** satırına dokunun.',
            'Tap **${l.permissionsTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.findPhone, on: false),
              HRow(l.permissionsTitle, end: '2/5', hit: true),
            ], title: l.settingsAccessPhone),
          ),
        ),
        HelpStep.phone(
          t(
            'İstediğiniz iznin yanındaki **${l.permissionGrant}**’e dokunun ve açılan Android ayarında izin verin.',
            'Tap **${l.permissionGrant}** next to a permission and allow it in the Android setting that opens.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.permNotificationPolicy, end: l.permissionGrant),
              HRow(l.permAllFiles, end: l.permissionGrant, hit: true),
              HRow(l.permAccessibility, end: l.permissionGrant),
            ], title: l.permissionsTitle),
          ),
        ),
      ],
      note: t(
        '**${l.permBatteryOptimization}** izni verilmezse ekran kapanınca bağlantı kopabilir.',
        'Without **${l.permBatteryOptimization}**, the connection may drop when the screen turns off.',
      ),
      related: ['allow-phone', 'screen-off-drops', 'add-phone'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'allow-phone',
      title: t(
        'Telefonu uzaktan kontrole açmak',
        'Allowing remote control of the phone',
      ),
      intro: t(
        'Telefonu bilgisayardan yönetmek için bu anahtar açık olmalı. Bilgisayarı telefondan yönetmek için gerekmez.',
        'This switch must be on to control the phone from the computer. You don’t need it to control the computer from the phone.',
      ),
      words: t('ajan aç kapat durdur', 'agent turn on off stop'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’da **${l.settingsAccessPhone}** bölümünü açın.',
            'Open **${l.settingsAccessPhone}** in Settings.',
          ),
          t.onPhone(
            t.settings(
              l.settingsAccessPhone,
              before: [l.devicesTitle],
              after: [l.settingsAbout],
            ),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.agentSwitchTitle}** anahtarını açın.',
            'Turn on **${l.agentSwitchTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.agentSwitchTitle, on: true, hit: true),
              HRow(l.permissionsTitle, end: '2/5'),
            ], title: l.settingsAccessPhone),
          ),
        ),
        HelpStep.phone(
          t(
            'Açıkken bildirim çubuğunda bir bildirim durur. Kapatmak için oradaki durdurma düğmesi yeter.',
            'A notification stays while it’s on. You can turn it off with the stop button there.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(
                l.appTitle,
                icon: Icons.settings_remote_outlined,
                selected: true,
              ),
            ], title: t('Bildirimler', 'Notifications')),
          ),
        ),
      ],
      related: ['add-phone', 'permissions', 'phone-screen-fails'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'update',
      title: t('Uygulamayı güncellemek', 'Updating the app'),
      intro: t(
        'Her cihaz kendini günceller. İki cihazda da aynı sürüm olsun.',
        'Each device updates itself. Keep the same version on both devices.',
      ),
      words: t('yeni sürüm güncelleme', 'new version upgrade'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’da **${l.settingsAbout}** bölümünü açıp **${l.updateCheckNow}**’ye basın.',
            'Open **${l.settingsAbout}** in Settings and press **${l.updateCheckNow}**.',
          ),
          HelpScene(
            HelpScreen([
              HRow(l.updateAuto, on: true),
              HButton(l.updateCheckNow, hit: true),
            ], title: l.settingsAbout),
            HelpScreen([
              HButton(l.updateCheckNow, hit: true),
            ], title: l.settingsAbout),
          ),
        ),
        HelpStep.both(
          t(
            'Yeni sürüm varsa **${l.updateInstall}**’a basın. Aynı kart Cihazlar sayfasında da çıkar.',
            'If there’s a new version, press **${l.updateInstall}**. The same card also appears on the Devices page.',
          ),
          HelpScene(
            HelpScreen([
              HText(l.updateNew('8.2')),
              HPair(
                HButton(l.updateInstall, hit: true),
                HButton(l.updateLater, soft: true),
              ),
            ], title: l.devicesTitle),
            HelpScreen([
              HText(l.updateNew('8.2')),
              HButton(l.updateInstall, hit: true),
            ], title: l.devicesTitle),
          ),
        ),
        HelpStep.both(
          t(
            'Windows’un ya da Android’in kurma sorusunu onaylayın. Eşleşmeleriniz ve ayarlarınız kalır.',
            'Approve when Windows or Android asks to install. Your pairings and settings stay.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Bu uygulamaya izin verilsin mi?', 'Allow this app?')),
              HButton(t('Evet', 'Yes'), hit: true),
            ], centered: true),
            HelpScreen([
              HText(t('Güncellensin mi?', 'Update this app?')),
              HButton(t('Güncelle', 'Update'), hit: true),
            ], centered: true),
          ),
        ),
      ],
      related: ['install-pc', 'install-phone'],
      go: const HelpGo.settings(SettingsSection.about),
    ),
    HelpTopic(
      id: 'uninstall',
      title: t('Uygulamayı kaldırmak', 'Uninstalling the app'),
      intro: t(
        'Bilgisayarda kaldırırken eşleşmelerin silinip silinmeyeceği sorulur.',
        'When you uninstall on the computer, you’re asked whether to delete the pairings.',
      ),
      words: t('sil kaldır', 'remove delete'),
      steps: [
        HelpStep.pc(
          t(
            'Windows Ayarları’nda {{Uygulamalar}}, {{Yüklü uygulamalar}} sayfasını açın.',
            'In Windows Settings open {{Apps}}, then {{Installed apps}}.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t('Yüklü uygulamalar', 'Installed apps'), hit: true),
              HRow(t('Varsayılan uygulamalar', 'Default apps')),
            ], title: t('Uygulamalar', 'Apps')),
          ),
        ),
        HelpStep.pc(
          t(
            'Remote Control’ün yanındaki üç noktadan {{Kaldır}}’ı seçin.',
            'Choose {{Uninstall}} from the three dots next to Remote Control.',
          ),
          t.onPc(
            HelpScreen([
              const HRow('Remote Control', selected: true),
              HButton(t('Kaldır', 'Uninstall'), hit: true),
            ], title: t('Yüklü uygulamalar', 'Installed apps')),
          ),
        ),
        HelpStep.pc(
          t(
            'Yeniden kuracaksanız eşleşmelerin silinmesi sorusuna {{Hayır}} deyin.',
            'If you’ll install it again, answer {{No}} when asked to delete the pairings.',
          ),
          t.onPc(
            HelpScreen([
              HText(
                t('Eşleşmeler de silinsin mi?', 'Delete the pairings too?'),
              ),
              HPair(
                HButton(t('Evet', 'Yes'), soft: true),
                HButton(t('Hayır', 'No'), hit: true),
              ),
            ], centered: true),
          ),
        ),
        HelpStep.phone(
          t(
            'Uygulama simgesine basılı tutup {{Kaldır}}’ı seçin. Telefondaki eşleşmeler silinir.',
            'Hold the app icon and choose {{Uninstall}}. The pairings on the phone are deleted.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.settings_remote_outlined),
              HText(l.appTitle, center: true),
              HButton(t('Kaldır', 'Uninstall'), hit: true),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        'Oyun kolu sürücüsünü kurduysanız listede USBip adıyla ayrıca durur.',
        'If you installed the gamepad driver, it’s listed separately as USBip.',
      ),
      related: ['revoke', 'install-pc'],
    ),
  ];
}
