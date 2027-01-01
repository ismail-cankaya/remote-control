import 'package:material_ui/material_ui.dart';

import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../scene.dart';
import '../topic.dart';
import 'common.dart';

List<HelpTopic> filesTopics(HelpText t) {
  final l = t.l;
  final documents = t('Belgeler', 'Documents');
  final report = t('Rapor.pdf', 'Report.pdf');
  final holiday = t('Tatil', 'Holiday');
  const folder = Icons.folder_outlined;
  const file = Icons.description_outlined;
  return [
    HelpTopic(
      id: 'browse-files',
      title: t(
        'Öbür cihazın dosyalarına bakmak',
        'Browsing the other device’s files',
      ),
      intro: t(
        'Bilgisayarın dosyaları telefonda, telefonunkiler bilgisayarda açılır.',
        'See the computer’s files on the phone and the phone’s files on the computer.',
      ),
      words: t('klasör disk gez gizli', 'folder drive browse hidden'),
      steps: [
        HelpStep.both(
          t(
            'Cihazın kartında **${l.panelFilesTab}** düğmesine basın.',
            'Press **${l.panelFilesTab}** on the device’s card.',
          ),
          t.onPhone(t.deviceCard(t.pcName, files: true)),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Diski ve klasörü seçerek ilerleyin. Üstteki ok bir üst klasöre döner.',
            'Choose a drive, then a folder. The arrow at the top goes up one folder.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.arrow_upward, size: 16),
              HRow(documents, icon: folder, hit: true),
              HRow(report, icon: file),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Telefonun dosyalarını görmek için telefonda **${l.permAllFiles}** izni gerekir.',
        'To see the phone’s files, the phone needs the **${l.permAllFiles}** permission.',
      ),
      related: ['download-file', 'search-files', 'open-media', 'permissions'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'send-file',
      title: t(
        'Telefondan bilgisayara dosya göndermek',
        'Sending a file from the phone to the computer',
      ),
      intro: t(
        'Dosya ya da fotoğraf bilgisayarın İndirilenler klasörüne gider.',
        'The file or photo goes to the computer’s Downloads folder.',
      ),
      words: t('paylaş yükle fotoğraf yolla', 'share upload photo'),
      steps: [
        HelpStep.phone(
          t(
            'Galeride ya da dosya uygulamasında dosyayı açıp {{Paylaş}}’a dokunun.',
            'Open the file in your gallery or files app and tap {{Share}}.',
          ),
          t.onPhone(
            HelpScreen([
              const HIcon(Icons.image_outlined, size: 54),
              HButton(t('Paylaş', 'Share'), hit: true),
            ], centered: true),
          ),
        ),
        HelpStep.phone(
          t(
            'Listeden **${l.sendTextTitle}** seçeneğine dokunun.',
            'Choose **${l.sendTextTitle}** from the list.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(t('E-posta', 'Email'), icon: Icons.mail_outline),
              HRow(l.sendTextTitle, icon: Icons.computer, hit: true),
            ], title: t('Paylaş', 'Share')),
          ),
        ),
        HelpStep.phone(
          t(
            'Bilgisayarınızı seçin. Pencereyi kapatsanız da gönderme sürer.',
            'Choose your computer. Sending continues even if you close the window.',
          ),
          HelpScene(
            HelpScreen([
              HRow(
                t('Fotoğraf.jpg', 'Photo.jpg'),
                icon: Icons.image_outlined,
                selected: true,
              ),
            ], title: l.downloadDirDefault),
            HelpScreen([
              HRow(t.pcName, icon: Icons.computer, hit: true),
              HRow(t.otherPc, icon: Icons.computer),
            ], title: l.sendTextTitle),
            link: HelpLink.toLeft,
          ),
        ),
      ],
      note: t(
        'Başka bir klasöre göndermek için **${l.panelFilesTab}** bölümünde o klasörü açıp **${l.filesUpload}** simgesine dokunun.',
        'To send to another folder, open it in **${l.panelFilesTab}** and tap the **${l.filesUpload}** icon.',
      ),
      related: ['watch-transfers', 'photo-backup', 'download-file'],
    ),
    HelpTopic(
      id: 'download-file',
      title: t(
        'Öbür cihazdan dosya indirmek',
        'Downloading a file from the other device',
      ),
      intro: t(
        'Dosya bu cihazın İndirilenler klasörüne kaydedilir.',
        'The file is saved to this device’s Downloads folder.',
      ),
      words: t('indir kaydet kopyala al', 'save copy get'),
      steps: [
        HelpStep.both(
          t(
            '**${l.panelFilesTab}** bölümünde dosyayı bulun ve yanındaki üç noktaya basın.',
            'Find the file in **${l.panelFilesTab}** and press the three dots next to it.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(report, end: '•••', hit: true),
              HRow(holiday, end: '•••'),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            '**${l.filesDownload}** seçeneğine basın.',
            'Choose **${l.filesDownload}**.',
          ),
          HelpScene(
            HelpScreen([HRow(report, icon: file)], title: documents),
            HelpScreen([
              HRow(l.filesDownload, hit: true),
              HRow(l.filesRename),
              HRow(l.filesDelete),
            ], title: report),
            leftOn: false,
            link: HelpLink.toRight,
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Bilgisayarda başka bir klasöre insin isterseniz Ayarlar’ın **${l.settingsApp}** bölümünden seçin.',
        'To download to another folder on the computer, choose it under **${l.settingsApp}** in Settings.',
      ),
      related: ['download-folder', 'watch-transfers', 'open-media'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'download-folder',
      title: t('Klasör indirmek', 'Downloading a folder'),
      intro: t(
        'Klasör, içindeki bütün alt klasörlerle birlikte iner.',
        'The folder is downloaded with everything inside it.',
      ),
      words: t('toplu hepsi birden alt klasör', 'bulk all subfolder'),
      steps: [
        HelpStep.both(
          t(
            'Klasörün yanındaki üç noktaya basıp **${l.filesDownloadFolder}** seçeneğini seçin.',
            'Press the three dots next to the folder and choose **${l.filesDownloadFolder}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(holiday, icon: folder, selected: true),
              HButton(l.filesDownloadFolder, hit: true),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'İlerlemeyi **${l.transfersTitle}** sayfasında izleyin. Bağlantı koparsa kaldığı yerden sürer.',
            'Watch the progress in **${l.transfersTitle}**. If the connection drops, it continues where it left off.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(holiday, icon: folder, end: '60%'),
              const HMeter(.6),
            ], title: l.transfersTitle),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Bir seferde en çok 10.000 dosya iner. İnerken uygulamayı tamamen kapatmayın.',
        'Up to 10,000 files are downloaded at once. Don’t fully close the app meanwhile.',
      ),
      related: ['download-file', 'folder-sync', 'watch-transfers'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'search-files',
      title: t('Dosya aramak', 'Searching for a file'),
      intro: t(
        'Dosyanın adını ya da bir parçasını yazmanız yeter. Dosyaların içindeki yazılar aranmaz.',
        'Type the file’s name or part of it. Text inside files isn’t searched.',
      ),
      words: t('bul ara nerede pdf', 'find where pdf'),
      steps: [
        HelpStep.both(
          t(
            'Bilgisayarın **${l.panelFilesTab}** bölümünde büyüteç simgesine basın.',
            'In the computer’s **${l.panelFilesTab}** section press the magnifier.',
          ),
          t.onPhone(
            HelpScreen([
              const HPair(
                HIcon(Icons.arrow_upward, size: 18),
                HIcon(Icons.search, size: 18, hit: true),
              ),
              HRow(documents, icon: folder),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Adı yazın. Bütün PDF dosyaları için {{*.pdf}} yazabilirsiniz.',
            'Type the name. For all PDF files you can type {{*.pdf}}.',
          ),
          t.onPhone(
            HelpScreen([
              HField(l.filesSearch, t('rapor 2026', 'report 2026'), hit: true),
              HRow(report, icon: file),
            ], title: l.filesSearch),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Arama açık olan klasörün içinde yapılır. Klasör açmadan ararsanız bütün bilgisayara bakılır.',
        'It searches inside the open folder. If no folder is open, the whole computer is searched.',
      ),
      related: ['browse-files', 'download-file'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'open-media',
      title: t('Video ve fotoğraf açmak', 'Opening videos and photos'),
      intro: t(
        'İndirmeyi beklemeden bakarsınız. Video inerken oynar.',
        'View them without waiting for the download. Videos play while they download.',
      ),
      words: t(
        'izle oynat galeri resim film',
        'watch play gallery picture movie',
      ),
      steps: [
        HelpStep.both(
          t(
            '**${l.panelFilesTab}** bölümünde videoya ya da fotoğrafa dokunun.',
            'Tap the video or photo in **${l.panelFilesTab}**.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(
                t('Tatil.mp4', 'Trip.mp4'),
                icon: Icons.movie_outlined,
                hit: true,
              ),
              HRow(t('Deniz.jpg', 'Sea.jpg'), icon: Icons.image_outlined),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Videoda sağ alttaki düğme tam ekran yapar. Telefon kendiliğinden yan döner.',
            'The button at the bottom right makes the video full screen. The phone rotates by itself.',
          ),
          t.onPhone(
            const HelpScreen([
              HFill(),
              HIcon(Icons.play_circle_outline, size: 48),
              HMeter(.35),
              HFill(),
              HPair(
                HIcon(Icons.pause, size: 18),
                HIcon(Icons.fullscreen, size: 18, hit: true),
              ),
            ]),
          ),
          tag: t.controlling,
        ),
      ],
      note: t(
        'Açtığınız dosya bir gün sonra bu cihazdan silinir. Saklamak için **${l.filesDownload}** düğmesine basın.',
        'The file you opened is removed from this device after a day. Press **${l.filesDownload}** to keep it.',
      ),
      related: ['browse-files', 'download-file'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'watch-transfers',
      title: t('Aktarımları izlemek', 'Watching transfers'),
      intro: t(
        'Gönderilen ve indirilen dosyalar tek listede durur.',
        'Files being sent and downloaded are in one list.',
      ),
      words: t(
        'ilerleme duraklat devam iptal yarım',
        'progress pause resume cancel unfinished',
      ),
      steps: [
        HelpStep.both(
          t(
            '**${l.panelFilesTab}** sayfasının üstünden **${l.transfersTitle}** listesini açın.',
            'Open **${l.transfersTitle}** at the top of the **${l.panelFilesTab}** page.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.transfersTitle, hit: true),
              HRow(documents, icon: folder),
            ], title: l.panelFilesTab),
          ),
          tag: t.controlling,
        ),
        HelpStep.both(
          t(
            'Dosyayı duraklatabilir, sürdürebilir ya da listeden kaldırabilirsiniz.',
            'You can pause, resume or remove a file.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(report, icon: file),
              const HMeter(.45),
              HButton(l.transferResume, hit: true),
              HButton(l.transferRemove, soft: true),
            ], title: l.transfersTitle),
          ),
          tag: t.controlling,
        ),
      ],
      related: ['download-file', 'send-file', 'mobile-data'],
      go: const HelpGo.device(DeviceSection.files),
    ),
    HelpTopic(
      id: 'mobile-data',
      title: t('Mobil veriyle aktarmak', 'Transferring over mobile data'),
      intro: t(
        'Telefon mobil verideyken aktarımdan önce size sorulur.',
        'When the phone is on mobile data, you’re asked before a transfer.',
      ),
      words: t(
        'internet paketi kota 4g 5g ölçülü',
        'data plan quota 4g 5g metered',
      ),
      steps: [
        HelpStep.phone(
          t(
            'Soru çıkınca devam etmek için **${l.mobileDataUse}** düğmesine dokunun.',
            'When you’re asked, tap **${l.mobileDataUse}** to go on.',
          ),
          t.onPhone(
            HelpScreen([
              HText(l.mobileDataTitle),
              HButton(l.mobileDataUse, hit: true),
              HButton(l.cancel, soft: true),
            ], centered: true),
          ),
        ),
        HelpStep.phone(
          t(
            'Hiç sorulmasın isterseniz Ayarlar’ın **${l.settingsConnection}** bölümünde **${l.askMobileTitle}** anahtarını kapatın.',
            'To never be asked, turn off **${l.askMobileTitle}** under **${l.settingsConnection}** in Settings.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.askMobileTitle, on: false, hit: true),
            ], title: l.settingsConnection),
          ),
        ),
      ],
      note: t(
        'Aktarım sürerken Wi-Fi koparsa aktarım bekler. Wi-Fi gelince kaldığı yerden sürer.',
        'If Wi-Fi drops during a transfer, the transfer waits. It continues when Wi-Fi is back.',
      ),
      related: ['watch-transfers', 'outside'],
      go: const HelpGo.settings(SettingsSection.connection, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'photo-backup',
      title: t('Fotoğrafları yedeklemek', 'Backing up photos'),
      intro: t(
        'Telefondaki fotoğraflar bilgisayara kopyalanır. Telefondan hiçbir şey silinmez.',
        'Photos on the phone are copied to the computer. Nothing is deleted from the phone.',
      ),
      words: t(
        'yedek galeri video otomatik kopyala',
        'backup gallery video automatic copy',
      ),
      steps: [
        t.openOnPhone(l.sectionPhotoBackup, before: [l.panelFilesTab]),
        HelpStep.phone(
          t(
            '**${l.backupStartAll}** düğmesine dokunun. Yalnız bazıları için önce fotoğrafları seçin.',
            'Tap **${l.backupStartAll}**. To copy only some, select the photos first.',
          ),
          HelpScene(
            HelpScreen([
              HRow(t('2026 Aralık', 'December 2026'), icon: folder),
              HRow(t('2026 Kasım', 'November 2026'), icon: folder),
            ], title: t('Telefon yedeği', 'Phone backup')),
            HelpScreen([
              const HPair(
                HIcon(Icons.image_outlined, size: 26),
                HIcon(Icons.image_outlined, size: 26),
              ),
              HButton(l.backupStartAll, hit: true),
            ], title: l.sectionPhotoBackup),
            link: HelpLink.toLeft,
          ),
        ),
        HelpStep.phone(
          t(
            'Evdeyken kendiliğinden yedeklensin isterseniz aynı sayfadaki anahtarı açın.',
            'To back up by itself at home, turn on the switch on the same page.',
          ),
          t.onPhone(
            HelpScreen([
              HRow(l.autoBackupTitle, on: true, hit: true),
              HRow(l.backupVideos, on: false),
            ], title: l.sectionPhotoBackup),
          ),
        ),
      ],
      related: ['folder-sync', 'send-file'],
      go: const HelpGo.device(DeviceSection.photoBackup, only: HelpAt.phone),
    ),
    HelpTopic(
      id: 'folder-sync',
      title: t('Klasör eşitlemek', 'Syncing a folder'),
      intro: t(
        'Telefondaki ve bilgisayardaki iki klasör aynı kalır. Birinde değişen öbüründe de değişir.',
        'A folder on the phone and one on the computer stay the same. A change in one is made in the other.',
      ),
      words: t('senkron aynı tut otomatik', 'synchronize same automatic'),
      steps: [
        t.openOnPhone(l.sectionFolderSync, before: [l.sectionPhotoBackup]),
        HelpStep.phone(
          t(
            '**${l.syncAdd}** düğmesine dokunun. Önce telefondaki, sonra bilgisayardaki klasörü seçin.',
            'Tap **${l.syncAdd}**. Choose the folder on the phone, then the one on the computer.',
          ),
          HelpScene(
            HelpScreen([
              HRow(documents, icon: folder, selected: true),
            ], title: t.pcName),
            HelpScreen([
              HButton(l.syncAdd, hit: true),
              HRow(documents, icon: folder, selected: true),
            ], title: l.sectionFolderSync),
            link: HelpLink.dots,
          ),
        ),
        HelpStep.phone(
          t(
            '**${l.syncNow}** hemen eşitler. Anahtarı açarsanız evdeki Wi-Fi’da kendiliğinden eşitlenir.',
            '**${l.syncNow}** syncs right away. Turn on the switch to sync by itself on your home Wi-Fi.',
          ),
          t.onPhone(
            HelpScreen([
              HButton(l.syncNow, hit: true),
              HRow(l.syncAuto, on: true),
            ], title: l.sectionFolderSync),
          ),
        ),
      ],
      note: t(
        'Silinen dosyalar 30 gün klasörün içindeki Silinenler klasöründe durur. Geri almak için oradan taşıyın.',
        'Deleted files stay in a trash folder inside it for 30 days. Move them out to get them back.',
      ),
      related: ['photo-backup', 'download-folder'],
      go: const HelpGo.device(DeviceSection.folderSync, only: HelpAt.phone),
    ),
  ];
}
