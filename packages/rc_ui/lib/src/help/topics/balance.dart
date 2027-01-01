import 'package:digital_balance_ui/digital_balance_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> balanceTopics(HelpText t) {
  final l = t.l;
  final b = balanceL10nOf(l.localeName);
  final name = t('Deniz', 'Alex');
  final game = t('Oyun', 'Game');
  final quarter = b.giveTime(b.balanceMinutes(15));
  const go = HelpGo.device(DeviceSection.balance);

  HelpScreen person(List<HelpItem> items) => HelpScreen(items, title: name);
  HelpScene onPerson(List<HelpItem> items) => t.onPhone(person(items));

  /// İlk adım: telefonda Dijital denge'den kişiyi seçmek.
  final choose = HelpStep.phone(
    t(
      'Bilgisayarı açın, **${l.sectionBalance}** bölümüne girin ve kişiyi seçin.',
      'Open the computer, go to **${l.sectionBalance}** and choose the person.',
    ),
    t.onPhone(
      HelpScreen([
        HRow(name, icon: Icons.person_outline, hit: true),
        HRow(b.balanceKidAdd, icon: Icons.add),
      ], title: l.sectionBalance),
    ),
  );

  /// Kişinin sayfasından Diğer ayarlar'a, oradan [section] sayfasına.
  HelpStep more(String section) => HelpStep.phone(
    t(
      '**${b.personMore}** sayfasında **$section** kutusuna dokunun.',
      'Open **${b.personMore}** and tap **$section**.',
    ),
    onPerson([HRow(b.personMore, icon: Icons.tune), HRow(section, hit: true)]),
  );

  /// Dijital denge'nin Genel ayarlar sayfasında [row].
  HelpStep general(String row) => HelpStep.phone(
    t(
      '**${l.sectionBalance}** bölümünün altındaki **${b.generalTitle}** sayfasında **$row** satırına dokunun.',
      'At the bottom of **${l.sectionBalance}** open **${b.generalTitle}** and tap **$row**.',
    ),
    t.onPhone(HelpScreen([HRow(row, hit: true)], title: b.generalTitle)),
  );

  return [
    HelpTopic(
      id: 'balance-install',
      title: t('Dijital dengeyi kurmak', 'Installing Digital balance'),
      intro: t(
        'Süre koyacağınız bilgisayara bir kez kurulur.',
        'You install it once, on the computer where you want time limits.',
      ),
      words: t(
        'ekran süresi sınır kurulum eklenti',
        'screen time limit setup add-on',
      ),
      steps: [
        t.accessOnPc(),
        HelpStep.pc(
          t(
            '**${l.sectionBalance}** sayfasında **${b.setupInstall}** düğmesine basın.',
            'On the **${l.sectionBalance}** page press **${b.setupInstall}**.',
          ),
          t.onPc(
            HelpScreen([
              HText.muted(b.setupAbsent),
              HButton(b.setupInstall, hit: true),
            ], title: l.sectionBalance),
          ),
        ),
        HelpStep.pc(
          t(
            'Windows izin isteyince {{Evet}} deyin.',
            'Choose {{Yes}} when Windows asks for permission.',
          ),
          t.onPc(
            HelpScreen([
              const HIcon(Icons.shield_outlined),
              HButton(t('Evet', 'Yes'), hit: true),
            ], centered: true),
          ),
        ),
        HelpStep.phone(
          t(
            'Artık telefonunuzda bilgisayarın **${l.sectionBalance}** bölümü açılır.',
            'Now the computer’s **${l.sectionBalance}** section opens on your phone.',
          ),
          t.onPhone(t.sections(l.sectionBalance, before: [l.panelFilesTab])),
        ),
      ],
      note: t(
        'Telefondan kurulamaz. Kurmak hiç kimseye sınır koymaz.',
        'It can’t be installed from the phone. Installing it doesn’t limit anyone.',
      ),
      related: ['add-person', 'balance-remove'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
    HelpTopic(
      id: 'add-person',
      title: t('Kişi eklemek', 'Adding a person'),
      intro: t(
        'Her kişinin süresi ve kuralları ayrıdır.',
        'Each person has their own time and rules.',
      ),
      words: t('çocuk profil hesap yaş', 'child profile account age'),
      steps: [
        HelpStep.phone(
          t(
            '**${l.sectionBalance}** bölümünde **${b.balanceKidAdd}** satırına dokunun.',
            'In **${l.sectionBalance}** tap **${b.balanceKidAdd}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(b.supervised),
              HRow(b.balanceKidAdd, icon: Icons.add, hit: true),
            ], title: l.sectionBalance),
          ),
        ),
        HelpStep.phone(
          t(
            'Adını yazın. Yaş aralığı seçerseniz günlük süre önerilir.',
            'Type their name. If you choose an age range, a daily time is suggested.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.balanceKidName, name, hit: true),
              HText.muted(b.balanceKidAge),
            ], title: b.balanceKidAdd),
          ),
        ),
        HelpStep.phone(
          t(
            'Kendi Windows hesabı varsa onu da seçin ve **${b.balanceSave}** düğmesine dokunun.',
            'If they have their own Windows account, choose it too and tap **${b.balanceSave}**.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.balanceKidName, name),
              HRow(name, icon: Icons.person_outline, selected: true),
              HButton(b.balanceSave, hit: true),
            ], title: b.balanceKidAdd),
          ),
        ),
      ],
      note: t(
        'Değişiklik yaparken parola ya da parmak iziniz sorulabilir.',
        'You may be asked for a password or your fingerprint when you change something.',
      ),
      related: ['daily-time', 'hand-over'],
      go: go,
    ),
    HelpTopic(
      id: 'daily-time',
      title: t('Günlük süre koymak', 'Setting a daily time limit'),
      intro: t(
        'Kişinin bilgisayarı günde ne kadar kullanacağını seçersiniz.',
        'Choose how long a person can use the computer each day.',
      ),
      words: t('sınır ekran süresi saat limit', 'limit screen time hours'),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.personSetLimit}** düğmesine dokunun. Sınırı varsa **${b.timeGroup}** satırından değiştirin.',
            'Tap **${b.personSetLimit}**. If they already have a limit, change it under **${b.timeGroup}**.',
          ),
          onPerson([HButton(b.personSetLimit, hit: true)]),
        ),
        HelpStep.phone(
          t(
            'Saat ve dakikayı seçip **${b.balanceSave}** düğmesine dokunun.',
            'Choose the hours and minutes, then tap **${b.balanceSave}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.big(b.balanceHoursMinutes(1, 30)),
              HRow(b.balanceDaysWeek, selected: true),
              HButton(b.balanceSave, hit: true),
            ], title: b.timeGroup),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.balanceActionLabel}** satırında ne olacağını seçin. Ekran kararabilir, kilitlenebilir ya da yalnız uyarı çıkar.',
            'Under **${b.balanceActionLabel}** choose what happens. The screen can go black, lock or only show a warning.',
          ),
          onPerson([
            HRow(b.timeGroup, end: b.balanceHoursMinutes(1, 30)),
            HRow(b.balanceActionLabel, end: b.balanceActionDim, hit: true),
          ]),
        ),
      ],
      note: t(
        'Süre, bilgisayar açık ve kilitsizken işler. 5 dakika dokunulmaz ve ses çalmazsa durur.',
        'Time runs while the computer is on and unlocked. It stops after 5 minutes without input or sound.',
      ),
      related: ['allowed-hours', 'give-time', 'app-time'],
      go: go,
    ),
    HelpTopic(
      id: 'allowed-hours',
      title: t('Kullanım saatlerini ayarlamak', 'Setting allowed hours'),
      intro: t(
        'Bilgisayar yalnız seçtiğiniz saatlerde kullanılır. Günlük süre yine geçerlidir.',
        'The computer can only be used during the hours you choose. The daily limit still applies.',
      ),
      words: t('gece uyku okul zaman', 'night bedtime school time'),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.balanceHoursTitle}** satırına dokunun.',
            'Tap **${b.balanceHoursTitle}**.',
          ),
          onPerson([HRow(b.timeGroup), HRow(b.balanceHoursTitle, hit: true)]),
        ),
        HelpStep.phone(
          t(
            'Günü seçip **${b.hoursTimed}** deyin ve başlangıçla bitişi ayarlayın.',
            'Choose a day, tap **${b.hoursTimed}** and set the start and end.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.hoursTimed, selected: true, hit: true),
              HRow(b.balanceFrom, end: '16:00'),
              HRow(b.balanceTo, end: '20:30'),
            ], title: b.balanceHoursTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.hoursCopy}** ile öteki günlere de koyun, sonra **${b.balanceSave}** düğmesine dokunun.',
            'Use **${b.hoursCopy}** for the other days, then tap **${b.balanceSave}**.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(b.hoursCopy, soft: true),
              HButton(b.balanceSave, hit: true),
            ], title: b.balanceHoursTitle),
          ),
        ),
      ],
      related: ['close-day', 'daily-time', 'homework'],
      go: go,
    ),
    HelpTopic(
      id: 'close-day',
      title: t(
        'Bir günü tamamen kapatmak',
        'Blocking the computer for a whole day',
      ),
      intro: t(
        'Seçtiğiniz gün bilgisayar hiç kullanılamaz.',
        'The computer can’t be used at all on the day you choose.',
      ),
      words: t('yasak pazar hafta', 'ban sunday week'),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.balanceHoursTitle}** sayfasında günü seçip **${b.hoursClosed}** deyin.',
            'Under **${b.balanceHoursTitle}** choose the day and tap **${b.hoursClosed}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.hoursFree),
              HRow(b.hoursTimed),
              HRow(b.hoursClosed, selected: true, hit: true),
            ], title: b.balanceHoursTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.balanceSave}** düğmesine dokunun.',
            'Tap **${b.balanceSave}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText(b.hoursClosedNote),
              HButton(b.balanceSave, hit: true),
            ], title: b.balanceHoursTitle),
          ),
        ),
      ],
      note: t(
        'Haftanın en az bir günü açık kalmalı.',
        'At least one day of the week must stay open.',
      ),
      related: ['allowed-hours', 'pause-now'],
      go: go,
    ),
    HelpTopic(
      id: 'give-time',
      title: t('Ek süre vermek', 'Giving extra time'),
      intro: t(
        'Verdiğiniz süre yalnız bugün için geçerlidir.',
        'The time you give is for today only.',
      ),
      words: t('uzat dakika ekle fazla', 'extend minutes add more'),
      steps: [
        choose,
        HelpStep.phone(
          t('{{$quarter}} düğmesine dokunun.', 'Tap {{$quarter}}.'),
          onPerson([
            HText.big(b.balanceMinutes(5)),
            HPair(
              HButton(quarter, hit: true),
              HButton(b.quickPauseShort, soft: true),
            ),
          ]),
        ),
        HelpStep.phone(
          t(
            'Daha uzun bir süre için **${b.quickGiveOther}** yazısına dokunup seçin.',
            'For a longer time tap **${b.quickGiveOther}** and choose.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.balanceMinutes(30)),
              HRow(b.balanceHours(1), hit: true),
              HRow(b.giveCustom),
            ], title: b.quickGiveOther),
          ),
        ),
      ],
      related: ['answer-request', 'daily-time', 'tasks'],
      go: go,
    ),
    HelpTopic(
      id: 'answer-request',
      title: t('Süre isteğini yanıtlamak', 'Answering a request for more time'),
      intro: t(
        'Süresi biten kişi bilgisayardan ek süre ister, istek telefonunuza gelir.',
        'When time runs out the person asks for more on the computer, and your phone gets the request.',
      ),
      words: t('bildirim izin istek', 'notification permission request'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.devicesTitle}** bölümünde bilgisayarı seçip **${l.pcAlertAsk}** anahtarını açın.',
            'In Settings under **${l.devicesTitle}** choose the computer and turn on **${l.pcAlertAsk}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.pcAlertAsk, on: true, hit: true),
            ], title: t.pcName),
          ),
        ),
        HelpStep.pc(
          t(
            'Bilgisayardaki kişi **${b.balanceAskMore}** düğmesine basar.',
            'The person at the computer presses **${b.balanceAskMore}**.',
          ),
          HelpScene(
            HelpScreen([
              HText(b.balanceOver),
              HButton(b.balanceAskMore, hit: true),
            ], centered: true),
            HelpScreen([
              HRow(b.balanceAsking(name), icon: Icons.notifications_outlined),
            ]),
            link: HelpLink.toRight,
          ),
        ),
        HelpStep.phone(
          t(
            'Bildirime dokunun. Süreyi seçin ya da **${b.balanceDeny}** deyin.',
            'Tap the notification. Choose a time or tap **${b.balanceDeny}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText(b.balanceAsking(name)),
              HPair(
                HButton(b.balanceDeny, soft: true),
                HButton(b.askGive, hit: true),
              ),
            ], title: l.sectionBalance),
          ),
        ),
      ],
      related: ['give-time', 'pc-alerts'],
      go: const HelpGo.settings(SettingsSection.devices, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'pause-now',
      title: t('Ekranı hemen kilitlemek', 'Locking the screen right away'),
      intro: t(
        'Yemek ya da ders için bilgisayarı durdurursunuz. Bu sırada süre işlemez.',
        'Pause the computer for dinner or homework. Time doesn’t run meanwhile.',
      ),
      words: t('durdur duraklat karart şimdi', 'stop pause black now'),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.quickPauseShort}** düğmesine dokunun. Bilgisayarın ekranı kararır.',
            'Tap **${b.quickPauseShort}**. The computer’s screen goes black.',
          ),
          HelpScene(
            HelpScreen([
              const HIcon(Icons.lock_outline),
              HText(b.quickPaused, center: true),
            ], centered: true),
            person([
              HPair(
                HButton(quarter, soft: true),
                HButton(b.quickPauseShort, hit: true),
              ),
            ]),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.phone(
          t(
            'Yeniden açmak için **${b.quickResume}** düğmesine dokunun.',
            'Tap **${b.quickResume}** to open it again.',
          ),
          onPerson([
            HText.muted(b.quickPausedHint),
            HButton(b.quickResume, hit: true),
          ]),
        ),
      ],
      note: t('Açık programlar kapanmaz.', 'Open programs aren’t closed.'),
      related: ['close-day', 'lock-sleep'],
      go: go,
    ),
    HelpTopic(
      id: 'app-time',
      title: t('Uygulamaya süre koymak', 'Limiting an app'),
      intro: t(
        'Örneğin bir oyun günde en çok bir saat açık kalır. Süre yalnız uygulama öndeyken sayılır.',
        'For example, a game can be used for one hour a day. Time only counts while the app is in front.',
      ),
      words: t('oyun program sınır kategori', 'game program limit category'),
      steps: [
        choose,
        HelpStep.phone(
          t('**${b.tabApps}** sayfasını açın.', 'Open **${b.tabApps}**.'),
          onPerson([HRow(b.timeGroup), HRow(b.tabApps, hit: true)]),
        ),
        HelpStep.phone(
          t(
            'Bugün kullanılan bir uygulamaya dokunun. Başka biri için **${b.balanceAddApp}** satırında **${b.balancePick}** deyin.',
            'Tap an app used today. For another one, tap **${b.balancePick}** next to **${b.balanceAddApp}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(game, icon: Icons.sports_esports_outlined, hit: true),
              HRow(b.balanceAddApp, end: b.balancePick),
            ], title: b.tabApps),
          ),
        ),
        HelpStep.phone(
          t(
            'Süreyi seçip **${b.balanceSave}** düğmesine dokunun.',
            'Choose the time and tap **${b.balanceSave}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.big(b.balanceHours(1)),
              HButton(b.balanceSave, hit: true),
            ], title: game),
          ),
        ),
      ],
      note: t(
        'Bütün oyunlara tek süre koymak için **${b.categoryLimit}** satırını kullanın.',
        'To set one limit for all games, use **${b.categoryLimit}**.',
      ),
      related: ['site-time', 'daily-time'],
      go: go,
    ),
    HelpTopic(
      id: 'site-time',
      title: t(
        'Siteye süre koymak ya da siteyi engellemek',
        'Limiting or blocking a site',
      ),
      intro: t(
        'Site, tarayıcıdaki öteki sayfalardan ayrı sayılır.',
        'The site is counted separately from other pages in the browser.',
      ),
      words: t(
        'web internet youtube yasakla tarayıcı',
        'web internet youtube ban browser',
      ),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.tabApps}** sayfasında süre için **${b.balanceAddApp}**, kapatmak için **${b.gateAddBlocked}** satırını seçin.',
            'Under **${b.tabApps}** choose **${b.balanceAddApp}** for a limit, or **${b.gateAddBlocked}** to block it.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.balanceAddApp, hit: true),
              HRow(b.gateAddBlocked),
            ], title: b.tabApps),
          ),
        ),
        HelpStep.phone(
          t(
            'Arama kutusuna sitenin adresini yazın ve çıkan siteyi seçin.',
            'Type the site’s address in the search box and choose the site.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.balanceSearchAppOrSite, t('ornek.com', 'example.com')),
              HRow(
                t('ornek.com', 'example.com'),
                icon: Icons.public,
                hit: true,
              ),
            ], title: b.balancePickApp),
          ),
        ),
      ],
      note: t(
        'Bir siteyi bütün tarayıcılarda herkese kapatmak için Güvenlik ağını kullanın.',
        'To block a site for everyone in every browser, use Network Guard.',
      ),
      related: ['app-time', 'guard-block'],
      go: go,
    ),
    HelpTopic(
      id: 'homework',
      title: t('Ödev saati koymak', 'Setting homework time'),
      intro: t(
        'Seçtiğiniz saatlerde yalnız ders uygulamaları açılır.',
        'Only study apps open during the hours you choose.',
      ),
      words: t('ders okul çalışma', 'study school work'),
      steps: [
        choose,
        more(b.tabTime),
        HelpStep.phone(
          t(
            '**${b.homeworkTitle}** satırına dokunup günleri ve saatleri seçin.',
            'Tap **${b.homeworkTitle}** and choose the days and hours.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.balanceHoursTitle),
              HRow(b.homeworkTitle, hit: true),
            ], title: b.tabTime),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.generalTitle}** içindeki **${b.categoryTitle}** sayfasında ders için kullanılanları **${b.categoryStudy}** yapın.',
            'In **${b.generalTitle}** open **${b.categoryTitle}** and set the apps used for school to **${b.categoryStudy}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t('Tarayıcı', 'Browser'), end: b.categoryStudy, hit: true),
              HRow(game, end: b.categoryGame),
            ], title: b.categoryTitle),
          ),
        ),
      ],
      related: ['allowed-hours', 'app-time', 'tasks'],
      go: go,
    ),
    HelpTopic(
      id: 'hand-over',
      title: t('Bilgisayarı birine vermek', 'Handing the computer to someone'),
      intro: t(
        'Kendi hesabınız açıkken verdiğiniz kişinin süresi ve kuralları geçer.',
        'While your own account is open, the other person’s time and rules apply.',
      ),
      words: t('ver çocuk geri al ödünç', 'lend child take back give'),
      steps: [
        HelpStep.both(
          t(
            '**${l.sectionBalance}** bölümünün üstünde **${b.lendGive}** düğmesine dokunun.',
            'At the top of **${l.sectionBalance}** tap **${b.lendGive}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText(b.lendYou),
              HButton(b.lendGive, hit: true),
            ], title: l.sectionBalance),
          ),
        ),
        HelpStep.both(
          t(
            'Kişiyi seçin. İlk seferde ebeveyn parolası koyarsınız.',
            'Choose the person. The first time, you set a parent password.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(name, icon: Icons.person_outline, hit: true),
              HRow(b.lendNew, icon: Icons.add),
            ], title: b.lendGive),
          ),
        ),
        HelpStep.both(
          t(
            'Bitince **${b.lendBack}** deyip parolanızı girin.',
            'When you’re done, choose **${b.lendBack}** and enter your password.',
          ),
          t.onPhone(
            HelpScreen([
              HText(b.lendUsing(name)),
              HButton(b.lendOther, soft: true),
              HButton(b.lendBack, hit: true),
            ], title: l.sectionBalance),
          ),
        ),
      ],
      note: t(
        'Bilgisayarda saatin yanındaki simgenin menüsünden de verebilirsiniz.',
        'On the computer you can also use the menu of the icon next to the clock.',
      ),
      related: ['share-account', 'parent-password', 'settings-lock'],
      go: go,
    ),
    HelpTopic(
      id: 'share-account',
      title: t(
        'Hesabımı başkasıyla paylaşmak',
        'Sharing my account with someone',
      ),
      intro: t(
        'Aynı Windows hesabını siz de başkası da kullanıyorsa süre yalnız onunki sayılır.',
        'If you and someone else use the same Windows account, only their time is counted.',
      ),
      words: t('ortak hesap aynı kullanıcı', 'shared account same user'),
      steps: [
        HelpStep.phone(
          t(
            '**${b.windowsAccounts}** altında kendi hesabınızı seçin.',
            'Choose your own account under **${b.windowsAccounts}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(b.windowsAccounts),
              HRow(
                t('Hesabım', 'My account'),
                icon: Icons.person_outline,
                hit: true,
              ),
            ], title: l.sectionBalance),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.lendTitle}** anahtarını açıp kişiyi seçin.',
            'Turn on **${b.lendTitle}** and choose the person.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.lendTitle, on: true, hit: true),
            ], title: t('Hesabım', 'My account')),
          ),
        ),
        HelpStep.both(
          t(
            'Bilgisayarı her verdiğinizde **${b.lendGive}** düğmesine dokunun.',
            'Tap **${b.lendGive}** each time you hand over the computer.',
          ),
          t.onPhone(
            HelpScreen([
              HText(b.lendYou),
              HButton(b.lendGive, hit: true),
            ], title: l.sectionBalance),
          ),
        ),
      ],
      note: t(
        'Dokunmayı unutursanız sınır uygulanmaz. En sağlamı ona ayrı bir standart hesap açmaktır.',
        'If you forget to tap it, no limit applies. A separate standard account for them is the safest choice.',
      ),
      related: ['hand-over', 'parent-password'],
      go: go,
    ),
    HelpTopic(
      id: 'shared-time',
      title: t(
        'İki bilgisayarda ortak süre kullanmak',
        'Sharing one limit across two computers',
      ),
      intro: t(
        'İki bilgisayarda geçen süre tek günlük süreden düşer.',
        'Time on both computers counts toward one daily limit.',
      ),
      words: t('birleştir toplam iki pc', 'combine total two pcs'),
      steps: [
        choose,
        more(b.tabTime),
        HelpStep.phone(
          t(
            '**${b.sharedAdd}** satırına dokunun, öteki bilgisayarı ve oradaki kişiyi seçin.',
            'Tap **${b.sharedAdd}**, then choose the other computer and the person on it.',
          ),
          t.onPhone(
            HelpScreen([
              HText.muted(b.sharedTitle),
              HRow(b.sharedAdd, icon: Icons.add, hit: true),
            ], title: b.tabTime),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.sharedJoin}** düğmesine dokunun.',
            'Tap **${b.sharedJoin}**.',
          ),
          HelpScene(
            HelpScreen([
              HText(t.pcName, center: true),
              const HMeter(0.6),
              HText(t.otherPc, center: true),
            ], centered: true),
            HelpScreen([
              HText(b.sharedConfirm(name)),
              HButton(b.sharedJoin, hit: true),
            ], centered: true),
            leftOn: false,
            link: HelpLink.dots,
          ),
        ),
      ],
      note: t(
        'Bilgisayarlar süreyi aynı ağdayken birbirine bildirir.',
        'The computers exchange times while they are on the same network.',
      ),
      related: ['daily-time', 'pc-to-pc'],
      go: go,
    ),
    HelpTopic(
      id: 'breaks',
      title: t('Mola koymak', 'Setting breaks'),
      intro: t(
        'Belirli aralıklarla mola hatırlatılır. İsterseniz ekran mola boyunca kararır.',
        'Breaks are suggested at set intervals. The screen can also go black during a break.',
      ),
      words: t('göz dinlendirme ara dinlen', 'eye rest pause'),
      steps: [
        choose,
        more(b.tabTime),
        HelpStep.phone(
          t(
            '**${b.breaksTitle}** satırında **${b.breaksSet}** düğmesine dokunun.',
            'Tap **${b.breaksSet}** next to **${b.breaksTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.homeworkTitle),
              HRow(b.breaksTitle, end: b.breaksSet, hit: true),
            ], title: b.tabTime),
          ),
        ),
        HelpStep.phone(
          t(
            'Aralığı ve uzunluğu seçin. Ekran da kararsın isterseniz **${b.breaksForce}** anahtarını açın.',
            'Choose how often and how long. Turn on **${b.breaksForce}** to black out the screen too.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.breaksEvery, end: b.balanceMinutes(45)),
              HRow(b.breaksLength, end: b.balanceMinutes(5)),
              HRow(b.breaksForce, on: true, hit: true),
            ]),
          ),
        ),
      ],
      note: t(
        'Zorunlu mola başlamadan bir dakika önce haber verilir.',
        'A notice appears one minute before a mandatory break.',
      ),
      related: ['daily-time', 'pause-now'],
      go: go,
    ),
    HelpTopic(
      id: 'tasks',
      title: t('Görev vermek', 'Giving tasks'),
      intro: t(
        'Kişi görevi bitirince, siz onaylarsanız o güne süre eklenir.',
        'When the person finishes a task and you approve it, time is added to that day.',
      ),
      words: t('ödül kitap ev işi kazan', 'reward book chore earn'),
      steps: [
        choose,
        more(b.taskTitle),
        HelpStep.phone(
          t(
            '**${b.taskAdd}** satırında görevi yazın ve ne kadar süre kazandıracağını seçin.',
            'Under **${b.taskAdd}** type the task and choose how much time it earns.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.taskName, t('Kitap oku', 'Read a book'), hit: true),
              HRow(t('Süre', 'Time'), end: b.balanceMinutes(20)),
              HButton(b.balanceSave),
            ], title: b.taskAdd),
          ),
        ),
        HelpStep.pc(
          t(
            'Kişi bilgisayardaki sayfasında **${b.taskFinished}** düğmesine basar.',
            'The person presses **${b.taskFinished}** on their page on the computer.',
          ),
          HelpScene(
            HelpScreen([
              HText(t('Kitap oku', 'Read a book')),
              HButton(b.taskFinished, hit: true),
            ], title: b.taskTitle),
            null,
          ),
        ),
        HelpStep.phone(
          t(
            'Telefonunuza bildirim gelir. **${b.taskApprove}** deyince süre eklenir.',
            'Your phone gets a notification. Time is added once you tap **${b.taskApprove}**.',
          ),
          t.onPhone(
            HelpScreen([
              HText(t('Kitap oku', 'Read a book')),
              HText.muted(b.taskWaiting),
              HButton(b.taskApprove, hit: true),
            ], title: b.taskTitle),
          ),
        ),
      ],
      related: ['give-time', 'daily-time'],
      go: go,
    ),
    HelpTopic(
      id: 'phone-time',
      title: t(
        'Telefona günlük süre koymak',
        'Setting a daily limit on a phone',
      ),
      intro: t(
        'Süreyi eşli bilgisayarınızdan ya da başka bir telefondan yönetirsiniz.',
        'You manage it from your paired computer or another phone.',
      ),
      words: t('çocuk telefonu ekran süresi', 'child phone screen time'),
      steps: [
        HelpStep.phone(
          t(
            'Süre konacak telefonda Ayarlar’ın **${l.thisDeviceTitle}** bölümünden **${b.phoneChildTitle}** sayfasını açın.',
            'On the phone you want to limit, open Settings, **${l.thisDeviceTitle}**, **${b.phoneChildTitle}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.phoneChildTitle, hit: true),
            ], title: l.thisDeviceTitle),
          ),
        ),
        HelpStep.phone(
          t(
            'Erişilebilirlik iznini verin, **${b.phoneChildPassword}** belirleyin ve **${b.phoneLimitRemote}** anahtarını açın.',
            'Allow accessibility, set a **${b.phoneChildPassword}** and turn on **${b.phoneLimitRemote}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.phoneChildPassword),
              HRow(b.phoneLimitRemote, on: true, hit: true),
            ], title: b.phoneChildTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Öteki cihazınızda telefonu seçin, **${l.sectionBalance}** bölümünde **${b.phoneLimitDaily}** süresini koyun.',
            'On your other device choose the phone, open **${l.sectionBalance}** and set **${b.phoneLimitDaily}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(b.phoneLimitDaily, end: b.balanceHours(2), hit: true),
              HRow(b.phoneLimitApps),
            ], title: t.phoneName),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Aramalar ve her zaman açık uygulamalar süreye sayılmaz.',
        'Calls and always allowed apps don’t count.',
      ),
      related: ['child-mode', 'give-time'],
      go: const HelpGo.device(
        DeviceSection.balance,
        onPhone: true,
        only: HelpAt.pc,
      ),
    ),
    HelpTopic(
      id: 'child-mode',
      title: t(
        'Telefonda çocuk modunu açmak',
        'Turning on child mode on the phone',
      ),
      intro: t(
        'Telefonu çocuğa verirken yalnız seçtiğiniz uygulamalar açılır.',
        'Only the apps you choose open when you hand your phone to a child.',
      ),
      words: t('izinli uygulama kilit ver', 'allowed apps lock hand'),
      steps: [
        HelpStep.phone(
          t(
            'Ayarlar’ın **${l.thisDeviceTitle}** bölümünden **${b.phoneChildTitle}** sayfasını açıp istenen izni verin.',
            'Open Settings, **${l.thisDeviceTitle}**, **${b.phoneChildTitle}** and allow what it asks for.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.phoneChildTitle, hit: true),
            ], title: l.thisDeviceTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.phoneChildApps}** listesini seçin ve **${b.phoneChildPassword}** belirleyin.',
            'Choose the **${b.phoneChildApps}** and set a **${b.phoneChildPassword}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.phoneChildApps, hit: true),
              HRow(b.phoneChildPassword),
              HRow(b.phoneChildTime, end: b.phoneChildNoLimit),
            ], title: b.phoneChildTitle),
          ),
        ),
        HelpStep.phone(
          t(
            '**${b.phoneChildStart}** düğmesine dokunun. Çıkarken parolanız sorulur.',
            'Tap **${b.phoneChildStart}**. Your password is asked when leaving.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.child_care),
              HButton(b.phoneChildStart, hit: true),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        'Kesin bir kilit değildir. Telefon güvenli modda açılırsa çalışmaz.',
        'It isn’t a strict lock. It doesn’t work if the phone starts in safe mode.',
      ),
      related: ['phone-time'],
      go: const HelpGo.settings(SettingsSection.thisDevice, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'parent-password',
      title: t(
        'Ebeveyn parolasını koymak ve sıfırlamak',
        'Setting and resetting the parent password',
      ),
      intro: t(
        'Kararan ekranı Windows parolanız yerine bu parola açar.',
        'This password opens the black screen instead of your Windows password.',
      ),
      words: t('şifre unuttum sıfırla', 'passcode forgot reset'),
      steps: [
        general(b.balanceParentTitle),
        HelpStep.phone(
          t(
            '**${b.balanceParentSet}** düğmesine dokunup yeni parolayı iki kez yazın.',
            'Tap **${b.balanceParentSet}** and type the new password twice.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.balanceParentNew, '••••••', hit: true),
              HField(b.balanceParentRepeat, '••••••'),
            ], title: b.balanceParentSetTitle),
          ),
        ),
        HelpStep.both(
          t(
            'Unutursanız **${b.balanceChange}**, sonra **${b.balanceParentForgot}** deyin. Bir Windows yönetici hesabıyla sıfırlanır.',
            'If you forget it, choose **${b.balanceChange}**, then **${b.balanceParentForgot}**. A Windows administrator account resets it.',
          ),
          t.onPhone(
            HelpScreen([
              HField(b.balanceParentCurrent, ''),
              HButton(b.balanceParentForgot, soft: true, hit: true),
            ], title: b.balanceParentTitle),
          ),
        ),
      ],
      note: t(
        'Windows parolanızı bilen biri varsa **${b.balanceParentRemote}** anahtarını açın.',
        'If someone knows your Windows password, turn on **${b.balanceParentRemote}**.',
      ),
      related: ['ask-before-shutdown', 'hand-over'],
      go: go,
    ),
    HelpTopic(
      id: 'ask-before-shutdown',
      title: t(
        'Kapatmadan önce şifre sordurmak',
        'Asking for a password before shutdown',
      ),
      intro: t(
        'Süre dolup ekran kararınca bilgisayarı kapatmak ve hesap değiştirmek şifre ister.',
        'Once time is up and the screen is black, shutting down and switching accounts need the password.',
      ),
      words: t(
        'kapatma parola güç düğmesi siyah ekran yeniden başlat',
        'power off passcode power button black screen restart',
      ),
      steps: [
        general(b.balanceParentTitle),
        HelpStep.phone(
          t(
            '**${b.balanceShutdownLock}** anahtarını açın ve onaylayın.',
            'Turn on **${b.balanceShutdownLock}** and confirm.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.balanceParentIsSet),
              HRow(b.balanceShutdownLock, on: true, hit: true),
            ], title: b.balanceParentTitle),
          ),
        ),
        HelpStep.pc(
          t(
            'Ekran kararınca {{Bilgisayarı kapat}} düğmesi şifre sorar. Doğru şifre yalnız kapatır, süre eklemez.',
            'On the black screen {{Shut down the computer}} asks for the password. The right password only shuts down, it doesn’t add time.',
          ),
          t.onPc(
            HelpScreen([
              HField(t('Şifre', 'Password'), '••••••'),
              HButton(
                t('Bilgisayarı kapat', 'Shut down the computer'),
                hit: true,
              ),
            ], centered: true),
          ),
        ),
      ],
      note: t(
        'Güç düğmesine basılı tutmak ve fişi çekmek bilgisayarı yine kapatır.',
        'Holding the power button or pulling the plug still turns the computer off.',
      ),
      related: ['parent-password', 'daily-time'],
      go: go,
    ),
    HelpTopic(
      id: 'weekly-summary',
      title: t('Haftalık özete bakmak', 'Viewing the weekly summary'),
      intro: t(
        'Hangi gün ne kadar kullanıldığını ve en çok açılan uygulamaları görürsünüz.',
        'See how long the computer was used each day and which apps were used most.',
      ),
      words: t('rapor grafik istatistik', 'report chart statistics'),
      steps: [
        choose,
        HelpStep.phone(
          t(
            '**${b.personMore}** sayfasında **${b.last7Open}** satırına dokunun.',
            'Open **${b.personMore}** and tap **${b.last7Open}**.',
          ),
          onPerson([
            HText.muted(b.last7),
            const HMeter(0.7),
            HRow(b.last7Open, hit: true),
          ]),
        ),
        HelpStep.phone(
          t(
            '**${b.weekOlder}** düğmesiyle eski haftalara bakın.',
            'Use **${b.weekOlder}** to see earlier weeks.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(b.weekTotal, end: b.balanceHours(9)),
              const HMeter(0.7),
              HButton(b.weekOlder, soft: true, hit: true),
            ], title: b.weekNav),
          ),
        ),
      ],
      note: t(
        'Mesajlar, yazılanlar ve girilen sayfalar kaydedilmez.',
        'Messages, typing and visited pages aren’t recorded.',
      ),
      related: ['daily-time', 'audit-log'],
      go: go,
    ),
    HelpTopic(
      id: 'balance-remove',
      title: t('Dijital dengeyi kaldırmak', 'Removing Digital balance'),
      intro: t(
        'Sınırlar ve kullanım kayıtları silinir, geri alınamaz. Uzaktan Kontrol kurulu kalır.',
        'Limits and usage records are deleted for good. Remote Control stays installed.',
      ),
      words: t('sil kapat iptal', 'delete uninstall turn off'),
      steps: [
        HelpStep.pc(
          t(
            'Bilgisayarda Ayarlar’ın **${l.settingsAccessPc}** bölümünden **${l.sectionBalance}** sayfasını açın.',
            'On the computer open Settings, **${l.settingsAccessPc}**, **${l.sectionBalance}**.',
          ),
          t.onPc(
            HelpScreen([
              HRow(l.sectionBalance, hit: true),
            ], title: l.settingsAccessPc),
          ),
        ),
        HelpStep.pc(
          t(
            '**${b.generalTitle}** altında **${b.setupRemoveYes}** düğmesine basıp onaylayın.',
            'Under **${b.generalTitle}** press **${b.setupRemoveYes}** and confirm.',
          ),
          t.onPc(
            HelpScreen([
              HText(b.setupRemove),
              HButton(b.setupRemoveYes, hit: true),
            ], title: b.generalTitle),
          ),
        ),
      ],
      related: ['balance-install', 'uninstall'],
      go: const HelpGo.settings(SettingsSection.access, only: HelpAt.pc),
    ),
  ];
}
