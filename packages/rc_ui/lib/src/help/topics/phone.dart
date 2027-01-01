import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> phoneTopics(HelpText t) {
  final l = t.l;
  final person = t('Deniz', 'Alex');
  final hello = t('Yolda mısın?', 'On your way?');
  const chat = Icons.chat_bubble_outline;
  // Windows'un listesinde bu adla çıkar, çevrilmez.
  const camera = 'Remote Control Kamera';

  HelpScreen access(List<HelpItem> rows) =>
      HelpScreen(rows, title: l.settingsAccessPhone);
  HelpScreen icon(IconData i) =>
      HelpScreen([HIcon(i, size: 48)], centered: true);
  final ringing = HelpScreen([
    const HIcon(Icons.call_outlined, size: 40),
    HText(person, center: true),
  ], centered: true);

  return [
    HelpTopic(
      id: 'mirror-notifications',
      title: t(
        'Telefon bildirimlerini bilgisayarda görmek',
        'Seeing phone notifications on the computer',
      ),
      intro: t(
        'Telefona gelen bildirimler bilgisayarda da çıkar.',
        'Notifications on your phone appear on the computer too.',
      ),
      words: t('mesaj whatsapp uyarı yansıt', 'message whatsapp alert mirror'),
      steps: [
        t.accessOnPhone(),
        HelpStep.phone(
          t(
            '**${l.allowNotifications}** anahtarını açın ve Android’in istediği izni verin.',
            'Turn on **${l.allowNotifications}** and give the access Android asks for.',
          ),
          t.onPhone(access([HRow(l.allowNotifications, on: true, hit: true)])),
        ),
        HelpStep.pc(
          t(
            'Telefonunuzun **${l.sectionNotifications}** bölümünde **${l.mirrorSwitch}** anahtarını açın.',
            'In your phone’s **${l.sectionNotifications}** section turn on **${l.mirrorSwitch}**.',
          ),
          HelpScene(
            HelpScreen([
              HRow(l.mirrorSwitch, on: true, hit: true),
              HRow('$person: $hello', icon: chat),
            ], title: l.sectionNotifications),
            icon(Icons.notifications_none),
            rightOn: false,
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Mesaj ve banka bildirimleri de görünür. İstemediklerinizi telefonda **${l.notificationAppsTitle}** listesinden kapatın.',
        'Message and bank notifications appear too. Turn off the ones you don’t want in **${l.notificationAppsTitle}** on the phone.',
      ),
      related: ['reply-notification', 'silence-call', 'permissions'],
      go: const HelpGo.device(DeviceSection.notifications, onPhone: true),
    ),
    HelpTopic(
      id: 'reply-notification',
      title: t(
        'Bildirime bilgisayardan yanıt yazmak',
        'Replying to a notification from the computer',
      ),
      intro: t(
        'Yanıtı telefondaki mesaj uygulaması gönderir.',
        'The messaging app on your phone sends the reply.',
      ),
      words: t('cevap mesaj whatsapp', 'answer message whatsapp'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.settingsAccessPhone}** bölümünde **${l.allowReply}** anahtarını açın.',
            'In Settings under **${l.settingsAccessPhone}** turn on **${l.allowReply}**.',
          ),
          t.onPhone(
            access([
              HRow(l.allowNotifications, on: true),
              HRow(l.allowReply, on: true, hit: true),
            ]),
          ),
        ),
        HelpStep.pc(
          t(
            'Telefonunuzun **${l.sectionNotifications}** bölümünde bildirimin altındaki yanıt düğmesine basıp yazın.',
            'In your phone’s **${l.sectionNotifications}** section press the reply button under the notification and type.',
          ),
          t.onPc(
            HelpScreen([
              HRow('$person: $hello', icon: chat),
              HField(l.replyHint(person), t('Geliyorum', 'Coming'), hit: true),
            ], title: l.sectionNotifications),
          ),
        ),
      ],
      note: t(
        'Yanıt düğmesi yalnız buna izin veren uygulamalarda çıkar.',
        'The reply button only appears for apps that allow it.',
      ),
      related: ['mirror-notifications', 'chat'],
      go: const HelpGo.device(DeviceSection.notifications, onPhone: true),
    ),
    HelpTopic(
      id: 'silence-call',
      title: t('Gelen aramayı susturmak', 'Silencing an incoming call'),
      intro: t(
        'Telefon çalınca arayanı bilgisayarda görür, zili oradan susturursunuz.',
        'When the phone rings, you see who’s calling on the computer and can silence it there.',
      ),
      words: t('arama zil telefon çalıyor', 'call ring phone ringing'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.settingsAccessPhone}** bölümünde **${l.callShare}** anahtarını açın.',
            'In Settings under **${l.settingsAccessPhone}** turn on **${l.callShare}**.',
          ),
          t.onPhone(access([HRow(l.callShare, on: true, hit: true)])),
        ),
        HelpStep.pc(
          t(
            'Bir kez telefonunuzun sayfasını açın. Bilgisayar aramaların paylaşıldığını öğrenir.',
            'Open your phone’s page once. This tells the computer that calls are shared.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone, hit: true),
            ], title: l.devicesTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Telefon çalınca **${l.callSilence}** düğmesine basın.',
            'When the phone rings, press **${l.callSilence}**.',
          ),
          HelpScene(
            HelpScreen([
              HText(l.callTitleFrom(person)),
              HButton(l.callSilence, hit: true),
            ], centered: true),
            ringing,
            rightOn: false,
          ),
        ),
      ],
      related: ['answer-call', 'mirror-notifications', 'silence-phone'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'answer-call',
      title: t(
        'Aramayı bilgisayardan yanıtlamak',
        'Answering a call from the computer',
      ),
      intro: t(
        'Aramayı bilgisayardan açar ya da reddedersiniz. Konuşma telefonda sürer.',
        'Answer or decline the call from the computer. You talk on the phone.',
      ),
      words: t('cevapla reddet telefon', 'pick up decline phone'),
      steps: [
        HelpStep.phone(
          t(
            '**${l.callShare}** açıkken **${l.callActionsAllow}** anahtarını da açın ve istenen izni verin.',
            'With **${l.callShare}** on, also turn on **${l.callActionsAllow}** and give the permission it asks for.',
          ),
          t.onPhone(
            access([
              HRow(l.callShare, on: true),
              HRow(l.callActionsAllow, on: true, hit: true),
            ]),
          ),
        ),
        HelpStep.pc(
          t(
            'Telefon çalınca **${l.callAnswer}** ya da **${l.callDecline}** düğmesine basın.',
            'When the phone rings, press **${l.callAnswer}** or **${l.callDecline}**.',
          ),
          HelpScene(
            HelpScreen([
              HText(l.callTitleFrom(person)),
              HButton(l.callAnswer, hit: true),
              HButton(l.callDecline, soft: true),
            ], centered: true),
            ringing,
            rightOn: false,
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Düğmeler çıkmıyorsa telefonunuzun arama uygulaması buna izin vermiyordur.',
        'If the buttons don’t appear, your phone’s calling app doesn’t allow it.',
      ),
      related: ['silence-call', 'voice-call'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'find-phone',
      title: t('Telefonumu çaldırıp bulmak', 'Ringing my phone to find it'),
      intro: t(
        'Telefon sessizdeyken de yüksek sesle çalar.',
        'It rings loudly even when it’s on silent.',
      ),
      words: t('kayıp nerede çaldır bul', 'lost where ring find'),
      steps: [
        HelpStep.phone(
          t(
            'Önceden, Ayarlar’ın **${l.settingsAccessPhone}** bölümünde **${l.findPhone}** anahtarını açın.',
            'Beforehand, in Settings under **${l.settingsAccessPhone}**, turn on **${l.findPhone}**.',
          ),
          t.onPhone(access([HRow(l.findPhone, on: true, hit: true)])),
        ),
        HelpStep.pc(
          t(
            'Telefonunuzun sayfasında **${l.findPhoneStart}** düğmesine basın.',
            'Press **${l.findPhoneStart}** on your phone’s page.',
          ),
          HelpScene(
            HelpScreen([
              HText(l.findPhone),
              HButton(l.findPhoneStart, hit: true),
            ], title: t.phoneName),
            icon(Icons.notifications_active_outlined),
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Telefonun kilidini açınca susar. Telefon ağda değilse çalmaz.',
        'It stops when you unlock the phone. It can’t ring if it isn’t on the network.',
      ),
      related: ['silence-phone', 'voice'],
      go: const HelpGo.device(DeviceSection.overview, onPhone: true),
    ),
    HelpTopic(
      id: 'phone-camera',
      title: t('Telefonu kamera yapmak', 'Using the phone as a camera'),
      intro: t(
        'Telefonun kamerası bilgisayarda görünür. Ses gitmez.',
        'The phone’s camera appears on the computer. No sound is sent.',
      ),
      words: t('webcam web kamerası görüntü', 'webcam web camera video'),
      steps: [
        t.openOnPc(l.sectionCamera, before: [l.sectionNotifications]),
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.thisDeviceTitle}** bölümünde **${l.cameraPhoneTitle}** satırına dokunun.',
            'In Settings under **${l.thisDeviceTitle}** tap **${l.cameraPhoneTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.cameraPhoneTitle, hit: true),
            ], title: l.thisDeviceTitle),
          ),
        ),
        HelpStep.phone(
          t(
            'Bilgisayarı seçip **${l.cameraStart}** düğmesine dokunun.',
            'Choose the computer and tap **${l.cameraStart}**.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.person_outline, size: 54),
              HText.muted(l.cameraLive, center: true),
            ], centered: true),
            HelpScreen([
              HRow(t.pcName, selected: true),
              HButton(l.cameraStart, hit: true),
            ], title: l.cameraPhoneTitle),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Kamera yalnız telefondan başlatılır. Telefon ısınabilir, uzun kullanımda şarja takın.',
        'The camera can only be started on the phone. It may get warm, so plug it in for long use.',
      ),
      related: ['camera-zoom', 'video-call'],
      go: const HelpGo.settings(SettingsSection.thisDevice, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'camera-zoom',
      title: t(
        'Telefon kamerasını Zoom ve Teams’te kullanmak',
        'Using the phone camera in Zoom and Teams',
      ),
      intro: t(
        'Görüşme uygulamaları telefonunuzu takılı bir kamera gibi görür. Windows 11 gerekir.',
        'Calling apps see your phone as a connected camera. Windows 11 is required.',
      ),
      words: t(
        'meet toplantı görüşme sanal kamera',
        'meet meeting call virtual camera',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Kamera açıkken **${l.sectionCamera}** sayfasında **${l.cameraEverywhere}** anahtarını açın.',
            'With the camera on, turn on **${l.cameraEverywhere}** on the **${l.sectionCamera}** page.',
          ),
          HelpScene(
            HelpScreen([
              HText.muted(l.cameraLive),
              HRow(l.cameraEverywhere, on: true, hit: true),
            ], title: l.sectionCamera),
            icon(Icons.videocam_outlined),
            rightOn: false,
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.pc(
          t(
            'Görüşme uygulamasının kamera ayarında {{$camera}} seçin.',
            'Choose {{$camera}} in the calling app’s camera settings.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t('Tümleşik kamera', 'Built-in camera')),
              const HRow(camera, selected: true, hit: true),
            ], title: t('Kamera', 'Camera')),
          ),
        ),
      ],
      note: t(
        'Listede yoksa önce telefonda kamerayı başlatın, sonra görüşme uygulamasını yeniden açın.',
        'If it isn’t listed, start the camera on the phone first, then reopen the calling app.',
      ),
      related: ['phone-camera', 'video-call'],
      go: const HelpGo.device(DeviceSection.camera, onPhone: true),
    ),
    HelpTopic(
      id: 'phone-buttons',
      title: t('Telefonun tuşlarına basmak', 'Pressing the phone’s buttons'),
      intro: t(
        'Geri, ana ekran ve kilit gibi tuşlara bilgisayardan basarsınız.',
        'Press buttons such as Back, Home and Lock from the computer.',
      ),
      words: t(
        'geri ana ekran son uygulamalar kilit',
        'back home recents lock',
      ),
      steps: [
        t.openOnPc(l.sectionKeys, before: [l.sectionNotifications]),
        HelpStep.pc(
          t('İstediğiniz tuşa basın.', 'Press the button you want.'),
          HelpScene(
            HelpScreen([
              HPair(
                HButton(l.gaBack, soft: true),
                HButton(l.gaHome, hit: true),
              ),
              HButton(l.gaRecents, soft: true),
              HButton(l.gaLockScreen, soft: true),
            ], title: l.sectionKeys),
            icon(Icons.home_outlined),
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Telefonda **${l.permAccessibility}** izni gerekir.',
        'The phone needs the **${l.permAccessibility}** permission.',
      ),
      related: ['open-phone-screen', 'permissions', 'silence-phone'],
      go: const HelpGo.device(DeviceSection.keys, onPhone: true),
    ),
    HelpTopic(
      id: 'silence-phone',
      title: t('Telefonu sessize almak', 'Silencing the phone'),
      intro: t(
        'Zil kipini ve ses düzeylerini bilgisayardan değiştirirsiniz.',
        'Change the ringer mode and volumes from the computer.',
      ),
      words: t(
        'titreşim zil rahatsız etmeyin',
        'vibrate ringer do not disturb',
      ),
      steps: [
        t.openOnPc(l.sectionAudio, before: [l.sectionNotifications]),
        HelpStep.pc(
          t(
            '**${l.ringerLabel}** altında **${l.ringerSilent}** ya da **${l.ringerVibrate}** seçin.',
            'Under **${l.ringerLabel}** choose **${l.ringerSilent}** or **${l.ringerVibrate}**.',
          ),
          HelpScene(
            HelpScreen([
              HRow(l.ringerNormal),
              HRow(l.ringerVibrate),
              HRow(l.ringerSilent, selected: true, hit: true),
            ], title: l.ringerLabel),
            icon(Icons.notifications_off_outlined),
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Telefonda **${l.permNotificationPolicy}** izni gerekir.',
        'The phone needs the **${l.permNotificationPolicy}** permission.',
      ),
      related: ['silence-call', 'volume', 'permissions'],
      go: const HelpGo.device(DeviceSection.audio, onPhone: true),
    ),
  ];
}
