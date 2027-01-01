import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> chatTopics(HelpText t) {
  final l = t.l;
  final ready = t('Yemek hazır', 'Dinner is ready');
  final coming = t('Geliyorum', 'Coming');
  final yes = t('Evet', 'Yes');
  const bubble = Icons.chat_bubble_outline;
  return [
    HelpTopic(
      id: 'chat',
      title: t(
        'Cihazlar arasında mesaj yazmak',
        'Sending messages between devices',
      ),
      intro: t(
        'Telefondaki ve bilgisayarın başındaki kişi yazışır.',
        'The person on the phone and the one at the computer write to each other.',
      ),
      words: t('sohbet yaz konuş not', 'chat write talk note'),
      steps: [
        t.openOnPhone(l.sectionMessages, before: [l.panelFilesTab]),
        HelpStep.phone(
          t('Mesajınızı yazıp gönderin.', 'Type your message and send it.'),
          HelpScene(
            HelpScreen([HRow(ready, icon: bubble)], title: l.sectionMessages),
            HelpScreen([
              HField(l.messagesHint, ready),
              HButton(l.messagesSend, hit: true),
            ], title: l.sectionMessages),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.pc(
          t(
            'Yanıtlamak için Ayarlar’ın **${l.thisDeviceTitle}** bölümünde **${l.sectionMessages}** satırına basın.',
            'To answer, press **${l.sectionMessages}** in Settings under **${l.thisDeviceTitle}**.',
          ),
          HelpScene(
            HelpScreen([
              HRow(ready, icon: bubble),
              HField(l.messagesHint, coming, hit: true),
            ], title: l.sectionMessages),
            HelpScreen([HRow(coming, icon: bubble)], title: l.sectionMessages),
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Uygulama kapalıyken de haber almak için konuşmadaki **${l.messagesNotifyOn}** düğmesine dokunun.',
        'To be notified while the app is closed, tap **${l.messagesNotifyOn}** in the conversation.',
      ),
      related: ['voice-call', 'reply-notification'],
      go: const HelpGo.device(DeviceSection.messages, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'voice-call',
      title: t('Sesli görüşme yapmak', 'Making a voice call'),
      intro: t(
        'Telefondan, bilgisayarın başındaki kişiyle konuşursunuz. İki cihaz aynı ağda olmalı.',
        'Talk from the phone to the person at the computer. Both devices must be on the same network.',
      ),
      words: t('konuş ara mikrofon interkom', 'talk call microphone intercom'),
      steps: [
        t.openOnPhone(l.sectionCall, before: [l.sectionMessages]),
        HelpStep.phone(
          t(
            '**${l.callReceive}** ve **${l.callSend}** açıkken **${l.callRequest}** düğmesine dokunun.',
            'With **${l.callReceive}** and **${l.callSend}** on, tap **${l.callRequest}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.callReceive, on: true),
              HRow(l.callSend, on: true),
              HButton(l.callRequest, hit: true),
            ], title: l.sectionCall),
          ),
        ),
        HelpStep.pc(
          t(
            'Bilgisayardaki kişi 60 saniye içinde {{Evet}} derse görüşme başlar.',
            'The call starts if the person at the computer chooses {{Yes}} within 60 seconds.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Sesli görüşme isteği', 'Voice call request')),
              HButton(yes, hit: true),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.mic_none, size: 36),
              HText.muted(l.callAsking, center: true),
            ], centered: true),
            rightOn: false,
          ),
        ),
      ],
      note: t(
        'Görüşme kaydedilmez. Bilgisayar kilitliyken başlamaz.',
        'Calls aren’t recorded. They can’t start while the computer is locked.',
      ),
      related: ['video-call', 'direct-call', 'chat'],
      go: const HelpGo.device(DeviceSection.call, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'video-call',
      title: t('Görüntülü görüşme yapmak', 'Making a video call'),
      intro: t(
        'Kamerayı görüşmeden önce ya da konuşurken eklersiniz.',
        'Add the camera before the call or while you’re talking.',
      ),
      words: t('kamera görüntü yüz yüze', 'camera video face'),
      steps: [
        HelpStep.phone(
          t(
            '**${l.sectionCall}** bölümünde **${l.callVideoReceive}** ve **${l.callVideoSend}** anahtarlarını açıp **${l.callRequest}** düğmesine dokunun.',
            'In **${l.sectionCall}** turn on **${l.callVideoReceive}** and **${l.callVideoSend}**, then tap **${l.callRequest}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.callVideoReceive, on: true),
              HRow(l.callVideoSend, on: true),
              HButton(l.callRequest, hit: true),
            ], title: l.sectionCall),
          ),
        ),
        HelpStep.pc(
          t(
            'Ses ve görüntü ayrı ayrı sorulur. Bilgisayardaki kişi yalnız birini de kabul edebilir.',
            'Sound and video are asked separately. The person at the computer can accept just one.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Görüntülü görüşme isteği', 'Video call request')),
              HButton(yes, hit: true),
            ], centered: true),
            const HelpScreen([
              HIcon(Icons.videocam_outlined, size: 40),
            ], centered: true),
            rightOn: false,
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.callFlip}** düğmesi kamerayı çevirir. Bitirmek için **${l.callEnd}** düğmesine dokunun.',
            '**${l.callFlip}** switches the camera. Tap **${l.callEnd}** to finish.',
          ),
          HelpScene(
            const HelpScreen([
              HIcon(Icons.person_outline, size: 54),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.person_outline, size: 40),
              HButton(l.callFlip, soft: true),
              HButton(l.callEnd, hit: true),
            ], centered: true),
            link: HelpLink.dots,
          ),
        ),
      ],
      related: ['voice-call', 'direct-call', 'phone-camera'],
      go: const HelpGo.device(DeviceSection.call, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'direct-call',
      title: t('Sormadan görüşme başlatmak', 'Starting a call without asking'),
      intro: t(
        'Görüşme, bilgisayarda kabul beklemeden başlar. Ekranda uyarı hep görünür.',
        'The call starts without waiting for someone to accept. The computer always shows a notice.',
      ),
      words: t(
        'kendiliğinden otomatik kabul izinsiz 5 saniye',
        'automatic accept without permission 5 seconds',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Ayarlar’ın **${l.settingsAccessPc}** bölümünde **${l.allowDirectCall}** anahtarını açın.',
            'In Settings under **${l.settingsAccessPc}** turn on **${l.allowDirectCall}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.allowDirectCall, on: true, hit: true),
            ], title: l.advancedPermissions),
          ),
        ),
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçip **${l.adminMode}** anahtarını açın.',
            'In Settings under **${l.devicesTitle}** choose the computer and turn on **${l.adminMode}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.adminMode, on: true, hit: true),
            ], title: t.pcName),
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.sectionCall}** bölümünde **${l.callStart}** düğmesine dokunun. 5 saniye sonra bağlanır.',
            'In **${l.sectionCall}** tap **${l.callStart}**. It connects after 5 seconds.',
          ),
          HelpScene(
            HelpScreen([
              const HText.big('5'),
              HButton(t('Bitir', 'End'), soft: true),
            ], centered: true),
            HelpScreen([
              HRow(l.callReceive, on: true),
              HButton(l.callStart, hit: true),
            ], title: l.sectionCall),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Bilgisayarın başındaki kişi ekranın üstündeki {{Bitir}} düğmesiyle istediği an bitirebilir.',
        'The person at the computer can end it at any time with {{End}} at the top of the screen.',
      ),
      related: ['voice-call', 'video-call'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
  ];
}
