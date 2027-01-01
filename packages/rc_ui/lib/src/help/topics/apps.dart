import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> appsTopics(HelpText t) {
  final l = t.l;
  final browser = t('Tarayıcı', 'Browser');
  final music = t('Müzik', 'Music');
  final document = t('Belge', 'Document');
  final shopping = t('Alışveriş listesi', 'Shopping list');
  final meet = t('Saat üçte buluşalım', 'Let’s meet at three');
  final copy = t('Kopyala', 'Copy');
  final paste = t('Yapıştır', 'Paste');
  return [
    HelpTopic(
      id: 'open-app',
      title: t('Bilgisayarda uygulama açmak', 'Opening an app on the computer'),
      intro: t(
        'Bilgisayardaki uygulamalar ve oyunlar telefondan açılır.',
        'Open the computer’s apps and games from the phone.',
      ),
      words: t(
        'program başlat çalıştır steam epic oyun',
        'program start run steam epic game',
      ),
      steps: [
        t.openOnPhone(l.sectionApps, before: [l.sectionInput]),
        HelpStep.phone(
          t(
            'Uygulamaya dokunun. Uzun listede üstteki arama kutusunu kullanın.',
            'Tap the app. In a long list, use the search box at the top.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.music_note, size: 40),
              HText(music, center: true),
            ], centered: true),
            HelpScreen([
              HRow(browser, icon: Icons.public),
              HRow(music, icon: Icons.music_note, hit: true),
              HRow(document, icon: Icons.description_outlined),
            ], title: l.allAppsHeader),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Yeni kurduğunuz uygulama görünmüyorsa **${l.refresh}** düğmesine dokunun.',
        'If an app you just installed isn’t listed, tap **${l.refresh}**.',
      ),
      related: ['switch-window', 'pin-app', 'shortcuts'],
      go: const HelpGo.device(DeviceSection.apps),
    ),
    HelpTopic(
      id: 'switch-window',
      title: t(
        'Açık uygulamaya geçmek ve kapatmak',
        'Switching to an open app or closing it',
      ),
      intro: t(
        'Bilgisayarda açık olan pencereler listenin başında durur.',
        'Windows that are open on the computer are at the top of the list.',
      ),
      words: t('pencere öne getir kapat', 'window bring front close'),
      steps: [
        HelpStep.both(
          t(
            '**${l.sectionApps}** bölümünde **${l.openWindowsHeader}** başlığının altındaki pencereyi seçin. Bilgisayarda öne gelir.',
            'In **${l.sectionApps}** choose a window under **${l.openWindowsHeader}**. It comes to the front on the computer.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(browser, icon: Icons.public, hit: true),
              HRow(document, icon: Icons.description_outlined),
            ], title: l.openWindowsHeader),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Kapatmak için yanındaki çarpıya basın.',
            'To close it, press the cross next to it.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(browser, icon: Icons.public),
              HRow(document, icon: Icons.close, hit: true),
            ], title: l.openWindowsHeader),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Kaydedilmemiş bir iş varsa pencere kapanmaz ve soru bilgisayarda bekler.',
        'If something isn’t saved, the window stays open and the question waits on the computer.',
      ),
      related: ['open-app', 'switch-app-in-screen', 'processes'],
      go: const HelpGo.device(DeviceSection.apps),
    ),
    HelpTopic(
      id: 'pin-app',
      title: t('Uygulama sabitlemek', 'Pinning an app'),
      intro: t(
        'Sık açtığınız uygulamalar ayrı bir başlıkta toplanır.',
        'Apps you open often are grouped under their own heading.',
      ),
      words: t('yıldız favori sabitle', 'star favorite pin'),
      steps: [
        HelpStep.both(
          t(
            '**${l.sectionApps}** bölümünde uygulamanın yanındaki yıldıza basın.',
            'In **${l.sectionApps}** press the star next to the app.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(browser, icon: Icons.star_border),
              HRow(music, icon: Icons.star, hit: true),
            ], title: l.allAppsHeader),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Uygulama **${l.pinnedAppsHeader}** başlığının altına gelir.',
            'The app moves under **${l.pinnedAppsHeader}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(music, icon: Icons.star, selected: true),
            ], title: l.pinnedAppsHeader),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Her bilgisayar için en çok 24 uygulama sabitleyebilirsiniz.',
        'You can pin up to 24 apps for each computer.',
      ),
      related: ['open-app', 'shortcuts'],
      go: const HelpGo.device(DeviceSection.apps),
    ),
    HelpTopic(
      id: 'processes',
      title: t('Çalışan işlemleri görmek', 'Seeing running processes'),
      intro: t(
        'Bilgisayarı neyin yavaşlattığını görür, takılan programı kapatırsınız.',
        'See what slows the computer down and end a program that’s stuck.',
      ),
      words: t(
        'görev yöneticisi işlemci bellek dondu sonlandır',
        'task manager cpu memory frozen end kill',
      ),
      steps: [
        HelpStep.both(
          t(
            '**${l.sectionApps}** bölümünde **${l.panelProcessesTab}** sekmesine geçin.',
            'In **${l.sectionApps}** go to the **${l.panelProcessesTab}** tab.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.sectionApps, soft: true),
              HButton(l.panelProcessesTab, hit: true),
            ], title: t.pcName),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Programın yanındaki çarpıya basıp **${l.killProcess}** ile onaylayın.',
            'Press the cross next to the program and confirm with **${l.killProcess}**.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow('video.exe', icon: Icons.close, selected: true),
              HText.muted(l.confirmKillBody),
              HButton(l.killProcess, hit: true),
            ], title: l.panelProcessesTab),
          ),
          tag: t.controlling,
        ),
      ],
      related: ['watch-process', 'switch-window'],
      go: const HelpGo.device(DeviceSection.apps),
    ),
    HelpTopic(
      id: 'watch-process',
      title: t('Bir iş bitince haber almak', 'Being told when a task ends'),
      intro: t(
        'Uzun süren bir program kapanınca telefona bildirim gelir.',
        'Get a notification on the phone when a long-running program closes.',
      ),
      words: t('zil bildirim bitti izle', 'bell notification done watch'),
      steps: [
        HelpStep.phone(
          t(
            '**${l.sectionApps}** bölümünde **${l.panelProcessesTab}** sekmesini açın ve programı bulun.',
            'In **${l.sectionApps}** open the **${l.panelProcessesTab}** tab and find the program.',
          ),
          t.onPhone(
            HelpScreen([
              HField(l.searchProcesses, 'video', hit: true),
              const HRow('video.exe'),
            ], title: l.panelProcessesTab),
          ),
        ),
        HelpStep.phone(
          t(
            'Yanındaki zile dokunun. Program kapanınca haber gelir.',
            'Tap the bell next to it. You’re told when the program closes.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow(
                'video.exe',
                icon: Icons.notifications_active_outlined,
                hit: true,
              ),
              HText.muted(l.processWatch),
            ], title: l.panelProcessesTab),
          ),
        ),
      ],
      related: ['processes', 'pc-alerts'],
      go: const HelpGo.device(DeviceSection.apps, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'shortcuts',
      title: t('Kısayol eklemek', 'Adding a shortcut'),
      intro: t(
        'Uygulama, tuş ya da ses düğmesi ekler ve tek dokunuşla kullanırsınız.',
        'Add a button for an app, keys or sound and use it with one tap.',
      ),
      words: t('düğme tuş kombinasyonu makro', 'button key combination macro'),
      steps: [
        HelpStep.both(
          t(
            '**${l.sectionShortcuts}** bölümünde **${l.shortcutEdit}**, sonra **${l.shortcutAdd}** düğmesine basın.',
            'In **${l.sectionShortcuts}** press **${l.shortcutEdit}**, then **${l.shortcutAdd}**.',
          ),
          t.onPhone(
            HelpScreen([
              HTiles([
                (Icons.lock_outline, l.actionLock),
                (Icons.skip_next, l.mediaNext),
              ]),
              HButton(l.shortcutAdd, hit: true),
            ], title: l.sectionShortcuts),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Türünü seçin. **${l.shortcutKindKeys}** ile Ctrl+C gibi bir tuş birleşimi ekleyebilirsiniz.',
            'Choose the type. With **${l.shortcutKindKeys}** you can add a combination such as Ctrl+C.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.shortcutKindAction),
              HRow(l.shortcutKindApp),
              HRow(l.shortcutKindKeys, selected: true, hit: true),
            ], title: l.shortcutAdd),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Bitince **${l.shortcutDone}** düğmesine basın.',
            'Press **${l.shortcutDone}** when you’re finished.',
          ),
          t.onPhone(
            HelpScreen([
              HTiles([
                (Icons.lock_outline, l.actionLock),
                (Icons.keyboard, 'Ctrl+C'),
              ]),
              HButton(l.shortcutDone, hit: true),
            ], title: l.sectionShortcuts),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Düğmeler çoğalırsa **${l.shortcutPageAdd}** ile yeni bir sayfa açın.',
        'If you have many buttons, add a page with **${l.shortcutPageAdd}**.',
      ),
      related: ['quick-keys', 'home-widget', 'pin-app'],
      go: const HelpGo.device(DeviceSection.shortcuts),
    ),
    HelpTopic(
      id: 'quick-keys',
      title: t(
        'Ana sayfadaki tuşları seçmek',
        'Choosing the keys on the home page',
      ),
      intro: t(
        'Cihazı açınca karşınıza çıkan tuşları ve sayısını siz belirlersiniz.',
        'You decide which keys you see when you open a device, and how many.',
      ),
      words: t('hızlı tuşlar sırala düzenle', 'quick keys order arrange'),
      steps: [
        HelpStep.phone(
          t(
            'Cihazın sayfasında **${l.quickKeys}** yazısının yanındaki **${l.quickKeysEdit}** düğmesine dokunun.',
            'On the device’s page tap **${l.quickKeysEdit}** next to **${l.quickKeys}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.quickKeysEdit, soft: true, hit: true),
              HRow(l.sectionApps, icon: Icons.apps),
              HRow(l.panelFilesTab, icon: Icons.folder_outlined),
            ], title: l.quickKeys),
          ),
        ),
        HelpStep.phone(
          t(
            'Artıyla ekleyin, oklarla sırayı değiştirin.',
            'Add with the plus and change the order with the arrows.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.panelFilesTab, icon: Icons.swap_vert),
              HRow(l.sectionApps, icon: Icons.swap_vert),
              HRow(l.sectionMessages, icon: Icons.add, hit: true),
            ], title: l.quickKeysHome),
          ),
        ),
      ],
      related: ['shortcuts', 'home-widget'],
    ),
    HelpTopic(
      id: 'voice',
      title: t('Sesli komut vermek', 'Giving a voice command'),
      intro: t(
        'Mikrofona dokunup ne yapılacağını söylersiniz.',
        'Tap the microphone and say what to do.',
      ),
      words: t(
        'mikrofon konuş söyle asistan',
        'microphone speak say assistant',
      ),
      steps: [
        HelpStep.phone(
          t(
            '**${l.devicesTitle}** sayfasının üstündeki mikrofona dokunun.',
            'Tap the microphone at the top of the **${l.devicesTitle}** page.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.mic_none, size: 22, hit: true),
              HRow(t.pcName, icon: Icons.computer),
            ], title: l.devicesTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '“Bilgisayarı kilitle” ya da “Sesi yüzde 30 yap” deyin.',
            'Say “Lock the computer” or “Set the volume to 30 percent”.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.lock_outline, size: 48),
              HText(l.voiceLocked, center: true),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.mic, size: 40),
              HText(
                t('“Bilgisayarı kilitle”', '“Lock the computer”'),
                center: true,
              ),
            ], title: l.voiceTitle),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Birden çok bilgisayarınız varsa adını da söyleyin. Kapatmadan önce size sorulur.',
        'If you have several computers, say the name too. You’re asked before a shutdown.',
      ),
      related: ['shortcuts', 'shutdown', 'find-phone'],
    ),
    HelpTopic(
      id: 'home-widget',
      title: t(
        'Telefonun ana ekranına düğme koymak',
        'Adding buttons to the phone’s home screen',
      ),
      intro: t(
        'Uygulamayı açmadan bilgisayarı kilitler ya da sesini kapatırsınız.',
        'Lock the computer or mute it without opening the app.',
      ),
      words: t(
        'widget hızlı ayarlar panel kutucuk',
        'widget quick settings panel tile',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçip **${l.homeControlsUse}** anahtarını açın.',
            'In Settings under **${l.devicesTitle}** choose the computer and turn on **${l.homeControlsUse}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.homeControlsUse, on: true, hit: true),
            ], title: t.pcName),
          ),
        ),
        HelpStep.phone(
          t(
            'Ana ekranda boş bir yere basılı tutun. {{Widget’lar}} listesinden {{Bilgisayar kısayolları}} seçeneğini ekleyin.',
            'Press and hold an empty spot on the home screen. Add {{Computer shortcuts}} from the {{Widgets}} list.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(
                t('Bilgisayar kısayolları', 'Computer shortcuts'),
                icon: Icons.widgets_outlined,
                hit: true,
              ),
            ], title: t('Widget’lar', 'Widgets')),
          ),
        ),
        HelpStep.phone(
          t(
            'Yukarıdan açılan panele de düğme koyabilirsiniz. Paneli düzenleyip {{PC’yi kilitle}} düğmesini ekleyin.',
            'You can also add buttons to the panel at the top. Edit the panel and add {{Lock PC}}.',
          ),
          t.onPhone(
            HelpScreen([
              const HRow('Wi-Fi', icon: Icons.wifi),
              HRow(
                t('PC’yi kilitle', 'Lock PC'),
                icon: Icons.lock_outline,
                hit: true,
              ),
              HRow(t('PC sesi', 'PC sound'), icon: Icons.volume_off),
            ], title: l.gaQuickSettings),
          ),
        ),
      ],
      related: ['shortcuts', 'quick-keys', 'lock-sleep'],
      go: const HelpGo.settings(SettingsSection.devices, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'copy-text',
      title: t(
        'Metin kopyalayıp öbür cihazda yapıştırmak',
        'Copying text and pasting it on the other device',
      ),
      intro: t(
        'Bir cihazda kopyaladığınız metin öbüründe de yapıştırılır.',
        'Text you copy on one device can be pasted on the other.',
      ),
      words: t('pano yapıştır bağlantı adres', 'clipboard paste link address'),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarda metni kopyalayın, telefonda yapıştırın.',
            'Copy the text on the computer and paste it on the phone.',
          ),
          HelpScene(
            HelpScreen([
              HText(meet),
              HButton(copy, hit: true),
            ], title: document),
            HelpScreen([
              HText(meet),
              HButton(paste, hit: true),
            ], title: t('Not', 'Note')),
            link: HelpLink.toRight,
          ),
        ),
        HelpStep.phone(
          t(
            'Telefonda kopyaladığınız metin, bu uygulamayı açınca bilgisayara gider.',
            'Text you copy on the phone goes to the computer when you open this app.',
          ),
          HelpScene(
            HelpScreen([HText(shopping)], title: document),
            HelpScreen([
              HText.muted(shopping, center: true),
              HButton(l.appTitle, hit: true),
            ], centered: true),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Kopyaladığınız parolalar da gidebilir. Kapatmak için cihazın sayfasındaki **${l.clipboardTitle}** kutusuna bakın.',
        'Passwords you copy may be sent too. To turn this off, see the **${l.clipboardTitle}** box on the device’s page.',
      ),
      related: ['copy-image', 'type-from-phone'],
      go: const HelpGo.device(DeviceSection.overview),
    ),
    HelpTopic(
      id: 'copy-image',
      title: t('Görsel kopyalamak', 'Copying an image'),
      intro: t(
        'Bilgisayarda kopyaladığınız görsel ya da ekran alıntısı telefonda yapıştırılır.',
        'Paste an image or screenshot you copied on the computer on your phone.',
      ),
      words: t('ekran alıntısı resim pano', 'screenshot picture clipboard'),
      steps: [
        HelpStep.phone(
          t(
            'Bilgisayarın sayfasında **${l.clipboardTitle}** kutusundaki görsel anahtarını açın.',
            'On the computer’s page, turn on the image switch in the **${l.clipboardTitle}** box.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.clipboardImagesBoth, on: true, hit: true),
            ], title: l.clipboardTitle),
          ),
        ),
        HelpStep.both(
          t(
            'Bilgisayarda görseli kopyalayın ve telefonda yapıştırın.',
            'Copy the image on the computer and paste it on the phone.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.image_outlined, size: 40),
              HButton(copy, hit: true),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.image_outlined, size: 40),
              HButton(paste, hit: true),
            ], centered: true),
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Telefondaki uygulama kapalıyken de gelsin isterseniz aynı anahtarı bilgisayarda, telefonunuzun sayfasında açın.',
        'To get images while the phone app is closed, turn on the same switch on the computer, on your phone’s page.',
      ),
      related: ['copy-text', 'send-file'],
      go: const HelpGo.device(DeviceSection.overview),
    ),
    HelpTopic(
      id: 'automations',
      title: t(
        'Kendiliğinden çalışan kural eklemek',
        'Adding a rule that runs by itself',
      ),
      intro: t(
        'Örneğin telefonunuz evden çıkınca bilgisayar kilitlenir.',
        'For example, the computer locks when your phone leaves home.',
      ),
      words: t(
        'otomasyon otomatik zamanla saat pil',
        'automation automatic schedule time battery',
      ),
      steps: [
        t.accessOnPc(),
        HelpStep.pc(
          t(
            '**${l.automations}** altında **${l.automationAdd}** düğmesine basın.',
            'Under **${l.automations}** press **${l.automationAdd}**.',
          ),
          t.onPc(
            HelpScreen([
              HButton(l.automationAdd, hit: true),
              HRow(l.automationHistory),
            ], title: l.automations),
          ),
        ),
        HelpStep.pc(
          t(
            'Ne zaman çalışacağını ve ne yapacağını seçip **${l.automationAdd}** düğmesine basın.',
            'Choose when it runs and what it does, then press **${l.automationAdd}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.automationWhenLeft, selected: true),
              HRow(l.automationLock, selected: true),
              HButton(l.automationAdd, hit: true),
            ], title: l.automationNew),
          ),
        ),
      ],
      note: t(
        'Telefon bilgisayara evdeki Wi-Fi’dan bir kez bağlanmış olmalı. Wi-Fi’ı kapatmak da evden çıkmak sayılır.',
        'The phone must have connected on your home Wi-Fi once. Turning off its Wi-Fi also counts as leaving.',
      ),
      related: ['pc-alerts', 'lock-sleep', 'shutdown'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
    HelpTopic(
      id: 'pc-alerts',
      title: t('Disk ve pil uyarısı almak', 'Getting disk and battery alerts'),
      intro: t(
        'Bilgisayarda yer azalınca ya da pil bitmeye yaklaşınca telefona haber gelir.',
        'Your phone tells you when the computer is low on space or battery.',
      ),
      words: t('bildirim haber dolu şarj', 'notification full charge'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçin.',
            'In Settings under **${l.devicesTitle}** choose the computer.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t.pcName, icon: Icons.computer, hit: true),
            ], title: l.devicesTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.pcAlertsTitle}** altından istediklerinizi açın.',
            'Turn on the ones you want under **${l.pcAlertsTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.pcAlertDisk, on: true, hit: true),
              HRow(l.pcAlertBattery, on: true),
            ], title: l.pcAlertsTitle),
          ),
        ),
      ],
      note: t(
        'Uyarılar uygulama kapalıyken de gelir.',
        'Alerts arrive even when the app is closed.',
      ),
      related: ['watch-process', 'automations'],
      go: const HelpGo.settings(SettingsSection.devices, only: HelpAt.phone),
    ),
  ];
}
