import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> screenTopics(HelpText t) {
  final l = t.l;
  return [
    HelpTopic(
      id: 'open-pc-screen',
      title: t('Bilgisayarın ekranını açmak', 'Opening the computer’s screen'),
      intro: t(
        'Bilgisayarın ekranını görür, fareyi ve klavyeyi de buradan kullanırsınız.',
        'You see the computer’s screen and use its mouse and keyboard from here.',
      ),
      words: t(
        'canlı ekran yayın izle uzak masaüstü kalite monitör',
        'live screen stream watch remote desktop quality monitor',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Bilgisayarı seçin ve **${l.openScreen}** düğmesine dokunun.',
            'Choose the computer and tap **${l.openScreen}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.openScreen, hit: true),
              HRow(l.sectionInput),
              HRow(l.sectionApps),
            ], title: t.pcName),
          ),
        ),
        HelpStep.phone(
          t(
            'Görüntü kalitesini seçip **${l.screenStart}** düğmesine dokunun.',
            'Choose the picture quality and tap **${l.screenStart}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.screenQualityMedium),
              HRow(l.screenQualityHigh, selected: true),
              HButton(l.screenStart, hit: true),
            ], title: l.panelScreenTab),
          ),
        ),
        HelpStep.phone(
          t(
            'Dokunduğunuz yere tıklanır. Yazı yazmak için üst çubuktaki klavye simgesine dokunun.',
            'It clicks where you tap. To type, tap the keyboard icon in the top bar.',
          ),
          HelpScene(
            const HelpScreen.desk(cursor: Offset(.6, .5)),
            t.live(
              [Icons.touch_app, Icons.keyboard],
              hit: 1,
              desk: const HDesk(touch: Offset(.6, .5)),
            ),
            leftOn: false,
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Küçük yerlere dokunmak zorsa üst çubuktan dokunmatik yüzeye geçin. Parmağınız o zaman imleci sürükler.',
        'If small targets are hard to hit, switch to touchpad in the top bar. Your finger then drags the pointer.',
      ),
      related: ['zoom', 'full-screen', 'locked-screen', 'black-screen'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
    HelpTopic(
      id: 'zoom',
      title: t('Ekranı yakınlaştırmak', 'Zooming in on the screen'),
      intro: t(
        'Telefonda küçük görünen yazıları büyütürsünüz. Görüntü fareyi kendiliğinden izleyebilir.',
        'Make small text larger on the phone. The picture can follow the mouse by itself.',
      ),
      words: t(
        'büyüt zoom doldur sığdır takip alan seç harita',
        'enlarge fill fit follow area map',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Ekran açıkken iki parmağınızı açın ya da üst çubuktaki büyütece dokunun.',
            'With the screen open, spread two fingers or tap the magnifier in the top bar.',
          ),
          t.onPhone(t.live([Icons.keyboard, Icons.zoom_in], hit: 1)),
        ),
        HelpStep.phone(
          t(
            '**${l.screenZoomFill}** boşlukları kapatır, **${l.screenZoomFit}** ekranın tamamını gösterir.',
            '**${l.screenZoomFill}** removes the empty space, **${l.screenZoomFit}** shows the whole screen.',
          ),
          t.onPhone(
            HelpScreen([
              const HDesk(zoom: 1.6, touch: Offset(.45, .4)),
              HButton(l.screenZoomFill, hit: true),
              HButton(l.screenZoomFit, soft: true),
            ]),
          ),
        ),
        HelpStep.phone(
          t(
            'Bir yeri büyütmek için **${l.screenZoomSelect}** düğmesine dokunup orayı çerçeveleyin.',
            'To enlarge one spot, tap **${l.screenZoomSelect}** and draw a box around it.',
          ),
          t.onPhone(
            HelpScreen([
              const HDesk(frame: Rect.fromLTWH(.46, .3, .46, .5), hit: true),
              HButton(l.screenZoomSelect),
            ]),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.screenZoomFollow}** seçiliyken görüntü fareyle kayar. **${l.screenZoomFixed}** seçiliyken yerinde kalır.',
            'With **${l.screenZoomFollow}** the picture moves with the mouse. With **${l.screenZoomFixed}** it stays put.',
          ),
          HelpScene(
            const HelpScreen.desk(cursor: Offset(.66, .6)),
            HelpScreen([
              const HDesk(zoom: 2, touch: Offset(.66, .6)),
              HRow(l.screenZoomFollow, selected: true, hit: true),
              HRow(l.screenZoomFixed),
            ]),
            leftOn: false,
          ),
        ),
      ],
      note: t(
        'Sağ üstteki küçük haritayı sürükleyerek başka yere bakabilirsiniz. Yazılar bulanıksa görüntü kalitesini yükseltin.',
        'Drag the small map at the top right to look elsewhere. If text is blurry, raise the picture quality.',
      ),
      related: ['open-pc-screen', 'full-screen'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
    HelpTopic(
      id: 'full-screen',
      title: t('Tam ekran yapmak', 'Going full screen'),
      intro: t(
        'Görüntü bütün ekranı kaplar.',
        'The picture fills the whole screen.',
      ),
      words: t('büyük ekran yan çevir çık', 'large screen rotate exit'),
      steps: [
        HelpStep.both(
          t(
            'Ekran açıkken üst çubuğun sağındaki tam ekran düğmesine basın.',
            'With the screen open, press the full screen button at the right of the top bar.',
          ),
          t.onPhone(t.live([Icons.keyboard, Icons.fullscreen], hit: 1)),
          tag: t.controlling,
        ),
        HelpStep.phone(
          t(
            'Çıkmak için geri hareketini yapın. İkinci geri yayını kapatır.',
            'Use the back gesture to leave. Going back again closes the stream.',
          ),
          t.onPhone(
            HelpScreen([
              const HFill(),
              const HDesk(),
              const HFill(),
              const HIcon(Icons.arrow_back, size: 18, hit: true),
            ]),
          ),
        ),
      ],
      note: t(
        'Hep tam ekran açılsın isterseniz Ayarlar’ın **${l.settingsScreen}** bölümünde **${l.startFullscreenTitle}** anahtarını açın.',
        'To always start in full screen, turn on **${l.startFullscreenTitle}** under **${l.settingsScreen}** in Settings.',
      ),
      related: ['open-pc-screen', 'zoom'],
      go: const HelpGo.settings(SettingsSection.screen),
    ),
    HelpTopic(
      id: 'release-keyboard',
      title: t(
        'Klavyeyi kendi bilgisayarıma geri almak',
        'Getting the keyboard back to my computer',
      ),
      intro: t(
        'Görüntüye tıklayınca tuşlar öbür bilgisayara gider. Tek tuşla geri alırsınız.',
        'When you click the picture, your keys go to the other computer. One key brings them back.',
      ),
      words: t(
        'klavye takıldı yakala bırak sağ ctrl',
        'keyboard stuck capture release right ctrl',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Klavyenin sağındaki {{Ctrl}} tuşuna basıp bırakın.',
            'Press and release the {{Ctrl}} key on the right of the keyboard.',
          ),
          t.onPcs(
            HelpScreen([
              const HFill(),
              HPair(
                const HButton('Alt', soft: true),
                HButton(t('Sağ Ctrl', 'Right Ctrl'), hit: true),
              ),
              const HFill(),
            ], title: l.screenKeyboard),
            const HelpScreen.desk(),
            rightOn: false,
          ),
          tag: t('Yöneten bilgisayarda', 'On the controlling computer'),
        ),
        HelpStep.pc(
          t(
            'Klavyenizde sağ Ctrl yoksa {{Ctrl+Alt+Shift+K}} tuşlarına birlikte basın.',
            'If your keyboard has no right Ctrl, press {{Ctrl+Alt+Shift+K}} together.',
          ),
          t.onPcs(
            const HelpScreen([
              HFill(),
              HPair(HButton('Ctrl', soft: true), HButton('Alt', soft: true)),
              HPair(HButton('Shift', soft: true), HButton('K', hit: true)),
              HFill(),
            ]),
            const HelpScreen.desk(),
            rightOn: false,
          ),
          tag: t('Yöneten bilgisayarda', 'On the controlling computer'),
        ),
      ],
      note: t(
        'Tuşları yeniden göndermek için görüntüye tıklayın.',
        'Click the picture to send keys again.',
      ),
      related: ['pc-to-pc', 'send-cad'],
    ),
    HelpTopic(
      id: 'send-cad',
      title: t('Ctrl+Alt+Del göndermek', 'Sending Ctrl+Alt+Del'),
      intro: t(
        'Klavyede bastığınız Ctrl+Alt+Del hep önünüzdeki bilgisayarda çalışır. Öbürüne düğmeyle gönderirsiniz.',
        'Ctrl+Alt+Del on your keyboard always works on the computer in front of you. Use the button to send it.',
      ),
      words: t('kilit görev yöneticisi sas', 'lock task manager sas'),
      steps: [
        HelpStep.pc(
          t(
            'Bir kez, Ayarlar’ın **${l.settingsAccessPc}** bölümünde **${l.advancedPermissions}** altından **${l.allowSas}** anahtarını açın.',
            'Once, in Settings under **${l.settingsAccessPc}**, find **${l.advancedPermissions}** and turn on **${l.allowSas}**.',
          ),
          t.onPcs(
            null,
            HelpScreen([
              HRow(l.allowSas, on: true, hit: true),
            ], title: l.advancedPermissions),
            leftOn: false,
          ),
          tag: t('Yönetilen bilgisayarda', 'On the controlled computer'),
        ),
        HelpStep.pc(
          t(
            'Ekran açıkken üst çubuktaki kalkana basın.',
            'With the screen open, press the shield in the top bar.',
          ),
          t.onPcs(
            HelpScreen([
              const HPair(
                HIcon(Icons.lock_outline, size: 18),
                HIcon(Icons.security, size: 18, hit: true),
              ),
              HText.muted(l.screenSendSas, center: true),
            ], title: l.panelScreenTab),
            const HelpScreen.desk(),
            rightOn: false,
          ),
          tag: t('Yöneten bilgisayarda', 'On the controlling computer'),
        ),
      ],
      note: t(
        'Yanındaki kilit düğmesi öbür bilgisayarı kilitler. Win+L de hep önünüzdeki bilgisayarda çalışır.',
        'The lock button next to it locks the other computer. Win+L also always works on the computer in front of you.',
      ),
      related: ['cad-fails', 'release-keyboard', 'locked-screen'],
    ),
    HelpTopic(
      id: 'locked-screen',
      title: t(
        'Kilit ekranını ve yönetici penceresini görmek',
        'Seeing the lock screen and admin windows',
      ),
      intro: t(
        'Windows bu pencereleri yalnız yönetici onayıyla gösterir.',
        'Windows shows these only with administrator approval.',
      ),
      words: t(
        'siyah uac yönetici olarak çalıştır kilitli parola',
        'black uac run as administrator locked password',
      ),
      steps: [
        HelpStep.both(
          t(
            'Yayını başlatmadan önce **${l.screenAdminConnect}** anahtarını açın.',
            'Before you start, turn on **${l.screenAdminConnect}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.screenAdminConnect, on: true, hit: true),
              HButton(l.screenStart),
            ], title: l.panelScreenTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Bilgisayarın Windows parolasını girip **${l.elevationConfirm}** düğmesine basın.',
            'Enter the computer’s Windows password and press **${l.elevationConfirm}**.',
          ),
          t.onPhone(
            HelpScreen([
              HField(l.elevationPasswordLabel, '••••••'),
              HButton(l.elevationConfirm, hit: true),
            ], title: l.elevationTitle),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Yayın sürerken de sorulabilir. O zaman **${l.screenElevate}** düğmesine basın.',
        'You may also be asked during a stream. Press **${l.screenElevate}** then.',
      ),
      related: ['black-screen', 'send-cad', 'open-pc-screen'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
    HelpTopic(
      id: 'open-phone-screen',
      title: t(
        'Telefonun ekranını bilgisayardan açmak',
        'Opening the phone’s screen on the computer',
      ),
      intro: t(
        'Telefonunuzu bilgisayardan görür, fare ve klavyeyle kullanırsınız.',
        'See your phone on the computer and use it with your mouse and keyboard.',
      ),
      words: t('yansıt android ayna', 'mirror android cast'),
      steps: [
        HelpStep.pc(
          t(
            'Listeden telefonunuzu seçin ve **${l.openScreen}** düğmesine basın.',
            'Choose your phone from the list and press **${l.openScreen}**.',
          ),
          t.onPc(
            HelpScreen([
              HButton(l.openScreen, hit: true),
              HRow(l.panelFilesTab),
              HRow(l.sectionNotifications),
            ], title: t.phoneName),
          ),
        ),
        HelpStep.pc(
          t(
            '**${l.screenStart}** düğmesine basın.',
            'Press **${l.screenStart}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.screenQualityHigh, selected: true),
              HButton(l.screenStart, hit: true),
            ], title: l.panelScreenTab),
          ),
        ),
        HelpStep.phone(
          t(
            'Telefonda çıkan ekran kaydı sorusunu onaylayın. 60 saniye beklenir.',
            'Approve the screen recording question on the phone. It waits 60 seconds.',
          ),
          HelpScene(
            HelpScreen([HText(l.screenConsentPending)], centered: true),
            HelpScreen([
              HText(t('Ekran paylaşılsın mı?', 'Share your screen?')),
              HButton(t('Başlat', 'Start'), hit: true),
            ], centered: true),
            leftOn: false,
          ),
        ),
      ],
      note: t(
        'Dokunma ve geri tuşu için telefonda **${l.permAccessibility}** izni gerekir.',
        'Tapping and the Back button need the **${l.permAccessibility}** permission on the phone.',
      ),
      related: ['no-consent', 'phone-screen-fails', 'permissions', 'add-phone'],
      go: const HelpGo.device(DeviceSection.screen, onPhone: true),
    ),
    HelpTopic(
      id: 'no-consent',
      title: t(
        'Telefonda her seferinde onay vermemek',
        'Not approving on the phone every time',
      ),
      intro: t(
        'Bir kez onaylarsınız, sonraki bağlantılarda sorulmaz.',
        'You approve once and aren’t asked on later connections.',
      ),
      words: t(
        'ekran paylaşımı izin sorma otomatik onay',
        'screen sharing permission ask automatic approval',
      ),
      steps: [
        t.accessOnPhone(),
        HelpStep.phone(
          t(
            '**${l.screenShareSection}** altında **${l.keepSharing}** anahtarını açın ve soruyu onaylayın.',
            'Under **${l.screenShareSection}** turn on **${l.keepSharing}** and approve the question.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.keepSharing, on: true, hit: true),
            ], title: l.screenShareSection),
          ),
        ),
        HelpStep.phone(
          t(
            'Telefon yeniden başlayınca da sorulmasın isterseniz **${l.autoConsent}** anahtarını açın.',
            'If you don’t want to be asked after a restart either, turn on **${l.autoConsent}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.keepSharing, on: true),
              HRow(l.autoConsent, on: true, hit: true),
            ], title: l.screenShareSection),
          ),
        ),
      ],
      note: t(
        'Otomatik onay **${l.permAccessibility}** iznini ister. Açıkken ekran kaydı simgesi görünür.',
        'Automatic approval needs the **${l.permAccessibility}** permission. The screen recording icon stays visible.',
      ),
      related: ['open-phone-screen', 'permissions'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'record-screen',
      title: t('Ekranı videoya kaydetmek', 'Recording the screen'),
      intro: t(
        'İzlediğiniz ekranı video dosyası olarak saklarsınız. Ses kaydedilmez.',
        'Save the screen you’re watching as a video file. Sound isn’t recorded.',
      ),
      words: t('kayıt video al mp4', 'record capture video mp4'),
      steps: [
        HelpStep.both(
          t(
            'Ekran açıkken üst çubuktaki yuvarlak kayıt düğmesine basın.',
            'With the screen open, press the round record button in the top bar.',
          ),
          t.onPhone(
            t.live([Icons.apps, Icons.fiber_manual_record_outlined], hit: 1),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Bitince kırmızı süreye basın. Video İndirilenler’e kaydedilir.',
            'When you’re done, press the red timer. The video is saved to Downloads.',
          ),
          t.onPhone(
            HelpScreen([
              const HButton('00:42', hit: true),
              const HDesk(),
              HText.muted(l.transferDone),
            ]),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Kaydedilen cihazın ekranında kaydedildiği yazar ve bu yazı gizlenemez.',
        'The recorded device shows that it’s being recorded, and this can’t be hidden.',
      ),
      related: ['open-pc-screen', 'open-phone-screen'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
    HelpTopic(
      id: 'switch-app-in-screen',
      title: t(
        'Ekrandan çıkmadan uygulama değiştirmek',
        'Switching apps without leaving the screen',
      ),
      intro: t(
        'Bilgisayardaki açık pencereler ve uygulamalar görüntünün yanında listelenir.',
        'The computer’s open windows and apps are listed next to the picture.',
      ),
      words: t('pencere geç alt tab', 'window switch alt tab'),
      steps: [
        HelpStep.both(
          t(
            'Ekran açıkken üst çubuktaki uygulamalar düğmesine basın.',
            'With the screen open, press the apps button in the top bar.',
          ),
          t.onPhone(t.live([Icons.keyboard, Icons.apps], hit: 1)),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Geçmek istediğiniz pencereyi ya da açmak istediğiniz uygulamayı seçin.',
            'Choose the window to switch to or the app to open.',
          ),
          HelpScene(
            const HelpScreen.desk(),
            HelpScreen([
              HRow(t('Tarayıcı', 'Browser'), icon: Icons.public, hit: true),
              HRow(t('Belge', 'Document'), icon: Icons.description_outlined),
            ], title: l.openWindowsHeader),
            leftOn: false,
            link: HelpLink.toLeft,
          ),
          tag: t.controlling,
        ),
      ],
      related: ['open-pc-screen', 'full-screen'],
      go: const HelpGo.device(DeviceSection.screen),
    ),
  ];
}
