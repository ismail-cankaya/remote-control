import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> soundTopics(HelpText t) {
  final l = t.l;
  final song = t('Şarkı adı', 'Song title');
  const power = Icons.power_settings_new;
  const sleep = Icons.bedtime_outlined;
  return [
    HelpTopic(
      id: 'volume',
      title: t('Sesi ayarlamak', 'Changing the volume'),
      intro: t(
        'Öbür cihazın sesini açar, kısar ya da kapatırsınız.',
        'Turn the other device’s sound up, down or off.',
      ),
      words: t('ses kıs aç kapat sessiz', 'sound louder quieter mute'),
      steps: [
        HelpStep.both(
          t(
            'Cihazı açın ve **${l.sectionAudio}** bölümüne girin.',
            'Open the device and choose **${l.sectionAudio}**.',
          ),
          t.onPhone(t.sections(l.sectionAudio, before: [l.sectionApps])),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Çubuğu sürükleyin. Hoparlör simgesi sesi kapatır ve açar.',
            'Drag the bar. The speaker icon mutes and unmutes.',
          ),
          HelpScene(
            const HelpScreen([
              HIcon(Icons.volume_up, size: 54),
            ], centered: true),
            HelpScreen([
              const HIcon(Icons.volume_up, size: 22, hit: true),
              const HMeter(.6),
            ], title: l.audioSection),
            link: HelpLink.toLeft,
          ),
          tag: t.controlling,
        ),
      ],
      related: ['media', 'pc-audio', 'silence-phone'],
      go: const HelpGo.device(DeviceSection.audio),
    ),
    HelpTopic(
      id: 'media',
      title: t('Çalan müziği yönetmek', 'Controlling the music'),
      intro: t(
        'Bilgisayarda çalan şarkıyı ya da videoyu durdurur, ileri sararsınız.',
        'Pause or skip the song or video playing on the computer.',
      ),
      words: t(
        'şarkı video duraklat sonraki önceki spotify',
        'song video pause next previous spotify',
      ),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarda bir şey çalarken **${l.sectionAudio}** bölümünü açın. Çalan şarkı burada görünür.',
            'Open **${l.sectionAudio}** while something is playing on the computer. The song appears here.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.music_note, size: 44),
              HText(song, center: true),
            ], centered: true),
            HelpScreen([
              HRow(song, icon: Icons.music_note, hit: true),
              const HMeter(.4),
            ], title: l.sectionAudio),
            link: HelpLink.toRight,
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Düğmelerle durdurun ya da şarkı değiştirin. Çubuğu sürüklemek ileri sarar.',
            'Use the buttons to pause or change the song. Drag the bar to skip ahead.',
          ),
          t.onPhone(
            HelpScreen([
              HText(song),
              const HMeter(.4),
              const HPair(
                HIcon(Icons.pause, size: 24, hit: true),
                HIcon(Icons.skip_next, size: 24),
              ),
            ], title: l.sectionAudio),
          ),
          tag: t.controlling,
        ),
      ],
      related: ['volume', 'pc-audio'],
      go: const HelpGo.device(DeviceSection.audio),
    ),
    HelpTopic(
      id: 'pc-audio',
      title: t(
        'Bilgisayarın sesini telefondan dinlemek',
        'Listening to the computer on the phone',
      ),
      intro: t(
        'Bilgisayarda çalan ses telefonunuzdan ya da kulaklığınızdan gelir.',
        'The computer’s sound comes from your phone or headphones.',
      ),
      words: t(
        'kulaklık hoparlör film gecikme',
        'headphones speaker movie delay',
      ),
      steps: [
        t.openOnPhone(l.sectionAudio, before: [l.sectionApps]),
        HelpStep.phone(
          t(
            '**${l.pcAudioTitle}** anahtarını açın.',
            'Turn on **${l.pcAudioTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.pcAudioTitle, on: true, hit: true),
            ], title: l.sectionAudio),
          ),
        ),
        HelpStep.pc(
          t(
            'Bilgisayarda izin sorulursa {{Evet}} düğmesine basın.',
            'If the computer asks for permission, press {{Yes}}.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Ses dinlensin mi?', 'Allow listening?')),
              HButton(t('Evet', 'Yes'), hit: true),
            ], centered: true),
            const HelpScreen([
              HIcon(Icons.headphones, size: 48),
            ], centered: true),
            rightOn: false,
            link: HelpLink.toRight,
          ),
        ),
      ],
      note: t(
        'Ses kesiliyorsa gecikmeyi **${l.pcAudioDelaySmooth}** yapın. Video izliyorsanız **${l.pcAudioDelayLow}** seçin.',
        'If the sound breaks up, set the latency to **${l.pcAudioDelaySmooth}**. For video choose **${l.pcAudioDelayLow}**.',
      ),
      related: ['volume', 'media'],
      go: const HelpGo.device(DeviceSection.audio, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'shutdown',
      title: t(
        'Bilgisayarı kapatmak ve yeniden başlatmak',
        'Shutting down and restarting the computer',
      ),
      intro: t(
        'Hemen ya da birkaç dakika sonra kapatırsınız.',
        'Shut it down now or in a few minutes.',
      ),
      words: t('güç kapat yeniden başlat zamanla', 'power off reboot timer'),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarın **${l.powerSection}** bölümünde **${l.actionShutdown}** ya da **${l.actionRestart}** seçin.',
            'In the computer’s **${l.powerSection}** section choose **${l.actionShutdown}** or **${l.actionRestart}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.actionShutdown, icon: power, hit: true),
              HRow(l.actionRestart, icon: Icons.restart_alt),
              HRow(l.actionSleep, icon: sleep),
            ], title: l.powerSection),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Ne zaman kapanacağını seçip onaylayın.',
            'Choose when it shuts down and confirm.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(power, size: 48),
              HText(l.shutdownScheduled, center: true),
            ], centered: true),
            HelpScreen([
              HRow(l.delayNow),
              HRow(l.delay1m, selected: true),
              HButton(l.actionShutdown, hit: true),
            ], title: l.powerSection),
            link: HelpLink.toLeft,
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Kapalı bilgisayar telefondan açılamaz.',
        'A computer that’s off can’t be turned on from the phone.',
      ),
      related: ['cancel-shutdown', 'lock-sleep', 'automations'],
      go: const HelpGo.device(DeviceSection.power),
    ),
    HelpTopic(
      id: 'lock-sleep',
      title: t(
        'Bilgisayarı kilitlemek ve uyutmak',
        'Locking the computer and putting it to sleep',
      ),
      intro: t(
        'Kilitleyince açık uygulamalar çalışmayı sürdürür.',
        'When you lock it, open apps keep running.',
      ),
      words: t(
        'kilit uyku hazırda beklet oturum',
        'lock sleep hibernate sign out',
      ),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarın **${l.powerSection}** bölümünde **${l.actionLock}** seçin. Hemen kilitlenir.',
            'In the computer’s **${l.powerSection}** section choose **${l.actionLock}**. It locks right away.',
          ),
          HelpScene(
            const HelpScreen([
              HIcon(Icons.lock_outline, size: 54),
            ], centered: true),
            HelpScreen([
              HRow(l.actionLock, icon: Icons.lock_outline, hit: true),
              HRow(l.actionSleep, icon: sleep),
            ], title: l.powerSection),
            link: HelpLink.toLeft,
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Uyutmak için **${l.actionSleep}** seçip onaylayın.',
            'To put it to sleep, choose **${l.actionSleep}** and confirm.',
          ),
          t.onPhone(
            HelpScreen([
              HText(l.confirmSleepTitle),
              HButton(l.actionSleep, hit: true),
              HButton(l.cancel, soft: true),
            ], centered: true),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Uyuyan bilgisayar telefondan uyandırılamaz. Uzaktan kullanmayı sürdürecekseniz yalnız kilitleyin.',
        'A sleeping computer can’t be woken from the phone. If you’ll keep using it remotely, only lock it.',
      ),
      related: ['shutdown', 'home-widget', 'voice'],
      go: const HelpGo.device(DeviceSection.power),
    ),
    HelpTopic(
      id: 'cancel-shutdown',
      title: t('Kapatmayı iptal etmek', 'Cancelling a shutdown'),
      intro: t(
        'Süre dolmadıysa kapatma durdurulabilir.',
        'You can stop a shutdown before its time is up.',
      ),
      words: t('vazgeç durdur geri al', 'stop undo abort'),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarın sayfasını açın. Üstteki uyarıda **${l.cancelShutdown}** düğmesine basın.',
            'Open the computer’s page. Press **${l.cancelShutdown}** in the notice at the top.',
          ),
          t.onPhone(
            HelpScreen([
              HText(l.pendingShutdown('15:30')),
              HButton(l.cancelShutdown, hit: true),
            ], title: t.pcName),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Telefonda “Kapatmayı iptal et” diyerek sesle de durdurabilirsiniz.',
        'On the phone you can also stop it by voice. Say “Cancel the shutdown”.',
      ),
      related: ['shutdown', 'voice'],
      go: const HelpGo.device(DeviceSection.overview),
    ),
  ];
}
