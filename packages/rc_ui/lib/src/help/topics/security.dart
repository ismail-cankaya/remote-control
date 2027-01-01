import 'package:material_ui/material_ui.dart';

import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> securityTopics(HelpText t) {
  final l = t.l;
  const access = HelpGo.settings(SettingsSection.access, only: HelpAt.pc);
  const devices = HelpGo.settings(SettingsSection.devices, only: HelpAt.phone);
  const look = HelpGo.settings(SettingsSection.look);
  const app = HelpGo.settings(SettingsSection.app);

  /// İlk adım: telefonda Ayarlar → Cihazlar → bilgisayar, orada [row].
  HelpStep device(String row, {bool? on}) => HelpStep.phone(
    t(
      'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçip **$row** satırına dokunun.',
      'In Settings under **${l.devicesTitle}** choose the computer and tap **$row**.',
    ),
    t.onPhone(HelpScreen([HRow(row, on: on, hit: true)], title: t.pcName)),
  );

  /// Ayarlar'ın iki cihazda da aynı olan bir bölümü.
  HelpStep both(String section, String before) => HelpStep.both(
    t(
      'Ayarlar’da **$section** bölümünü açın.',
      'Open **$section** in Settings.',
    ),
    HelpScene(
      t.settings(section, before: [before]),
      t.settings(section, before: [before]),
    ),
  );

  return [
    HelpTopic(
      id: 'fingerprint',
      title: t('Parmak iziyle onaylamak', 'Approving with your fingerprint'),
      intro: t(
        'Korunan işlemlerde Windows parolası yerine parmak iziniz sorulur.',
        'Protected actions ask for your fingerprint instead of the Windows password.',
      ),
      words: t('parola şifre biyometri', 'password passcode biometric'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.settingsApp}** bölümünden **${l.fingerTitle}** sayfasını açın.',
            'In Settings under **${l.settingsApp}** open **${l.fingerTitle}**.',
          ),
          t.onPhone(
            HelpScreen([HRow(l.fingerTitle, hit: true)], title: l.settingsApp),
          ),
        ),
        HelpStep.phone(
          t(
            'Parmak izi veya telefon şifresi seçeneğini ya da **${l.fingerOnly}** seçeneğini seçin.',
            'Choose fingerprint or phone passcode, or **${l.fingerOnly}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.fingerOff),
              HRow(l.fingerAny, selected: true, hit: true),
              HRow(l.fingerOnly),
            ], title: l.fingerTitle),
          ),
        ),
        HelpStep.phone(
          t(
            'Bilgisayarın yanındaki **${l.fingerOpen}** düğmesine dokunup parolayı bir kez girin.',
            'Tap **${l.fingerOpen}** next to the computer and enter the password once.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(l.fingerComputers),
              HRow(t.pcName, icon: Icons.computer),
              HButton(l.fingerOpen, hit: true),
            ], title: l.fingerTitle),
          ),
        ),
      ],
      note: t(
        'Telefonunuzun şifresini bilen biri varsa **${l.fingerOnly}** seçin.',
        'If someone knows your phone passcode, choose **${l.fingerOnly}**.',
      ),
      related: ['admin-mode', 'lost-phone'],
      go: const HelpGo.settings(SettingsSection.app, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'admin-mode',
      title: t('Yönetici Modu’nu açmak', 'Opening Admin Mode'),
      intro: t(
        'Ayar değiştirmek ve yönetici pencerelerini kontrol etmek için gerekir.',
        'It’s needed to change settings and to control administrator windows.',
      ),
      words: t('yetki parola windows uac', 'permission password windows uac'),
      steps: [
        device(l.adminMode, on: false),
        HelpStep.phone(
          t(
            'Windows parolanızı girin ya da parmak izinizle onaylayın.',
            'Enter your Windows password or approve with your fingerprint.',
          ),
          t.onPhone(
            HelpScreen([
              HField(l.elevationPasswordLabel, '••••••'),
              HButton(l.elevationConfirm, hit: true),
            ], title: l.adminMode),
          ),
        ),
        HelpStep.phone(
          t(
            'Açıkken cihaz sayfasının üstünde bir kalkan görünür. İşiniz bitince aynı yerden kapatın.',
            'While it’s on, a shield shows at the top of the device page. Turn it off in the same place when you’re done.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.shield_outlined),
              HRow(l.adminMode, on: true, hit: true),
            ], title: t.pcName),
          ),
        ),
      ],
      note: t(
        'Kullanmazsanız 10 dakika sonra kapanır. PIN parola yerine geçmez.',
        'It closes after 10 minutes without use. A PIN doesn’t work as the password.',
      ),
      related: ['fingerprint', 'strict-mode', 'audit-log'],
      go: devices,
    ),
    HelpTopic(
      id: 'settings-lock',
      title: t(
        'Uygulamanın ayarlarını kilitlemek',
        'Locking the app’s settings',
      ),
      intro: t(
        'Verdiğiniz cihazda uzaktan kontrol kapatılamaz ve eşleşmeler değişmez.',
        'On a device you hand over, remote control can’t be turned off and pairings can’t be changed.',
      ),
      words: t('ayar kilidi çocuk engelle', 'settings lock child block'),
      steps: [
        device(l.lockTitle),
        HelpStep.phone(
          t(
            'Kilitlenecek hesapları seçip **${l.lockAsk}** düğmesine dokunun.',
            'Choose the accounts to lock and tap **${l.lockAsk}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(l.lockAccounts),
              HRow(t('Deniz', 'Alex'), selected: true),
              HButton(l.lockAsk, hit: true),
            ], title: l.lockTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Bilgisayarda Uzaktan Kontrol’ü açın ve 10 dakika içinde ebeveyn parolasıyla onaylayın.',
            'Open Remote Control on the computer and approve with the parent password within 10 minutes.',
          ),
          t.onPc(
            HelpScreen([
              HField(l.elevationParentLabel, '••••••'),
              HButton(l.elevationConfirm, hit: true),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        '**${l.lockWholeApp}** açılırsa o cihazda yalnız kilit ekranı görünür.',
        'With **${l.lockWholeApp}** on, that device only shows a lock screen.',
      ),
      related: ['ask-permission', 'recovery-code', 'hand-over'],
      go: devices,
    ),
    HelpTopic(
      id: 'ask-permission',
      title: t(
        'Kilitli cihazdan izin istemek',
        'Asking for permission on a locked device',
      ),
      intro: t(
        'Kilitli bir ayarı değiştirmek için yöneten cihazdan kısa süreli izin alınır.',
        'To change a locked setting, get short permission from the managing device.',
      ),
      words: t('kilit 10 dakika aç onay', 'lock 10 minutes open approve'),
      steps: [
        HelpStep.pc(
          t(
            'Kilitli ayara basın ve **${l.lockRequest}** deyin.',
            'Press the locked setting, then **${l.lockRequest}**.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.lock_outline),
              HButton(l.lockRequest, hit: true),
            ], centered: true),
            HelpScreen([HRow(l.lockAskingRow, icon: Icons.lock_outline)]),
            link: HelpLink.toRight,
          ),
          tag: t('Kilitli cihazda', 'On the locked device'),
        ),
        HelpStep.phone(
          t(
            'Yöneten telefonda bildirime dokunup **${l.lockPermit}** deyin.',
            'On the managing phone tap the notification and choose **${l.lockPermit}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText(l.lockAsking(t.pcName)),
              HButton(l.lockPermit, hit: true),
            ], title: l.lockTitle),
          ),
          tag: t.controlling,
        ),
        HelpStep.pc(
          t(
            'Ayarı değiştirin. Süre bitince kilit kendiliğinden döner.',
            'Change the setting. The lock comes back by itself when time is up.',
          ),
          t.onPc(
            const HelpScreen([
              HIcon(Icons.lock_open, size: 36),
              HText.big('10:00'),
            ], centered: true),
          ),
          tag: t('Kilitli cihazda', 'On the locked device'),
        ),
      ],
      related: ['settings-lock', 'recovery-code'],
    ),
    HelpTopic(
      id: 'recovery-code',
      title: t('Kurtarma kodunu kullanmak', 'Using the recovery code'),
      intro: t(
        'Kilidi yöneten telefon kaybolursa kilidi bu 12 haneli kod kaldırır.',
        'If the phone that manages the lock is lost, this 12-digit code removes the lock.',
      ),
      words: t('kayıp telefon kilit 12 hane', 'lost phone lock 12 digits'),
      steps: [
        device(l.lockTitle),
        HelpStep.phone(
          t(
            '**${l.lockCodeGet}** düğmesine dokunun, kodu kâğıda yazın ve güvenli bir yerde saklayın.',
            'Tap **${l.lockCodeGet}**, write the code on paper and keep it somewhere safe.',
          ),
          t.onPhone(
            HelpScreen([
              HText(l.lockCode),
              HButton(l.lockCodeGet, hit: true),
            ], title: l.lockTitle),
          ),
        ),
        HelpStep.both(
          t(
            'Gerekince kilitli cihazda kilitli bir ayarı açıp **${l.lockByCode}** deyin ve kodu girin.',
            'When you need it, open a locked setting on the locked device, choose **${l.lockByCode}** and enter the code.',
          ),
          t.onPc(
            HelpScreen([
              HText(l.lockByCode),
              HField(l.lockCodeLabel, '4182 0367 5921', hit: true),
            ], centered: true),
          ),
          tag: t('Kilitli cihazda', 'On the locked device'),
        ),
      ],
      note: t(
        'Kod bir kez gösterilir. Yeni kod alırsanız eskisi çalışmaz.',
        'The code is shown once. If you get a new one, the old one stops working.',
      ),
      related: ['settings-lock', 'lost-phone'],
      go: devices,
    ),
    HelpTopic(
      id: 'lost-phone',
      title: t(
        'Telefon kaybolursa ne yapmalı',
        'What to do if your phone is lost',
      ),
      intro: t(
        'Kaybolan telefonun bilgisayarınıza erişimini hemen kesin.',
        'Cut off the lost phone’s access to your computer right away.',
      ),
      words: t('çalındı kayıp erişim kes', 'stolen missing cut access'),
      steps: [
        t.accessOnPc(),
        HelpStep.pc(
          t(
            '**${l.pairedControllers}** listesinde telefonun yanındaki **${l.revokeAccess}** düğmesine basın.',
            'In **${l.pairedControllers}** press **${l.revokeAccess}** next to the phone.',
          ),
          t.onPc(
            HelpScreen([
              HRow(t.phoneName, icon: Icons.smartphone),
              HButton(l.revokeAccess, hit: true),
            ], title: l.pairedControllers),
          ),
        ),
        HelpStep.pc(
          t(
            'Eşli olduğu öteki bilgisayarlarda da aynısını yapın.',
            'Do the same on every other computer it was paired with.',
          ),
          t.onPcs(
            HelpScreen([HText(t.pcName, center: true)], centered: true),
            HelpScreen([HText(t.otherPc, center: true)], centered: true),
          ),
        ),
      ],
      note: t(
        'Ayar kilidini o telefon yönetiyorsa kilidi kurtarma kodu ya da ebeveyn parolası açar.',
        'If that phone managed the settings lock, the recovery code or parent password opens it.',
      ),
      related: ['revoke', 'recovery-code', 'guard-backup'],
      go: access,
    ),
    HelpTopic(
      id: 'strict-mode',
      title: t('Sıkı modu açmak', 'Turning on strict mode'),
      intro: t(
        'Uzaktan yapılan her işlem Yönetici Modu ister. Telefonunuz başkasının eline geçse de bilgisayar korunur.',
        'Every remote action needs Admin Mode, so the computer stays safe if someone gets your phone.',
      ),
      words: t(
        'koruma güvenlik parola her işlem',
        'protection security password',
      ),
      steps: [
        t.accessOnPc(),
        HelpStep.pc(
          t(
            '**${l.advancedPermissions}** altında **${l.strictMode}** anahtarını açın.',
            'Under **${l.advancedPermissions}** turn on **${l.strictMode}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.strictMode, on: true, hit: true),
            ], title: l.advancedPermissions),
          ),
        ),
        HelpStep.phone(
          t(
            'Telefonda bir işlem yapmadan önce **${l.adminModeOpen}** deyin.',
            'On the phone choose **${l.adminModeOpen}** before doing anything.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.lock_outline),
              HButton(l.adminModeOpen, hit: true),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        'Ana ekran kısayolları ve otomatik fotoğraf yedeği bu sürede çalışmaz.',
        'Home screen shortcuts and automatic photo backup don’t work while it’s on.',
      ),
      related: ['admin-mode', 'fingerprint'],
      go: access,
    ),
    HelpTopic(
      id: 'audit-log',
      title: t(
        'Kim ne yapmış, günlüğe bakmak',
        'Checking the log to see who did what',
      ),
      intro: t(
        'Korunan işlemler ve parola denemeleri tarihiyle listelenir.',
        'Protected actions and password attempts are listed with their dates.',
      ),
      words: t('denetim kayıt geçmiş', 'audit record history'),
      steps: [
        device(l.auditTitle),
        HelpStep.phone(
          t(
            'Yönetici Modu kapalıysa parolanızı ya da parmak izinizi verin.',
            'If Admin Mode is off, give your password or fingerprint.',
          ),
          t.onPhone(
            const HelpScreen([
              HIcon(Icons.fingerprint, size: 48),
            ], centered: true),
          ),
        ),
        HelpStep.phone(
          t(
            'Cihaza, sonuca ya da tarihe göre süzün.',
            'Filter by device, result or date.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.auditAllDevices, hit: true),
              HRow(l.auditAllResults),
              HRow(l.auditAllDates),
            ], title: l.auditTitle),
          ),
        ),
      ],
      note: t(
        'Kayıtlar 180 gün saklanır. Parola ve mesaj metni yazılmaz.',
        'Entries are kept for 180 days. Passwords and message text aren’t recorded.',
      ),
      related: ['admin-mode', 'revoke'],
      go: devices,
    ),
    HelpTopic(
      id: 'remote-settings',
      title: t(
        'Bilgisayarın ayarlarını uzaktan değiştirmek',
        'Changing the computer’s settings remotely',
      ),
      intro: t(
        'Pano paylaşımı, Bluetooth ve eşleşmiş cihazlar gibi ayarlar telefondan değişir.',
        'Change settings such as clipboard sharing, Bluetooth and paired devices from the phone.',
      ),
      words: t(
        'uzak ayar pano bluetooth',
        'remote setting clipboard bluetooth',
      ),
      steps: [
        device(l.adminMode, on: false),
        HelpStep.phone(
          t(
            'Aynı sayfada **${l.remotePcSettings}** altındaki ayarı değiştirin.',
            'On the same page change the setting under **${l.remotePcSettings}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(l.remotePcSettings),
              const HRow('Bluetooth', on: true, hit: true),
              HRow(l.elevationIdle, end: l.elevationIdleMinutes(10)),
            ], title: t.pcName),
          ),
        ),
      ],
      note: t(
        'Sıkı mod gibi bazı güvenlik ayarları yalnız bilgisayarın başında değişir.',
        'Some security settings, such as strict mode, can only be changed at the computer.',
      ),
      related: ['admin-mode', 'strict-mode'],
      go: devices,
    ),
    HelpTopic(
      id: 'language-theme',
      title: t('Dili ve temayı değiştirmek', 'Changing the language and theme'),
      intro: t(
        'Her cihazın dili ve görünümü ayrıdır.',
        'Each device has its own language and look.',
      ),
      words: t(
        'ingilizce türkçe karanlık aydınlık renk görünüm',
        'english turkish dark light color appearance',
      ),
      steps: [
        both(l.settingsLook, l.devicesTitle),
        HelpStep.both(
          t(
            '**${l.lookMode}** ve **${l.lookTheme}** altından görünümü, **${l.lookLanguage}** altından dili seçin.',
            'Choose the look under **${l.lookMode}** and **${l.lookTheme}**, and the language under **${l.lookLanguage}**.',
          ),
          HelpScene(
            HelpScreen([
              HText.muted(l.lookMode),
              HRow(l.lookDark, selected: true, hit: true),
            ], title: l.settingsLook),
            HelpScreen([
              HText.muted(l.lookLanguage),
              const HRow('Türkçe', selected: true, hit: true),
              const HRow('English'),
            ], title: l.settingsLook),
          ),
        ),
      ],
      related: ['start-page'],
      go: look,
    ),
    HelpTopic(
      id: 'start-page',
      title: t('Başlangıç sayfasını seçmek', 'Choosing the start page'),
      intro: t(
        'Uygulama cihaz listesiyle ya da son kullandığınız cihazla açılır.',
        'The app opens with the device list or the last device you used.',
      ),
      words: t('açılış ilk sayfa son cihaz', 'startup first page last device'),
      steps: [
        both(l.settingsApp, l.settingsLook),
        HelpStep.both(
          t(
            '**${l.startPageTitle}** için **${l.startPageDevices}** ya da **${l.startPageLast}** seçin.',
            'For **${l.startPageTitle}** choose **${l.startPageDevices}** or **${l.startPageLast}**.',
          ),
          HelpScene(
            HelpScreen([
              HText.muted(l.startPageTitle),
              HRow(l.startPageDevices),
              HRow(l.startPageLast, selected: true, hit: true),
            ], title: l.settingsApp),
            HelpScreen([
              HText.muted(l.startPageTitle),
              HRow(l.startPageDevices),
              HRow(l.startPageLast, selected: true, hit: true),
            ], title: l.settingsApp),
          ),
        ),
      ],
      related: ['start-with-windows', 'language-theme'],
      go: app,
    ),
    HelpTopic(
      id: 'start-with-windows',
      title: t('Windows açılınca başlatmak', 'Starting with Windows'),
      intro: t(
        'Uygulama pencere açmadan, saatin yanında başlar.',
        'The app starts next to the clock without opening a window.',
      ),
      words: t('otomatik açılış başlangıç', 'automatic startup boot'),
      steps: [
        HelpStep.pc(
          t(
            'Ayarlar’da **${l.settingsApp}** bölümünü açın.',
            'Open **${l.settingsApp}** in Settings.',
          ),
          t.onPc(t.settings(l.settingsApp, before: [l.settingsLook])),
        ),
        HelpStep.pc(
          t(
            '**${l.startWithWindows}** anahtarını açın.',
            'Turn on **${l.startWithWindows}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.startWithWindows, on: true, hit: true),
            ], title: l.settingsApp),
          ),
        ),
      ],
      note: t(
        'Anahtar açılmıyorsa önce bir telefonla bildirimleri ya da pano eşitlemeyi açın.',
        'If you can’t turn it on, first turn on notifications or clipboard sync with a phone.',
      ),
      related: ['start-page', 'mirror-notifications'],
      go: const HelpGo.settings(SettingsSection.app, only: HelpAt.pc),
    ),
  ];
}
