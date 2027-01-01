import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> inputTopics(HelpText t) {
  final l = t.l;
  HelpScreen input(List<HelpItem> items) =>
      HelpScreen(items, title: l.sectionInput);
  return [
    HelpTopic(
      id: 'phone-mouse',
      title: t('Telefonu fare yapmak', 'Using the phone as a mouse'),
      intro: t(
        'Telefonun ekranı dizüstü bilgisayarın dokunmatik yüzeyi gibi çalışır.',
        'The phone’s screen works like a laptop touchpad.',
      ),
      words: t(
        'touchpad dokunmatik sağ tık kaydır imleç',
        'touchpad right click scroll pointer',
      ),
      steps: [
        t.openOnPhone(l.sectionInput, after: [l.sectionApps]),
        HelpStep.phone(
          t(
            'Parmağınızı sürükleyin, imleç oynar. Dokunmak sol tıktır.',
            'Drag your finger to move the pointer. A tap is a left click.',
          ),
          HelpScene(
            const HelpScreen.desk(cursor: Offset(.55, .45)),
            input(const [HFill(), HIcon(Icons.touch_app, size: 40), HFill()]),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.phone(
          t(
            'İki parmakla dokunmak sağ tıktır. İki parmakla sürüklemek sayfayı kaydırır.',
            'A two-finger tap is a right click. Dragging two fingers scrolls the page.',
          ),
          HelpScene(
            const HelpScreen.desk(cursor: Offset(.55, .45)),
            input(const [
              HFill(),
              HPair(
                HIcon(Icons.touch_app, size: 30),
                HIcon(Icons.touch_app, size: 30),
              ),
              HIcon(Icons.swap_vert, size: 24),
              HFill(),
            ]),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.phone(
          t(
            'Bir şeyi taşımak için dokunun, hemen yeniden basıp sürükleyin.',
            'To move something, tap, then press again right away and drag.',
          ),
          HelpScene(
            const HelpScreen.desk(cursor: Offset(.75, .6)),
            input(const [HFill(), HIcon(Icons.open_with, size: 40), HFill()]),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Kilit ekranında ve yönetici pencerelerinde çalışmaz. Oralarda telefonu Bluetooth’tan bağlayın.',
        'It doesn’t work on the lock screen or in admin windows. Connect the phone over Bluetooth there.',
      ),
      related: ['type-from-phone', 'bluetooth-keyboard', 'open-pc-screen'],
      go: const HelpGo.device(DeviceSection.input, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'type-from-phone',
      title: t(
        'Telefondan bilgisayara yazı yazmak',
        'Typing on the computer from the phone',
      ),
      intro: t(
        'Telefonda yazdıklarınız bilgisayarda açık olan yere gider.',
        'What you type on the phone goes to whatever is open on the computer.',
      ),
      words: t(
        'klavye tuş metin ctrl alt win',
        'keyboard keys text ctrl alt win',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Yazının gideceği yere tıklayın.',
            'Click where the text should go.',
          ),
          t.onPc(const HelpScreen.desk(cursor: Offset(.3, .35))),
        ),
        HelpStep.phone(
          t(
            '**${l.sectionInput}** bölümünde **${l.btKeyboard}** sekmesine geçin.',
            'In **${l.sectionInput}** go to the **${l.btKeyboard}** tab.',
          ),
          t.onPhone(
            input([
              HButton(l.btMouse, soft: true),
              HButton(l.btKeyboard, hit: true),
            ]),
          ),
        ),
        HelpStep.phone(
          t(
            'Yazın. Harfler hemen bilgisayara gider, telefonda görünmez.',
            'Type. Letters go straight to the computer and aren’t shown on the phone.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Merhaba', 'Hello')),
            ], title: t('Belge', 'Document')),
            input([
              HField(l.btTypeLabel, '', hit: true),
              const HPair(
                HButton('Ctrl', soft: true),
                HButton('Alt', soft: true),
              ),
            ]),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Ctrl, Alt, Shift ve Win tuşlarına bir kez dokunursanız sonraki tuşta çalışır. Çift dokunmak kilitler.',
        'Tap Ctrl, Alt, Shift or Win once to use it with the next key. Double tap to lock it.',
      ),
      related: ['phone-mouse', 'bluetooth-keyboard'],
      go: const HelpGo.device(DeviceSection.input, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'bluetooth-keyboard',
      title: t(
        'Telefonu Bluetooth klavye olarak eklemek',
        'Adding the phone as a Bluetooth keyboard',
      ),
      intro: t(
        'Bilgisayara hiçbir şey kurmadan fare, klavye ve oyun kolu olur. Kilit ekranında da çalışır.',
        'It becomes a mouse, keyboard and gamepad with nothing to install. It works on the lock screen too.',
      ),
      words: t(
        'kurulumsuz eşle görünür kablosuz klavye',
        'no install pair visible wireless keyboard',
      ),
      steps: [
        HelpStep.phone(
          t(
            '**${l.addDevice}** sayfasında **${l.btAddEntry}** satırına dokunun.',
            'On the **${l.addDevice}** page tap **${l.btAddEntry}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.scanQr),
              HRow(l.btAddEntry, hit: true),
            ], title: l.addDevice),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.btDiscoverable}** düğmesine dokunun ve eşleme bitene kadar bu sayfada kalın.',
            'Tap **${l.btDiscoverable}** and stay on this page until pairing is done.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.bluetooth),
              HButton(l.btDiscoverable, hit: true),
            ], title: l.btAdd),
          ),
        ),
        HelpStep.pc(
          t(
            'Windows’un {{Bluetooth ve cihazlar}} ayarında {{Cihaz ekle}} deyip telefonunuzu seçin.',
            'In Windows under {{Bluetooth & devices}} choose {{Add device}} and pick your phone.',
          ),
          t.onPc(
            HelpScreen([
              HButton(t('Cihaz ekle', 'Add device')),
              HRow(t.phoneName, icon: Icons.smartphone, hit: true),
            ], title: t('Bluetooth ve cihazlar', 'Bluetooth & devices')),
          ),
        ),
        HelpStep.both(
          t(
            'İki ekrandaki kod aynıysa ikisinde de onaylayın. Telefon sorarsa **${l.btPendingYes}** deyin.',
            'If the code is the same on both screens, confirm on both. If the phone asks, choose **${l.btPendingYes}**.',
          ),
          HelpScene(
            HelpScreen([
              const HText.big('482 916'),
              HButton(t('Bağlan', 'Connect'), hit: true),
            ], centered: true),
            HelpScreen([
              const HText.big('482 916'),
              HButton(t('Eşle', 'Pair'), hit: true),
            ], centered: true),
            link: HelpLink.dots,
          ),
        ),
      ],
      note: t(
        'Yanlış harf çıkıyorsa Klavye sekmesindeki düzen Windows’takiyle aynı değildir.',
        'If you get the wrong letters, the layout on the Keyboard tab doesn’t match Windows.',
      ),
      related: ['phone-mouse', 'type-from-phone', 'bluetooth'],
      go: const HelpGo.addDevice(),
    ),
    HelpTopic(
      id: 'pad-driver',
      title: t('Oyun kolu sürücüsünü kurmak', 'Installing the gamepad driver'),
      intro: t(
        'Telefonu oyun kolu yapmak için bilgisayara bir kez sürücü kurulur.',
        'To use the phone as a gamepad, a driver is installed on the computer once.',
      ),
      words: t('usbip viiper xbox sürücü', 'usbip viiper xbox driver'),
      steps: [
        t.accessOnPc(),
        HelpStep.pc(
          t(
            '**${l.padSetupTitle}** satırında **${l.padSetupAction}** düğmesine basın ve Windows’un sorusunu onaylayın.',
            'Next to **${l.padSetupTitle}** press **${l.padSetupAction}** and approve when Windows asks.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.padSetupTitle),
              HButton(l.padSetupAction, hit: true),
            ], title: l.settingsAccessPc),
          ),
        ),
        HelpStep.pc(
          t(
            'Kurulum bitince bilgisayarı yeniden başlatın.',
            'Restart the computer when it’s finished.',
          ),
          t.onPc(
            HelpScreen([
              const HIcon(Icons.restart_alt),
              HText(l.actionRestart, center: true),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        'Önce bir Windows geri yükleme noktası oluşturun ve açık dosyalarınızı kaydedin. Klavye ve fare kısa süre kopabilir.',
        'First create a Windows restore point and save your open files. The keyboard and mouse may disconnect briefly.',
      ),
      related: ['phone-gamepad', 'pad-layout'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
    HelpTopic(
      id: 'phone-gamepad',
      title: t('Telefonu oyun kolu yapmak', 'Using the phone as a gamepad'),
      intro: t(
        'Oyun telefonu Xbox kolu olarak görür. Görüntü bilgisayarın kendi ekranında kalır.',
        'Games see the phone as an Xbox controller. The picture stays on the computer’s own screen.',
      ),
      words: t(
        'kumanda joystick direksiyon yarış xbox titreşim',
        'controller joystick wheel racing xbox vibration',
      ),
      steps: [
        t.openOnPhone(l.sectionGamepad, before: [l.sectionInput]),
        HelpStep.phone(
          t(
            'Oyununuza uygun bir düzen seçin.',
            'Choose a layout that suits your game.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.padGeneral),
              HRow(l.padRace, selected: true, hit: true),
              HRow(l.padShooter),
              HRow(l.padFlight),
            ], title: l.padProfiles),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.padOpen}** düğmesine dokunun ve telefonu yan çevirin.',
            'Tap **${l.padOpen}** and turn the phone sideways.',
          ),
          HelpScene(
            const HelpScreen([
              HIcon(Icons.sports_esports_outlined, size: 54),
            ], centered: true),
            HelpScreen([
              HText.muted(l.padDriverReady),
              HButton(l.padOpen, hit: true),
            ], title: l.sectionGamepad),
            leftOn: false,
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.phone(
          t(
            'Çıkmak için üst ortadaki üç noktadan **${l.padClose}** seçeneğine dokunun.',
            'To leave, tap the three dots at the top center and choose **${l.padClose}**.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.more_horiz, size: 20),
              HButton(l.padResume, soft: true),
              HButton(l.padClose, hit: true),
            ]),
          ),
        ),
      ],
      note: t(
        'Bazı çevrim içi oyunların hile koruması sanal kolları kabul etmez ve hesabınıza yaptırım uygulayabilir.',
        'The anti-cheat in some online games rejects virtual gamepads and may penalize your account.',
      ),
      related: ['pad-driver', 'pad-layout'],
      go: const HelpGo.device(DeviceSection.gamepad, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'pad-layout',
      title: t('Kendi kol düzenimi yapmak', 'Making my own gamepad layout'),
      intro: t(
        'Hazır bir düzeni kopyalar, düğmeleri istediğiniz yere taşırsınız.',
        'Copy a ready-made layout and move the buttons where you want.',
      ),
      words: t('düğme yeri boyut özelleştir', 'button position size customize'),
      steps: [
        HelpStep.phone(
          t(
            '**${l.sectionGamepad}** bölümünde bir düzen seçip **${l.padCopy}** düğmesine dokunun ve oyunun adını yazın.',
            'In **${l.sectionGamepad}** choose a layout, tap **${l.padCopy}** and type the game’s name.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.padGeneral, selected: true),
              HButton(l.padCopy, hit: true),
            ], title: l.sectionGamepad),
          ),
        ),
        HelpStep.phone(
          t(
            'Düğmeleri sürükleyin. Alttaki satırdan büyütür, küçültür ya da gizlersiniz.',
            'Drag the buttons. Use the row at the bottom to make them larger, smaller or hide them.',
          ),
          t.onPhone(
            HelpScreen([
              const HPair(
                HIcon(Icons.gamepad_outlined, size: 30),
                HIcon(Icons.circle_outlined, size: 30, hit: true),
              ),
              const HFill(),
              HPair(
                HButton(l.padSmaller, soft: true),
                HButton(l.padLarger, soft: true),
              ),
              HButton(l.padHide, soft: true),
            ]),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.save}** düğmesine dokunun. Düzen yalnız bu telefonda durur.',
            'Tap **${l.save}**. The layout stays on this phone only.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t('Yarış oyunum', 'My racing game'), selected: true),
              HButton(l.save, hit: true),
            ], title: l.padMine),
          ),
        ),
      ],
      related: ['phone-gamepad', 'pad-driver'],
      go: const HelpGo.device(DeviceSection.gamepad, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'slides',
      title: t(
        'Slaytları telefondan geçirmek',
        'Changing slides from the phone',
      ),
      intro: t(
        'Sunum bilgisayarda önde dururken telefon kumanda olur.',
        'The phone becomes a remote while the presentation is in front on the computer.',
      ),
      words: t(
        'sunum powerpoint kumanda işaretçi lazer süre',
        'presentation powerpoint remote pointer laser timer',
      ),
      steps: [
        HelpStep.pc(
          t('Sunum dosyanızı açın.', 'Open your presentation file.'),
          t.onPc(
            HelpScreen([
              HRow(
                t('Sunum.pptx', 'Slides.pptx'),
                icon: Icons.slideshow,
                hit: true,
              ),
            ], title: t('Belgeler', 'Documents')),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.sectionPresentation}** bölümünde **${l.presentationStart}** düğmesine dokunun.',
            'In **${l.sectionPresentation}** tap **${l.presentationStart}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.presentationStart, hit: true),
              HButton(l.presentationStartHere, soft: true),
            ], title: l.sectionPresentation),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.presentationNext}** ve **${l.presentationPrevious}** ile slaytları geçirin.',
            'Use **${l.presentationNext}** and **${l.presentationPrevious}** to change slides.',
          ),
          HelpScene(
            HelpScreen([HText.big(t('2. slayt', 'Slide 2'))], centered: true),
            HelpScreen([
              HButton(l.presentationNext, hit: true),
              HButton(l.presentationPrevious, soft: true),
              HButton(l.presentationEnd, soft: true),
            ], title: l.sectionPresentation),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Ortadaki alana basılı tutup sürüklerseniz bilgisayarın ekranında kırmızı bir işaretçi görünür.',
        'Press and drag in the middle area to show a red pointer on the computer’s screen.',
      ),
      related: ['phone-mouse'],
      go: const HelpGo.device(DeviceSection.presentation, only: HelpAt.phone),
    ),
  ];
}
