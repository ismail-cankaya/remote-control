import 'package:material_ui/material_ui.dart';

import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> devicesTopics(HelpText t) {
  final l = t.l;
  // "Yeni cihaz eşleştir" düğmeli Bu cihaz sayfası.
  final pairHere = HelpScreen([
    HRow(l.accessSettings),
    HButton(l.pairNewDevice, hit: true),
  ], title: l.thisDeviceTitle);
  final addDialog = HelpScreen([
    HField(l.hostLabel, '192.168.1.20'),
    HField(l.codeLabel, '418 203', hit: true),
    HButton(l.connect),
  ], title: l.addDevice);
  final sasHere = HelpScreen([
    HText(l.sasTitle, center: true),
    const HText.big('905 317'),
    HButton(l.approve, hit: true),
  ], centered: true);
  final sasThere = HelpScreen([
    HText(l.sasTitle, center: true),
    const HText.big('905 317'),
    HButton(l.sasMatch, hit: true),
  ], centered: true);
  final sasText = t(
    'Ekranlardaki doğrulama kodu aynıysa ikisinde de onaylayın. Farklıysa iptal edin.',
    'If the verification code is the same on both screens, confirm on both. Cancel if it differs.',
  );

  return [
    HelpTopic(
      id: 'add-pc',
      title: t(
        'Bilgisayarı telefona eklemek',
        'Adding the computer to the phone',
      ),
      intro: t(
        'Bunu bir kez yaparsınız. Sonra telefonunuz bilgisayarı kendiliğinden bulur.',
        'You do this once. After that your phone finds the computer by itself.',
      ),
      words: t('eşleştir bağla qr kod', 'pair connect qr code'),
      steps: [
        HelpStep.pc(
          t(
            'Ayarlar’da **${l.thisDeviceTitle}** sayfasını açın ve **${l.pairNewDevice}**’e basın.',
            'Open **${l.thisDeviceTitle}** in Settings and press **${l.pairNewDevice}**.',
          ),
          t.onPc(pairHere),
        ),
        HelpStep.phone(
          t(
            '**${l.devicesTitle}** sayfasında sağ üstteki artıya dokunun, **${l.scanQr}**’yı seçin.',
            'On the **${l.devicesTitle}** page tap the plus at the top right and choose **${l.scanQr}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.scanQr, hit: true),
              HField(l.hostLabel, ''),
              HField(l.codeLabel, ''),
            ], title: l.addDevice),
            pc: t.codeScreen,
          ),
        ),
        HelpStep.phone(
          t(
            'Kamerayı bilgisayardaki koda tutun. Kamera kullanamıyorsanız adresi ve 6 haneli kodu yazın.',
            'Point the camera at the code on the computer. If you can’t use the camera, type the address and the 6-digit code.',
          ),
          HelpScene(
            t.codeScreen,
            const HelpScreen([
              HIcon(Icons.qr_code_scanner, size: 72),
            ], centered: true),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.both(sasText, HelpScene(sasHere, sasThere)),
      ],
      note: t(
        'Yetki tek yönlüdür. Telefonu bilgisayardan da yönetmek için ters yönde bir kez daha eşleştirin.',
        'Control works one way. To control the phone from the computer too, pair once more in the other direction.',
      ),
      related: ['add-phone', 'add-by-address', 'unreachable'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'add-phone',
      title: t(
        'Telefonu bilgisayara eklemek',
        'Adding the phone to the computer',
      ),
      intro: t(
        'Telefonunuzun ekranını, dosyalarını ve bildirimlerini bilgisayarda görmek için gerekir.',
        'Needed to see your phone’s screen, files and notifications on the computer.',
      ),
      words: t('eşleştir bağla kod android', 'pair connect code android'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’da **${l.settingsAccessPhone}** bölümünü açıp **${l.agentSwitchTitle}** anahtarını açın.',
            'In Settings open **${l.settingsAccessPhone}** and turn on **${l.agentSwitchTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.agentSwitchTitle, on: true, hit: true),
            ], title: l.settingsAccessPhone),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.thisDeviceTitle}** sayfasında **${l.pairNewDevice}**’e dokunun.',
            'On the **${l.thisDeviceTitle}** page tap **${l.pairNewDevice}**.',
          ),
          t.onPhone(pairHere),
        ),
        HelpStep.pc(
          t(
            '**${l.devicesTitle}** sayfasında artıya basın. Telefonun adresini ve 6 haneli kodu yazıp **${l.connect}**’a basın.',
            'On the **${l.devicesTitle}** page press the plus. Type the phone’s address and the 6-digit code, then press **${l.connect}**.',
          ),
          t.onPc(addDialog, phone: t.codeScreen),
        ),
        HelpStep.both(sasText, HelpScene(sasThere, sasHere)),
      ],
      note: t(
        'Telefon bilgisayarda **${l.discoveredSection}** altında görünüyorsa adres dolu gelir.',
        'If the phone is listed under **${l.discoveredSection}** on the computer, the address is filled in for you.',
      ),
      related: ['allow-phone', 'permissions', 'phone-screen-fails'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'add-by-address',
      title: t('Cihazı adresiyle eklemek', 'Adding a device by its address'),
      intro: t(
        'Cihaz listede kendiliğinden çıkmıyorsa adresini elle yazarsınız.',
        'If the device doesn’t show up by itself, you can type its address.',
      ),
      words: t('ip port 47800 elle', 'ip port 47800 manual'),
      steps: [
        HelpStep.both(
          t(
            'Ekleyeceğiniz cihazda Ayarlar’ın **${l.settingsConnection}** bölümündeki adrese bakın.',
            'On the device you’re adding, find the address under **${l.settingsConnection}** in Settings.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.addressTitle, end: '192.168.1.20', selected: true),
              HRow(l.portTitle, end: '47800'),
            ], title: l.settingsConnection),
          ),
          tag: t('Eklenecek cihazda', 'On the device to add'),
        ),
        HelpStep.both(
          t(
            'Aynı cihazda **${l.thisDeviceTitle}** sayfasını açıp **${l.pairNewDevice}**’e basın.',
            'On the same device open **${l.thisDeviceTitle}** and press **${l.pairNewDevice}**.',
          ),
          t.onPc(pairHere),
          tag: t('Eklenecek cihazda', 'On the device to add'),
        ),
        HelpStep.both(
          t(
            '**${l.addDevice}** sayfasında adresi ve kodu yazıp **${l.connect}**’a basın.',
            'On the **${l.addDevice}** page type the address and the code, then press **${l.connect}**.',
          ),
          t.onPhone(addDialog, pc: t.codeScreen),
          tag: t('Yönetecek cihazda', 'On the controlling device'),
        ),
        HelpStep.both(sasText, HelpScene(sasHere, sasThere)),
      ],
      related: ['not-listed', 'outside', 'add-pc'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'pc-to-pc',
      title: t(
        'Bilgisayardan başka bilgisayarı yönetmek',
        'Controlling another computer from a computer',
      ),
      intro: t(
        'Uygulama iki bilgisayarda da kurulu olmalı.',
        'The app must be installed on both computers.',
      ),
      words: t('uzak masaüstü pc', 'remote desktop pc'),
      steps: [
        HelpStep.pc(
          t(
            '**${l.thisDeviceTitle}** sayfasında **${l.pairNewDevice}**’e basın.',
            'On the **${l.thisDeviceTitle}** page press **${l.pairNewDevice}**.',
          ),
          t.onPcs(null, pairHere, leftOn: false),
          tag: t('Yönetilecek bilgisayarda', 'On the computer to control'),
        ),
        HelpStep.pc(
          t(
            '**${l.addDevice}** sayfasında adresi ve 6 haneli kodu yazın.',
            'On the **${l.addDevice}** page type the address and the 6-digit code.',
          ),
          t.onPcs(
            HelpScreen([
              HField(l.codeLabel, '418 203', hit: true),
              HButton(l.connect),
            ], title: l.addDevice),
            t.codeScreen,
            rightOn: false,
          ),
          tag: t('Yönetecek bilgisayarda', 'On the controlling computer'),
        ),
        HelpStep.both(
          sasText,
          t.onPcs(sasThere, sasHere),
          tag: t('İki bilgisayarda da', 'On both computers'),
        ),
        HelpStep.pc(
          t(
            'Listeden bilgisayarın **${l.panelScreenTab}** düğmesine basın.',
            'Press **${l.panelScreenTab}** on the computer’s card.',
          ),
          t.onPcs(
            t.deviceCard(t.otherPc, screen: true),
            const HelpScreen.desk(),
            rightOn: false,
          ),
          tag: t('Yönetecek bilgisayarda', 'On the controlling computer'),
        ),
      ],
      note: t(
        'Görüntüye tıklayınca klavyeniz öbür bilgisayara geçer. Geri almak için sağ Ctrl’ye basıp bırakın.',
        'When you click the picture, your keyboard goes to the other computer. Press and release right Ctrl to get it back.',
      ),
      related: ['add-by-address', 'black-screen', 'cad-fails'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'outside',
      title: t('Evin dışından bağlanmak', 'Connecting from outside your home'),
      intro: t(
        'İki cihazı da bir VPN’e bağlarsınız. Tailscale bunun için kolay ve ücretsiz bir uygulamadır.',
        'You connect both devices to a VPN. Tailscale is an easy, free app for this.',
      ),
      words: t(
        'vpn tailscale internet dışarıdan mobil veri uzak',
        'vpn tailscale internet away mobile data remote',
      ),
      steps: [
        HelpStep.both(
          t(
            'Tailscale’i iki cihaza da kurun ve aynı hesapla giriş yapın.',
            'Install Tailscale on both devices and sign in with the same account.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.vpn_lock),
              const HText('Tailscale', center: true),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.vpn_lock),
              const HText('Tailscale', center: true),
            ], centered: true),
            link: HelpLink.dots,
          ),
        ),
        HelpStep.pc(
          t(
            'Tailscale uygulamasında bilgisayarın 100 ile başlayan adresine bakın.',
            'In the Tailscale app find the computer’s address that starts with 100.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.pcName, end: '100.64.0.5', selected: true),
              HRow(t.phoneName, end: '100.64.0.9'),
            ], title: 'Tailscale'),
          ),
        ),
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçip **${l.addressesTitle}**’e bu adresi ekleyin.',
            'In Settings open **${l.devicesTitle}**, choose the computer and add this address under **${l.addressesTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow('192.168.1.20'),
              HField(l.addressNew, '100.64.0.5'),
              HButton(l.addressAdd, hit: true),
            ], title: l.addressesTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Windows’ta Tailscale ağının türünü {{Özel}} yapın. Ortak kalırsa bağlantı engellenir.',
            'In Windows set the Tailscale network type to {{Private}}. The connection is blocked if it stays public.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t('Ortak ağ', 'Public network')),
              HRow(t('Özel ağ', 'Private network'), selected: true, hit: true),
            ], title: t('Ağ profili türü', 'Network profile type')),
          ),
        ),
      ],
      note: t(
        'Modemden port açmayın. Uygulama yalnız ev ağında ve VPN’de kullanılmak için tasarlandı.',
        'Don’t open a port on your router. The app is made for home networks and VPNs only.',
      ),
      related: ['second-address', 'unreachable', 'bluetooth'],
    ),
    HelpTopic(
      id: 'bluetooth',
      title: t(
        'Wi-Fi yokken Bluetooth’la bağlanmak',
        'Connecting over Bluetooth without Wi-Fi',
      ),
      intro: t(
        'Telefon bilgisayara Wi-Fi’den ulaşamayınca kendiliğinden Bluetooth’a geçer. Ekran ve dosyalar Wi-Fi ister.',
        'When the phone can’t reach the computer over Wi-Fi, it switches to Bluetooth by itself. Screen and files need Wi-Fi.',
      ),
      words: t('kablosuz internet yok', 'wireless offline'),
      steps: [
        HelpStep.pc(
          t(
            'Windows’un {{Bluetooth ve cihazlar}} ayarında telefonunuzu bir kez ekleyin.',
            'Add your phone once in Windows under {{Bluetooth & devices}}.',
          ),
          t.onPc(
            HelpScreen([
              const HRow('Bluetooth', on: true),
              HButton(t('Cihaz ekle', 'Add device'), hit: true),
              HRow(t.phoneName, icon: Icons.smartphone),
            ], title: t('Bluetooth ve cihazlar', 'Bluetooth & devices')),
          ),
        ),
        HelpStep.pc(
          t(
            'Ayarlar’ın **${l.settingsAccessPc}** bölümünde **${l.allowBluetooth}** açık olsun.',
            'Keep **${l.allowBluetooth}** on under **${l.settingsAccessPc}** in Settings.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.allowBluetooth, on: true, hit: true),
            ], title: l.settingsAccessPc),
          ),
        ),
        HelpStep.phone(
          t(
            'Bilgisayarı açın. Adının altında **${l.presenceBluetoothConnected}** yazar.',
            'Open the computer. It says **${l.presenceBluetoothConnected}** under its name.',
          ),
          HelpScene(
            const HelpScreen.desk(),
            HelpScreen([
              HRow(t.pcName, icon: Icons.computer),
              HText.muted(l.presenceBluetoothConnected),
            ], title: l.devicesTitle),
            link: HelpLink.dots,
          ),
        ),
      ],
      note: t(
        'Wi-Fi geri gelince uygulama bir dakika içinde ona döner.',
        'When Wi-Fi is back, the app returns to it within a minute.',
      ),
      related: ['link-path', 'outside', 'unreachable'],
    ),
    HelpTopic(
      id: 'link-path',
      title: t('Bağlantı yolunu seçmek', 'Choosing the connection path'),
      intro: t(
        'Uygulama yolu kendi seçer. İsterseniz Wi-Fi’de ya da Bluetooth’ta kalmasını sağlarsınız.',
        'The app picks the path itself. You can also keep it on Wi-Fi or Bluetooth.',
      ),
      words: t('wifi bluetooth otomatik', 'wifi bluetooth automatic'),
      steps: [
        HelpStep.phone(
          t(
            'Bilgisayarı açın ve üstteki Wi-Fi ya da Bluetooth simgesine dokunun.',
            'Open the computer and tap the Wi-Fi or Bluetooth icon at the top.',
          ),
          t.onPhone(
            HelpScreen([
              const HPair(
                HIcon(Icons.computer, size: 26),
                HIcon(Icons.wifi, size: 26, hit: true),
              ),
              HButton(l.panelScreenTab),
            ], title: t.pcName),
          ),
        ),
        HelpStep.phone(
          t(
            'Listeden yolu seçin. **${l.linkAuto}** çoğu zaman en iyisidir.',
            'Choose a path from the list. **${l.linkAuto}** is usually best.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.linkAuto, selected: true, hit: true),
              const HRow('Wi-Fi'),
              HRow(l.linkBluetooth),
            ], title: l.linkTitle),
          ),
        ),
      ],
      note: t(
        'Seçtiğiniz yol koparsa uygulama **${l.linkAuto}** seçeneğine döner.',
        'If the path you chose drops, the app goes back to **${l.linkAuto}**.',
      ),
      related: ['bluetooth', 'unreachable'],
    ),
    HelpTopic(
      id: 'switch-device',
      title: t('Başka cihaza geçmek', 'Switching to another device'),
      intro: t(
        'Açık olan cihazdan çıkmadan öbürüne geçebilirsiniz.',
        'You can switch without leaving the device you’re on.',
      ),
      words: t('değiştir menü', 'change menu'),
      steps: [
        HelpStep.phone(
          t(
            'Alttaki büyük orta tuşa dokunun.',
            'Tap the large middle button at the bottom.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.panelScreenTab),
              const HFill(),
              const HIcon(Icons.menu, size: 28, hit: true),
            ], title: t.pcName),
          ),
        ),
        HelpStep.phone(
          t(
            'Üstten cihazı seçin. Altındaki işlevler o cihaza geçer.',
            'Choose the device at the top. The features below switch to it.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t.pcName, icon: Icons.computer),
              HRow(t.otherPc, icon: Icons.computer, selected: true, hit: true),
              HRow(l.panelScreenTab),
              HRow(l.panelFilesTab),
            ], title: l.menuTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Bilgisayarda soldaki menüden cihazın adına tıklayın.',
            'On the computer click the device’s name in the menu on the left.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.otherPc, icon: Icons.computer),
              HRow(t.phoneName, icon: Icons.smartphone, hit: true),
            ], title: l.devicesTitle),
          ),
        ),
      ],
      related: ['rename-device', 'add-pc'],
    ),
    HelpTopic(
      id: 'rename-device',
      title: t('Cihazın adını değiştirmek', 'Renaming a device'),
      intro: t(
        'Verdiğiniz ad yalnız bu cihazdaki listede görünür.',
        'The name you give is only shown in the list on this device.',
      ),
      words: t('isim ad', 'name'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde cihazı seçin.',
            'In Settings open **${l.devicesTitle}** and choose the device.',
          ),
          HelpScene(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone, hit: true),
            ], title: l.devicesTitle),
            HelpScreen([
              HRow(t.pcName, icon: Icons.computer, hit: true),
            ], title: l.devicesTitle),
          ),
        ),
        HelpStep.both(
          t(
            '**${l.displayNameTitle}** alanına yeni adı yazın.',
            'Type the new name in **${l.displayNameTitle}**.',
          ),
          HelpScene(
            HelpScreen([
              HField(
                l.displayNameTitle,
                t('Yeni telefon', 'New phone'),
                hit: true,
              ),
            ], title: t.phoneName),
            HelpScreen([
              HField(l.displayNameTitle, t('Salon', 'Living room'), hit: true),
            ], title: t.pcName),
          ),
        ),
      ],
      note: t(
        'Bu cihazın başkalarında görünen adını Ayarlar’ın **${l.settingsApp}** bölümünden değiştirirsiniz.',
        'To change the name others see for this device, open **${l.settingsApp}** in Settings.',
      ),
      related: ['switch-device', 'second-address'],
      go: const HelpGo.settings(SettingsSection.devices),
    ),
    HelpTopic(
      id: 'second-address',
      title: t(
        'Cihaza ikinci adres eklemek',
        'Adding a second address to a device',
      ),
      intro: t(
        'Ev ve VPN adresini birlikte kaydedersiniz. Uygulama hangisi açılırsa ondan bağlanır.',
        'Save both the home and the VPN address. The app connects through whichever works.',
      ),
      words: t('ip vpn tailscale', 'ip vpn tailscale'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde cihazı seçip **${l.addressesTitle}**’i açın.',
            'In Settings open **${l.devicesTitle}**, choose the device and open **${l.addressesTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HField(l.displayNameTitle, t.pcName),
              HRow(l.addressesTitle, hit: true),
            ], title: t.pcName),
          ),
          tag: t('Yöneten cihazda', 'On the controlling device'),
        ),
        HelpStep.both(
          t(
            '**${l.addressNew}** satırından adresi ekleyin.',
            'Add the address from **${l.addressNew}**.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow('192.168.1.20'),
              HField(l.addressNew, '100.64.0.5'),
              HButton(l.addressAdd, hit: true),
            ], title: l.addressesTitle),
          ),
          tag: t('Yöneten cihazda', 'On the controlling device'),
        ),
      ],
      related: ['outside', 'add-by-address'],
      go: const HelpGo.settings(SettingsSection.devices),
    ),
    HelpTopic(
      id: 'guest',
      title: t('Misafire ekranı izletmek', 'Letting a guest watch your screen'),
      intro: t(
        'Misafir yalnız ekranı görür, hiçbir şeye dokunamaz. Süre dolunca bağlantı kapanır.',
        'A guest only sees the screen and can’t touch anything. The connection closes when time is up.',
      ),
      words: t('göster paylaş izle süreli', 'show share watch timed'),
      steps: [
        HelpStep.both(
          t(
            'Ayarlar’da **${l.thisDeviceTitle}** sayfasını açıp **${l.guestCreate}**’na basın.',
            'Open **${l.thisDeviceTitle}** in Settings and press **${l.guestCreate}**.',
          ),
          t.onPc(
            HelpScreen([
              HButton(l.pairNewDevice),
              HButton(l.guestCreate, soft: true, hit: true),
            ], title: l.thisDeviceTitle),
          ),
          tag: t('Ekranı görünecek cihazda', 'On the device to show'),
        ),
        HelpStep.both(
          t(
            'Ne kadar izleyeceğini seçin ve çıkan kodu misafire verin.',
            'Choose how long they can watch and give the guest the code.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t('15 dakika', '15 minutes')),
              HRow(t('1 saat', '1 hour'), selected: true, hit: true),
              HRow(t('24 saat', '24 hours')),
            ], title: l.guestPickTitle),
          ),
          tag: t('Ekranı görünecek cihazda', 'On the device to show'),
        ),
        HelpStep.both(
          t(
            'Misafir kendi uygulamasında **${l.addDevice}** sayfasını açıp kodu girer. Süre o bağlanınca başlar.',
            'The guest opens **${l.addDevice}** in their own app and enters the code. Time starts when they connect.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.scanQr),
              HField(l.codeLabel, '418 203', hit: true),
            ], title: l.addDevice),
            pc: t.codeScreen,
          ),
          tag: t('Misafirin cihazında', 'On the guest’s device'),
        ),
      ],
      note: t(
        'Ekranda ne varsa misafir onu görür. Erken bitirmek için erişim ayarlarından **${l.revokeAccess}**’e basın.',
        'The guest sees everything on the screen. To end early, press **${l.revokeAccess}** in the access settings.',
      ),
      related: ['revoke', 'add-pc'],
      go: const HelpGo.settings(SettingsSection.thisDevice),
    ),
    HelpTopic(
      id: 'revoke',
      title: t('Bir cihazın erişimini kaldırmak', 'Removing a device’s access'),
      intro: t(
        'Kaldırdığınız cihaz artık bağlanamaz. Yeniden bağlanması için eşleştirmeniz gerekir.',
        'The device can’t connect any more. You’d have to pair it again.',
      ),
      words: t(
        'sil iptal kumanda eşleşme kaldır',
        'delete revoke controller unpair',
      ),
      steps: [
        HelpStep.both(
          t(
            'Yönetilen cihazda Ayarlar’ı açın ve erişim bölümüne girin.',
            'On the controlled device open Settings and go to the access section.',
          ),
          HelpScene(
            t.settings(l.settingsAccessPc, before: [l.devicesTitle]),
            t.settings(l.settingsAccessPhone, before: [l.devicesTitle]),
          ),
          tag: t('Yönetilen cihazda', 'On the controlled device'),
        ),
        HelpStep.both(
          t(
            '**${l.pairedControllers}** listesinde cihazın yanındaki **${l.revokeAccess}**’e basın.',
            'In **${l.pairedControllers}** press **${l.revokeAccess}** next to the device.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone),
              HButton(l.revokeAccess, soft: true, hit: true),
            ], title: l.pairedControllers),
          ),
          tag: t('Yönetilen cihazda', 'On the controlled device'),
        ),
      ],
      note: t(
        'Bir cihazı yalnız kendi listenizden çıkarmak için Ayarlar’da **${l.devicesTitle}** bölümünden **${l.removeDevice}**’ı seçin.',
        'To only remove a device from your own list, open **${l.devicesTitle}** in Settings and choose **${l.removeDevice}**.',
      ),
      related: ['not-recognized', 'guest'],
      go: const HelpGo.settings(SettingsSection.access),
    ),
  ];
}
