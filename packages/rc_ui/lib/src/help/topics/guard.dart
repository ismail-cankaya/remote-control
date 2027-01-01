import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

/// Güvenlik ağı sayfalarının metinleri kendi paketinde `tx` ile durur. Burada kalın yazılanların
/// o pakette geçtiği test edilir.
List<HelpTopic> guardTopics(HelpText t) {
  final l = t.l;
  final guard = l.sectionNetworkGuard;
  final site = t('ornek.com', 'example.com');
  final person = t('Deniz', 'Alex');
  final summary = t('Özet', 'Summary');
  final sites = t('Siteler', 'Sites');
  final time = t('Zaman', 'Time');
  final people = t('Kişiler', 'People');
  final manage = t('Koruma ve yönetim', 'Protection and management');
  final block = t('Site yasakla', 'Block a site');
  final pass = t('Süreli izin ver', 'Give a timed pass');
  final add = t('Ekle', 'Add');
  final save = t('Kaydet', 'Save');
  final modes = t('İnternet nasıl çalışsın?', 'How should the internet work?');
  final onlyAllowed = t('Yalnız izinliler', 'Allowed only');
  final blockedList = t('Yasaklılar kapalı', 'Blocked list');
  final managers = t('Yönetici ve yedek', 'Manager and backup');
  final makeManager = t('Yönetici yap', 'Make manager');
  final makeBackup = t('Yedek yönetici yap', 'Make backup manager');
  const go = HelpGo.device(DeviceSection.networkGuard);

  /// Kuralları yöneten telefonda denetlenen cihazın sayfası.
  final open = HelpStep.phone(
    t(
      'Denetlenen cihazı açın, **$guard** bölümüne girin ve parola ya da parmak iziyle onaylayın.',
      'Open the supervised device, go to **$guard** and approve with a password or fingerprint.',
    ),
    t.onPhone(t.sections(guard, before: [l.sectionBalance])),
  );

  HelpStep tab(String name) => HelpStep.phone(
    t('**$name** başlığını açın.', 'Open **$name**.'),
    t.onPhone(
      HelpScreen([
        for (final x in [sites, time, people, manage]) HRow(x, hit: x == name),
      ], title: guard),
    ),
  );

  /// Denetlenen cihazda Güvenlik ağı sayfası.
  HelpStep local(HelpScreen screen) => HelpStep.pc(
    t(
      'Denetlenen cihazda Ayarlar’ın **${l.settingsAccessPc}** bölümünden **$guard** sayfasını açın.',
      'On the supervised device open Settings, **${l.settingsAccessPc}**, **$guard**.',
    ),
    t.onPc(screen),
    tag: t.controlled,
  );

  return [
    HelpTopic(
      id: 'guard-install',
      title: t('Güvenlik ağını kurmak', 'Installing Network Guard'),
      intro: t(
        'Seçtiğiniz siteleri kapatır. Yalnız siteleri kapanacak cihaza kurulur.',
        'It blocks the sites you choose. Install it only on the device where sites should be blocked.',
      ),
      words: t(
        'site engelleme internet filtre kurulum',
        'site blocking internet filter setup',
      ),
      steps: [
        HelpStep.pc(
          t(
            'Başlat’a {{Geri yükleme noktası oluştur}} yazıp bir nokta oluşturun.',
            'Type {{Create a restore point}} in Start and make one.',
          ),
          t.onPc(
            HelpScreen([
              HField(
                t('Ara', 'Search'),
                t('Geri yükleme noktası', 'Restore point'),
              ),
              HButton(t('Oluştur', 'Create'), hit: true),
            ]),
          ),
          tag: t.controlled,
        ),
        local(
          HelpScreen([
            HRow(l.sectionBalance),
            HRow(guard, hit: true),
          ], title: l.settingsAccessPc),
        ),
        HelpStep.pc(
          t(
            '**${t('Kur', 'Install')}** düğmesine basın ve Windows izin isteyince {{Evet}} deyin.',
            'Press **Install** and choose {{Yes}} when Windows asks.',
          ),
          t.onPc(
            HelpScreen([
              HText.muted(l.networkGuardInstall),
              HButton(t('Kur', 'Install'), hit: true),
            ], title: guard),
          ),
          tag: t.controlled,
        ),
      ],
      note: t(
        'Kurmak hiçbir siteyi kapatmaz. Sonra kuralları yönetecek cihazı seçin.',
        'Installing it doesn’t block any site. Next, choose the device that manages the rules.',
      ),
      related: ['guard-manager', 'guard-block', 'guard-remove'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
    HelpTopic(
      id: 'guard-manager',
      title: t('Yönetici cihazı seçmek', 'Choosing the manager device'),
      intro: t(
        'Kuralları yalnız yönetici cihaz görür ve değiştirir. Genellikle kendi telefonunuzdur.',
        'Only the manager device sees and changes the rules. It’s usually your own phone.',
      ),
      words: t('yetki kim yönetir telefon', 'permission who manages phone'),
      steps: [
        local(HelpScreen([HRow(guard, hit: true)], title: l.settingsAccessPc)),
        HelpStep.pc(
          t(
            'Listeden telefonunuzu seçip **$makeManager** deyin ve parolayı girin.',
            'Choose your phone from the list, press **$makeManager** and enter the password.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone, selected: true),
              HButton(makeManager, hit: true),
            ], title: guard),
          ),
          tag: t.controlled,
        ),
        HelpStep.phone(
          t(
            'Artık telefonunuzda o cihazın **$guard** bölümü açılır.',
            'Now that device’s **$guard** section opens on your phone.',
          ),
          t.onPhone(t.sections(guard, before: [l.sectionBalance])),
        ),
      ],
      note: t(
        'Ebeveyn parolası varsa o, yoksa bir Windows yöneticisinin parolası sorulur.',
        'The parent password is asked, or a Windows administrator’s password if there isn’t one.',
      ),
      related: ['guard-backup', 'guard-block'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
    HelpTopic(
      id: 'guard-block',
      title: t('Site kapatmak', 'Blocking a site'),
      intro: t(
        'Site, cihazdaki bütün tarayıcılarda kapanır. Alt adresleri de kapanır.',
        'The site is blocked in every browser on the device, including its subaddresses.',
      ),
      words: t('yasakla engelle web adres', 'ban block web address'),
      steps: [
        open,
        HelpStep.phone(
          t('**$block** düğmesine dokunun.', 'Tap **$block**.'),
          t.onPhone(
            HelpScreen([
              HText(blockedList),
              HPair(HButton(pass, soft: true), HButton(block, hit: true)),
            ], title: guard),
          ),
        ),
        HelpStep.phone(
          t(
            'Adresi yazın ya da hazır sitelerden seçin, sonra **$add** deyin.',
            'Type the address or choose from the ready-made sites, then tap **$add**.',
          ),
          t.onPhone(
            HelpScreen([
              HField(t('Site adresi', 'Site address'), site),
              HButton(add, hit: true),
            ], title: block),
          ),
        ),
      ],
      note: t(
        'Açık bir sekmedeki site kısa bir süre daha çalışabilir.',
        'A site in an open tab may keep working for a short while.',
      ),
      related: ['guard-pass', 'guard-allow-only', 'site-time'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-allow-only',
      title: t(
        'Yalnız izin verdiğim siteleri açmak',
        'Allowing only the sites I choose',
      ),
      intro: t(
        'İzinli siteler açılır, geri kalan her site kapanır.',
        'Allowed sites open and every other site is blocked.',
      ),
      words: t('beyaz liste izinli çocuk', 'whitelist allowlist child'),
      steps: [
        open,
        tab(sites),
        HelpStep.phone(
          t(
            'Önce **${t('İzinli site ekle', 'Add allowed site')}** ile açık kalacak siteleri ekleyin.',
            'First use **Add allowed site** for the sites that should stay open.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(site, icon: Icons.public),
              HRow(
                t('İzinli site ekle', 'Add allowed site'),
                icon: Icons.add,
                hit: true,
              ),
            ], title: sites),
          ),
        ),
        HelpStep.phone(
          t(
            '**$modes** altında **$onlyAllowed** seçin.',
            'Under **$modes** choose **$onlyAllowed**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(blockedList),
              HRow(onlyAllowed, selected: true, hit: true),
            ], title: sites),
          ),
        ),
      ],
      note: t(
        'İnternet kullanan bazı programlar da çalışmayabilir.',
        'Some programs that use the internet may stop working too.',
      ),
      related: ['guard-block', 'guard-pass'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-pass',
      title: t(
        'Bir siteye süreli izin vermek',
        'Opening a site for a limited time',
      ),
      intro: t(
        'Süre dolunca eski kurallar kendiliğinden geri gelir.',
        'When time is up the previous rules come back by themselves.',
      ),
      words: t('geçici aç dakika bir saat', 'temporary open minutes hour'),
      steps: [
        open,
        HelpStep.phone(
          t('**$pass** düğmesine dokunun.', 'Tap **$pass**.'),
          t.onPhone(
            HelpScreen([
              HText(blockedList),
              HPair(HButton(pass, hit: true), HButton(block, soft: true)),
            ], title: guard),
          ),
        ),
        HelpStep.phone(
          t(
            'Siteyi seçin ve süreye dokunun. İzin hemen başlar.',
            'Choose the site and tap a time. It starts right away.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(site, icon: Icons.public, selected: true),
              HRow(t('30 dakika', '30 min'), hit: true),
              HRow(t('1 saat', '1 h')),
            ], title: pass),
          ),
        ),
      ],
      note: t(
        'Aynı yerden bir siteyi kısa süreliğine kapatabilirsiniz de.',
        'You can also block a site for a short time from the same place.',
      ),
      related: ['guard-hours', 'guard-block'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-hours',
      title: t('Haftalık saat koymak', 'Setting weekly hours'),
      intro: t(
        'Siteler seçtiğiniz gün ve saatlerde kendiliğinden kapanır. Örneğin uyku saatinde.',
        'Sites are blocked by themselves on the days and hours you choose, such as at bedtime.',
      ),
      words: t('uyku gece zamanla program', 'sleep night schedule'),
      steps: [
        open,
        tab(time),
        HelpStep.phone(
          t(
            '**${t('Saat ekle', 'Add hours')}** satırına dokunun.',
            'Tap **Add hours**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(t('Haftalık saatler', 'Weekly hours')),
              HRow(t('Saat ekle', 'Add hours'), icon: Icons.add, hit: true),
            ], title: time),
          ),
        ),
        HelpStep.phone(
          t(
            'Günleri, başlangıcı, bitişi ve ne olacağını seçip **$save** deyin.',
            'Choose the days, start, end and what happens, then tap **$save**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t('Başlangıç', 'Start'), end: '21:30'),
              HRow(t('Bitiş', 'End'), end: '07:00'),
              HButton(save, hit: true),
            ], title: t('Saat kuralı', 'Hours rule')),
          ),
        ),
      ],
      note: t(
        'Süreli izin verirseniz o süre boyunca saat kuralı beklemeye alınır.',
        'A timed pass puts the hours rule on hold while it lasts.',
      ),
      related: ['guard-pass', 'allowed-hours'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-person',
      title: t(
        'Kişiye ayrı kural koymak',
        'Setting separate rules for a person',
      ),
      intro: t(
        'Aynı bilgisayarı kullananların siteleri farklı olabilir. Yalnız bilgisayarda çalışır.',
        'People sharing a computer can have different sites. This works on computers only.',
      ),
      words: t('profil çocuk hesap ayrı', 'profile child account separate'),
      steps: [
        open,
        tab(people),
        HelpStep.phone(
          t(
            '**${t('Kişi ekle', 'Add person')}** satırına dokunup kişiyi seçin.',
            'Tap **Add person** and choose the person.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t('Kişi ekle', 'Add person'), icon: Icons.add, hit: true),
              HRow(t('Geri kalan herkes', 'Everyone else')),
            ], title: people),
          ),
        ),
        HelpStep.phone(
          t(
            'O kişinin kipini ve sitelerini ayarlayın.',
            'Set the mode and sites for that person.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(t('Kip', 'Mode')),
              HRow(blockedList, selected: true, hit: true),
              HRow(block, icon: Icons.add),
            ], title: person),
          ),
        ),
      ],
      note: t(
        'Ötekilere **${t('Geri kalan herkes', 'Everyone else')}** kuralları uygulanır.',
        'The rules under **Everyone else** apply to the others.',
      ),
      related: ['guard-block', 'add-person'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-share',
      title: t(
        'Kuralları başka cihaza yollamak',
        'Sending the rules to another device',
      ),
      intro: t(
        'Bir cihazda yaptığınız değişiklik seçtiğiniz öteki cihazlara da gider.',
        'A change you make on one device also goes to the others you choose.',
      ),
      words: t('ortak kopyala iki cihaz aynı', 'shared copy two devices same'),
      steps: [
        open,
        tab(manage),
        HelpStep.phone(
          t(
            '**${t('Ortak kurallar', 'Shared rules')}** altında **${t('Aynı kuralları alacak cihaz ekle', 'Add a device that gets the same rules')}** satırına dokunun.',
            'Under **Shared rules** tap **Add a device that gets the same rules**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(t('Ortak kurallar', 'Shared rules')),
              HRow(
                t(
                  'Aynı kuralları alacak cihaz ekle',
                  'Add a device that gets the same rules',
                ),
                hit: true,
              ),
            ], title: manage),
          ),
        ),
        HelpStep.phone(
          t(
            'Cihazı seçin. Şimdiki kuralları da yollamak isterseniz **${t('Bugünkü kuralları da gönder', 'Send the current rules too')}** seçin.',
            'Choose the device. Pick **Send the current rules too** if you want them there as well.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t.otherPc, icon: Icons.computer, selected: true),
              HRow(
                t('Bugünkü kuralları da gönder', 'Send the current rules too'),
                on: true,
                hit: true,
              ),
            ], title: t('Hangi cihaz?', 'Which device?')),
          ),
        ),
      ],
      note: t(
        'O cihazda da Güvenlik ağı kurulu ve yöneticisi bu telefon olmalı.',
        'That device also needs Network Guard, with this phone as its manager.',
      ),
      related: ['guard-manager', 'guard-person'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-backup',
      title: t('Yedek yönetici seçmek', 'Choosing a backup manager'),
      intro: t(
        'Yedek de kuralları görür ve değiştirir. Telefonunuz kaybolursa görevi devralır.',
        'The backup also sees and changes the rules. It takes over if your phone is lost.',
      ),
      words: t('ikinci telefon kayıp devral', 'second phone lost take over'),
      steps: [
        open,
        HelpStep.phone(
          t(
            '**$manage** başlığında **$managers** satırına dokunun.',
            'Under **$manage** tap **$managers**.',
          ),
          t.onPhone(HelpScreen([HRow(managers, hit: true)], title: manage)),
        ),
        HelpStep.phone(
          t(
            'İkinci cihazın seçeneklerinden **$makeBackup** deyin.',
            'In the options of the second device choose **$makeBackup**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone),
              HRow(t('Tablet', 'Tablet'), icon: Icons.tablet_android),
              HButton(makeBackup, soft: true, hit: true),
            ], title: managers),
          ),
        ),
      ],
      related: ['guard-manager', 'lost-phone'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-log',
      title: t('Engellenen denemelere bakmak', 'Viewing blocked attempts'),
      intro: t(
        'Son 24 saatte kapatılan siteler listelenir. Açılan siteler kaydedilmez.',
        'Sites blocked in the last 24 hours are listed. Sites that opened aren’t recorded.',
      ),
      words: t('kayıt günlük neden kapalı', 'log history why blocked'),
      steps: [
        open,
        HelpStep.phone(
          t(
            '**${t('Listeyi aç', 'Open the list')}** düğmesine dokunun.',
            'Tap **Open the list**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(
                t(
                  'Son 24 saatte engellenen denemeler',
                  'Blocked attempts in the last 24 hours',
                ),
              ),
              HRow(site, end: '4'),
              HButton(t('Listeyi aç', 'Open the list'), soft: true, hit: true),
            ], title: summary),
          ),
        ),
        HelpStep.phone(
          t(
            'Yanlışlıkla kapanan bir site varsa **${t('İzin ver', 'Allow')}** deyin.',
            'If a site was blocked by mistake, tap **Allow**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(site, icon: Icons.public),
              HButton(t('İzin ver', 'Allow'), hit: true),
            ], title: t('Engellenen denemeler', 'Blocked attempts')),
          ),
        ),
      ],
      note: t(
        'Bir program arka planda da sormuş olabilir. Listede olması kişinin siteyi açtığını göstermez.',
        'A program may have asked in the background. Being listed doesn’t mean the person opened the site.',
      ),
      related: ['guard-block', 'weekly-summary'],
      go: go,
    ),
    HelpTopic(
      id: 'guard-remove',
      title: t('Güvenlik ağını kaldırmak', 'Removing Network Guard'),
      intro: t(
        'Kurallar silinir ve bütün siteler açılır.',
        'The rules are deleted and all sites open.',
      ),
      words: t('sil kapat iptal', 'delete uninstall turn off'),
      steps: [
        local(HelpScreen([HRow(guard, hit: true)], title: l.settingsAccessPc)),
        HelpStep.pc(
          t(
            '**${l.guardRemove}** satırında **${l.guardRemoveYes}** düğmesine basıp onaylayın.',
            'Next to **${l.guardRemove}** press **${l.guardRemoveYes}** and confirm.',
          ),
          t.onPc(
            HelpScreen([
              HText(l.guardRemove),
              HButton(l.guardRemoveYes, hit: true),
            ], title: guard),
          ),
          tag: t.controlled,
        ),
      ],
      note: t(
        'Uzaktan Kontrol kurulu kalır. Yönetici telefona haber gider.',
        'Remote Control stays installed. The manager phone is notified.',
      ),
      related: ['guard-install', 'uninstall'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
  ];
}
