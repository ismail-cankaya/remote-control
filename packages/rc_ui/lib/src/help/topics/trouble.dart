import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> troubleTopics(HelpText t) {
  final l = t.l;
  final controlling = t('Yöneten cihazda', 'On the controlling device');
  final controlled = t('Yönetilen cihazda', 'On the controlled device');
  final removeScreen = HelpScreen([
    HRow(l.addressesTitle),
    HButton(l.removeDevice, soft: true, hit: true),
  ], title: t.pcName);
  final pairHere = HelpScreen([
    HRow(l.accessSettings),
    HButton(l.pairNewDevice, hit: true),
  ], title: l.thisDeviceTitle);

  return [
    HelpTopic(
      id: 'unreachable',
      title: t('Cihaza ulaşılamıyor', 'The device can’t be reached'),
      intro: t(
        'Çoğu zaman cihaz kapalıdır ya da iki cihaz ayrı ağdadır. Sırayla bakın.',
        'Usually the device is off or the two devices are on different networks. Check in this order.',
      ),
      words: t(
        'bağlanmıyor bağlantı yok kopuyor ağ özel ortak',
        'not connecting no connection drops network private public',
      ),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayar açık ve uyanık olsun. İki cihaz da aynı Wi-Fi’de ya da VPN’de olsun.',
            'Make sure the computer is on and awake, and both devices are on the same Wi-Fi or VPN.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.wifi),
              HText(t('Ev ağı', 'Home network'), center: true),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.wifi),
              HText(t('Ev ağı', 'Home network'), center: true),
            ], centered: true),
            link: HelpLink.dots,
          ),
        ),
        HelpStep.pc(
          t(
            'Windows’un ağ ayarında profil türünü {{Özel ağ}} yapın.',
            'In Windows network settings set the profile type to {{Private network}}.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t('Ortak ağ', 'Public network')),
              HRow(t('Özel ağ', 'Private network'), selected: true, hit: true),
            ], title: t('Ağ profili türü', 'Network profile type')),
          ),
        ),
        HelpStep.phone(
          t(
            'Ulaşılamayan cihaz telefonsa **${l.agentSwitchTitle}** anahtarı açık olsun.',
            'If the device is a phone, turn on **${l.agentSwitchTitle}** there.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.agentSwitchTitle, on: true, hit: true),
            ], title: l.settingsAccessPhone),
          ),
        ),
        HelpStep.both(
          t(
            '**${l.settingsConnection}** bölümündeki adres değiştiyse yenisini öbür cihazda **${l.addressesTitle}**’e ekleyin.',
            'If the address under **${l.settingsConnection}** has changed, add the new one to **${l.addressesTitle}** on the other device.',
          ),
          HelpScene(
            HelpScreen([
              HRow(l.addressTitle, end: '192.168.1.24', selected: true),
            ], title: l.settingsConnection),
            HelpScreen([
              HField(l.addressNew, '192.168.1.24'),
              HButton(l.addressAdd, hit: true),
            ], title: l.addressesTitle),
          ),
        ),
      ],
      related: ['not-listed', 'outside', 'service-down', 'screen-off-drops'],
      go: const HelpGo.settings(SettingsSection.connection),
    ),
    HelpTopic(
      id: 'not-listed',
      title: t('Cihaz listede görünmüyor', 'The device isn’t in the list'),
      intro: t(
        'Otomatik bulma bazı modemlerde çalışmaz. Cihazı adresiyle ekleyebilirsiniz.',
        'Automatic discovery doesn’t work with some routers. You can add the device by its address.',
      ),
      words: t('bulunamadı çıkmıyor keşif modem', 'not found discovery router'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’ın **${l.settingsConnection}** bölümünde **${l.discoveryTitle}** açık olsun.',
            'Turn on **${l.discoveryTitle}** under **${l.settingsConnection}** in Settings.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.autoReconnectTitle, on: true),
              HRow(l.discoveryTitle, on: true, hit: true),
            ], title: l.settingsConnection),
          ),
          tag: controlling,
        ),
        HelpStep.both(
          t(
            'Yine görünmüyorsa **${l.addDevice}** sayfasında adresini yazın.',
            'If it still isn’t there, type its address on the **${l.addDevice}** page.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.scanQr, soft: true),
              HField(l.hostLabel, '192.168.1.20', hit: true),
            ], title: l.addDevice),
            pc: HelpScreen([
              HRow(l.addressTitle, end: '192.168.1.20', selected: true),
            ], title: l.settingsConnection),
          ),
          tag: controlling,
        ),
      ],
      related: ['add-by-address', 'unreachable'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'identity-changed',
      title: t(
        'Cihazın kimliği değişti yazıyor',
        'It says the device’s identity changed',
      ),
      intro: t(
        'Uygulama o cihazda silinip yeniden kurulduysa bu beklenir. Kurmadıysanız güvendiğiniz bir ağa geçmeden eşleştirmeyin.',
        'This is expected if the app was removed and installed again there. If it wasn’t, don’t pair until you’re on a network you trust.',
      ),
      words: t('güvenlik araya giren yeniden kurulum', 'security reinstall'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde cihazı açıp **${l.removeDevice}**’a basın.',
            'In Settings open **${l.devicesTitle}**, choose the device and press **${l.removeDevice}**.',
          ),
          t.onPhone(removeScreen),
          tag: controlling,
        ),
        HelpStep.both(
          t(
            'Öbür cihazda **${l.pairNewDevice}**’e basın ve yeniden ekleyin.',
            'Press **${l.pairNewDevice}** on the other device and add it again.',
          ),
          t.onPc(pairHere),
          tag: controlled,
        ),
      ],
      related: ['add-pc', 'not-recognized'],
      go: const HelpGo.settings(SettingsSection.devices),
    ),
    HelpTopic(
      id: 'not-recognized',
      title: t(
        'Cihaz bu telefonu tanımıyor',
        'The device doesn’t recognize this phone',
      ),
      intro: t(
        'Eşleşme o cihazdan silinmiş. Yeniden eşleştirince düzelir.',
        'The pairing was deleted on that device. Pairing again fixes it.',
      ),
      words: t(
        'kumandayı tanımıyor iptal edilmiş eşleşme',
        'controller unknown revoked pairing',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde cihazı açıp **${l.removeDevice}**’a dokunun.',
            'In Settings open **${l.devicesTitle}**, choose the device and tap **${l.removeDevice}**.',
          ),
          t.onPhone(removeScreen),
        ),
        HelpStep.pc(
          t(
            '**${l.thisDeviceTitle}** sayfasında **${l.pairNewDevice}**’e basın.',
            'On the **${l.thisDeviceTitle}** page press **${l.pairNewDevice}**.',
          ),
          t.onPc(pairHere),
        ),
        HelpStep.phone(
          t(
            '**${l.addDevice}** sayfasından kodu okutun.',
            'Scan the code from the **${l.addDevice}** page.',
          ),
          t.onPhone(
            HelpScreen([HButton(l.scanQr, hit: true)], title: l.addDevice),
            pc: t.codeScreen,
          ),
        ),
      ],
      related: ['add-pc', 'revoke', 'identity-changed'],
      go: const HelpGo.settings(SettingsSection.devices),
    ),
    HelpTopic(
      id: 'service-down',
      title: t(
        'Arka plan servisine bağlanılamıyor',
        'Can’t connect to the background service',
      ),
      intro: t(
        'Bilgisayarı yönetilebilir yapan parça çalışmıyor demektir.',
        'The part that lets the computer be controlled isn’t running.',
      ),
      words: t(
        'hizmet servis çalışmıyor services.msc',
        'service not running services.msc',
      ),
      steps: [
        HelpStep.pc(
          t('Bilgisayarı yeniden başlatın.', 'Restart the computer.'),
          t.onPc(
            HelpScreen([
              const HIcon(Icons.restart_alt),
              HText(l.actionRestart, center: true),
            ], centered: true),
          ),
        ),
        HelpStep.pc(
          t(
            'Düzelmezse Windows’ta {{Hizmetler}}’i açın, {{Remote Control Agent}} satırını sağ tıklayıp {{Başlat}}’ı seçin.',
            'If that doesn’t help, open {{Services}} in Windows, right-click {{Remote Control Agent}} and choose {{Start}}.',
          ),
          t.onPc(
            HelpScreen([
              const HRow('Remote Control Agent', selected: true),
              HButton(t('Başlat', 'Start'), hit: true),
            ], title: t('Hizmetler', 'Services')),
          ),
        ),
        HelpStep.pc(
          t(
            'Yine olmazsa kurulum dosyasını yeniden çalıştırın. Eşleşmeleriniz kalır.',
            'If it still fails, run the setup file again. Your pairings stay.',
          ),
          t.onPc(
            HelpScreen([
              const HRow(
                'RemoteControl-Setup.exe',
                icon: Icons.download_outlined,
                hit: true,
              ),
            ], title: t('İndirilenler', 'Downloads')),
          ),
        ),
      ],
      related: ['unreachable', 'save-log', 'install-pc'],
    ),
    HelpTopic(
      id: 'black-screen',
      title: t('Bilgisayarın ekranı siyah', 'The computer’s screen is black'),
      intro: t(
        'Uyuyan ekran birkaç saniyede kendiliğinden açılır. Siyah kalıyorsa kilit ekranı ya da yönetici penceresi açıktır.',
        'A sleeping screen wakes up in a few seconds. If it stays black, the lock screen or an admin window is open.',
      ),
      words: t(
        'görüntü yok yayın başlamıyor kilit yönetici',
        'no picture stream lock admin',
      ),
      steps: [
        HelpStep.both(
          t(
            'Ekranı kapatıp yeniden açın ve **${l.screenAdminConnect}**’ı işaretleyin.',
            'Close the screen, open it again and tick **${l.screenAdminConnect}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.screenAdminConnect, on: true, hit: true),
              HButton(l.screenStart),
            ], title: l.panelScreenTab),
          ),
          tag: controlling,
        ),
        HelpStep.both(
          t(
            'Bilgisayarın Windows parolasını girin ya da bilgisayardaki soruyu onaylayın.',
            'Enter the computer’s Windows password or approve the question on the computer.',
          ),
          HelpScene(
            const HelpScreen([HIcon(Icons.lock_outline)], centered: true),
            HelpScreen([
              HField(l.elevationPasswordLabel, '••••••'),
              HButton(l.elevationConfirm, hit: true),
            ], title: l.elevationTitle),
            leftOn: false,
          ),
          tag: controlling,
        ),
      ],
      related: ['cad-fails', 'unreachable'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
    HelpTopic(
      id: 'phone-screen-fails',
      title: t('Telefonun ekranı açılmıyor', 'The phone’s screen doesn’t open'),
      intro: t(
        'Android, ekranın paylaşılması için telefonda onay ister.',
        'Android asks for approval on the phone before the screen is shared.',
      ),
      words: t('ekran kaydı onay yayın', 'screen recording approval stream'),
      steps: [
        HelpStep.phone(
          t(
            'Bilgisayardan ekranı açınca telefonda çıkan soruyu onaylayın.',
            'When you open the screen from the computer, approve the question on the phone.',
          ),
          HelpScene(
            HelpScreen([HButton(l.screenStart)], title: l.panelScreenTab),
            HelpScreen([
              HText(t('Ekran paylaşılsın mı?', 'Share your screen?')),
              HButton(t('Başlat', 'Start'), hit: true),
            ], centered: true),
            leftOn: false,
          ),
        ),
        HelpStep.phone(
          t(
            'Her seferinde sorulmasın diye **${l.keepSharing}** anahtarını açın.',
            'Turn on **${l.keepSharing}** so you aren’t asked every time.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.keepSharing, on: true, hit: true),
              HRow(l.autoConsent, on: false),
            ], title: l.screenShareSection),
          ),
        ),
      ],
      related: ['allow-phone', 'permissions', 'screen-off-drops'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'screen-off-drops',
      title: t(
        'Ekran kapanınca telefon kopuyor',
        'The phone disconnects when its screen turns off',
      ),
      intro: t(
        'Android pil tasarrufu için uygulamayı durduruyor olabilir.',
        'Android may be stopping the app to save battery.',
      ),
      words: t('pil uyku arka plan kısıtlama', 'battery sleep background'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.settingsAccessPhone}** bölümünde **${l.permissionsTitle}** satırına dokunun.',
            'In Settings open **${l.settingsAccessPhone}** and tap **${l.permissionsTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.agentSwitchTitle, on: true),
              HRow(l.permissionsTitle, hit: true),
            ], title: l.settingsAccessPhone),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.permBatteryOptimization}** yanındaki **${l.permissionGrant}**’e dokunun ve onaylayın.',
            'Tap **${l.permissionGrant}** next to **${l.permBatteryOptimization}** and allow it.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(
                l.permBatteryOptimization,
                end: l.permissionGrant,
                hit: true,
              ),
            ], title: l.permissionsTitle),
          ),
        ),
      ],
      related: ['permissions', 'unreachable'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'cad-fails',
      title: t('Ctrl+Alt+Del çalışmıyor', 'Ctrl+Alt+Del doesn’t work'),
      intro: t(
        'Bu tuşlar hep önünüzdeki bilgisayarda çalışır. Öbürüne göndermek için oradaki izin açık olmalı.',
        'These keys always work on the computer in front of you. To send them, the other computer must allow it.',
      ),
      words: t('görev yöneticisi kilit sas', 'task manager lock sas'),
      steps: [
        HelpStep.pc(
          t(
            'Ayarlar’ın **${l.settingsAccessPc}** bölümünde **${l.allowSas}** anahtarını açın.',
            'In Settings open **${l.settingsAccessPc}** and turn on **${l.allowSas}**.',
          ),
          t.onPcs(
            null,
            HelpScreen([
              HRow(l.allowSas, on: true, hit: true),
            ], title: l.settingsAccessPc),
            leftOn: false,
          ),
          tag: t('Yönetilen bilgisayarda', 'On the controlled computer'),
        ),
        HelpStep.pc(
          t(
            'Ekran açıkken üst çubuktan **${l.screenSendSas}**’i seçin.',
            'With the screen open, choose **${l.screenSendSas}** in the top bar.',
          ),
          t.onPcs(
            HelpScreen([
              HButton(l.screenSendSas, soft: true, hit: true),
              const HFill(),
            ], title: l.panelScreenTab),
            const HelpScreen.desk(),
            rightOn: false,
          ),
          tag: t('Yöneten bilgisayarda', 'On the controlling computer'),
        ),
      ],
      related: ['black-screen', 'pc-to-pc'],
    ),
    HelpTopic(
      id: 'save-log',
      title: t('Sorun kaydını dosyaya almak', 'Saving the problem log'),
      intro: t(
        'Uygulama ne yaptığını bu bilgisayarda bir kayda yazar. Kendiliğinden hiçbir yere göndermez.',
        'The app keeps a log of what it does on this computer. It’s never sent anywhere by itself.',
      ),
      words: t(
        'log günlük zip tanılama hata bildir',
        'log zip diagnostic report',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Ayarlar’ın **${l.settingsAbout}** bölümünde **${l.logExport}** yanındaki **${l.logExportAction}**’a basın.',
            'In Settings open **${l.settingsAbout}** and press **${l.logExportAction}** next to **${l.logExport}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.logExport),
              HButton(l.logExportAction, soft: true, hit: true),
            ], title: l.settingsAbout),
          ),
        ),
        HelpStep.pc(
          t(
            'Windows’un sorusunu onaylayın ve bu bilgisayarda bir klasör seçin.',
            'Approve when Windows asks and choose a folder on this computer.',
          ),
          t.onPc(
            HelpScreen([
              HRow(
                t('Belgeler', 'Documents'),
                icon: Icons.folder_outlined,
                selected: true,
              ),
              HRow(t('Masaüstü', 'Desktop'), icon: Icons.folder_outlined),
              HButton(l.save, hit: true),
            ]),
          ),
        ),
      ],
      note: t(
        'Kayıtta cihaz adları, adresler ve dosya yolları bulunur. Paylaşmadan önce bakın.',
        'The log contains device names, addresses and file paths. Look through it before sharing.',
      ),
      related: ['service-down', 'unreachable'],
      go: const HelpGo.settings(SettingsSection.about, only: HelpAt.pc),
    ),
  ];
}
