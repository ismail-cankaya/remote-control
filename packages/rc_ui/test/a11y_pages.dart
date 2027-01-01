import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fake_admin.dart';
import 'fakes.dart' hide app;

/// Erişilebilirlik ve görsel testlerin ortak örnek verisi.
final _pcCaps = Capabilities(
  states: {
    ...caps().states,
    Cap.screenView: CapabilityState.available,
    Cap.screenControl: CapabilityState.available,
    Cap.appLaunch: CapabilityState.available,
    Cap.windowControl: CapabilityState.available,
    Cap.clipboardRead: CapabilityState.available,
    Cap.clipboardWrite: CapabilityState.available,
    Cap.gamepadControl: CapabilityState.available,
    Cap.inputSend: CapabilityState.available,
    Cap.messageChat: CapabilityState.available,
    Cap.supportCall: CapabilityState.available,
    Cap.supportVideo: CapabilityState.available,
    Cap.supportAdd: CapabilityState.available,
    Cap.balanceLimit: CapabilityState.available,
  },
  sessionActive: true,
  user: 'ali',
);

const samplePins = {
  'pc': ['Google Chrome', 'Dota 2'],
};

/// Okunmuş, yeni gelen ve uzun mesaj.
FakeMessages _sampleChat() {
  final s = FakeChatStore();
  s
    ..add('client-1', 'Merhaba, yazıcı çalışmıyor.', fromPc: true)
    ..add('client-1', 'Şimdi bakıyorum. ' * 12, fromPc: false)
    ..add('client-1', 'Teşekkürler', fromPc: true);
  return FakeMessages(s, 'client-1');
}

/// Sınırı olan, saati geri alınmış hesap ile sınırsız yönetici.
FakeBalance _sampleBalance() => FakeBalance()
  ..key = false
  ..giveMax = 1440
  ..parent = const BalanceParent(set: true)
  ..freeDays = const []
  ..categorized = []
  ..doors = const [BalanceDoor('uac')]
  ..links = [
    const SharedTime(id: 'ortak', sid: 's-cocuk', peerName: 'Salon PC'),
  ]
  ..weeks = [
    BalanceWeek(
      days: [
        for (final (i, m) in const [70, 95, 40, 120, 85, 150, 80].indexed)
          BalanceDay(
            day: DateTime(2025, 12, 30 + i),
            used: Duration(minutes: m),
          ),
      ],
    ),
  ]
  ..set(
    's-cocuk',
    behind: true,
    gate: const BalanceGate(requests: []),
    homework: const BalanceHomework(),
    breaks: const BalanceBreaks(),
    profile: '',
    tasks: const [
      BalanceTask(
        id: 5,
        name: 'Kitap oku',
        minutes: 20,
        daily: true,
        state: BalanceTaskState.waiting,
      ),
    ],
    rules: const [
      BalanceRule(
        id: 1,
        minutes: 120,
        action: BalanceAction.lock,
        remaining: Duration(minutes: 40),
      ),
      BalanceRule(
        id: 2,
        minutes: 60,
        action: BalanceAction.lock,
        remaining: Duration(minutes: 15),
        app: BalanceApp(id: 'steam:1', name: 'Dota 2'),
      ),
    ],
    apps: const [
      BalanceApp(id: 'steam:1', name: 'Dota 2', used: Duration(minutes: 45)),
      BalanceApp(
        id: 'chrome',
        name: 'Google Chrome',
        used: Duration(minutes: 20),
      ),
      BalanceApp(id: 'not', name: 'Not Defteri', used: Duration(seconds: 20)),
    ],
    hours: () => BalanceRule(
      id: 3,
      minutes: 0,
      action: BalanceAction.dim,
      windows: const [
        BalanceWindow(days: [1, 2, 3, 4, 5], from: '16:00', to: '21:00'),
        BalanceWindow(days: [6, 7], from: '10:00', to: '00:30'),
      ],
      until: DateTime(2026, 1, 5, 21),
    ),
    exempt: const [BalanceApp(id: 'word', name: 'Microsoft Word')],
    now: const BalanceNow(
      reason: BalanceReason.limit,
      rule: 1,
      remaining: Duration(minutes: 40),
    ),
  );

/// Yöneticisi biz olan, kuralları açılmış cihaz.
FakeNetguard _sampleGuard() => FakeNetguard()
  ..unlocked = true
  ..features = [
    'sites',
    'log',
    'check',
    'passes',
    'schedules',
    'profiles',
    'protect',
    'allowlist',
  ]
  ..log = [
    for (final (site, n) in const [
      ('m.youtube.com', 14),
      ('www.tiktok.com', 9),
      ('oyun.example', 4),
    ])
      {
        'site': site,
        'reason': 'blocked',
        'count': n,
        'at': '2026-01-05T09:00:00Z',
      },
  ]
  ..list = {
    'seq': 4,
    'mode': 'list',
    'sites': [
      {'site': 'youtube.com', 'action': 'block', 'name': 'YouTube'},
      {'site': 'tiktok.com', 'action': 'block', 'name': 'TikTok'},
      {'site': 'okul.example', 'action': 'allow'},
    ],
    'schedules': [
      {
        'id': 's',
        'name': 'Uyku',
        'days': [1, 2, 3, 4, 5],
        'from': '22:00',
        'to': '07:00',
        'action': 'closed',
      },
    ],
    'profiles': [
      {'id': 'c', 'name': 'Çocuk', 'link': 'kid:1', 'mode': 'allowlist'},
    ],
    'protect': {'browsers': true, 'vpn': false},
  };

/// Üç eşleşmiş cihaz: açık PC (`pc`), ağda olmayan PC (`salon`), telefon (`tel`).
Future<NavNotifier> pumpShell(
  WidgetTester t, {
  required bool phone,
  required Size size,
  double textScale = 1,
  AppPrefs prefs = const AppPrefs(
    pinnedApps: samplePins,
    mirrorDevices: {'tel'},
  ),
  bool pendingPower = true,
  bool guard = false,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  t.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  // Her açılışta yeni oturum: kapanan oturum yeniden kullanılmaz.
  final sessions = {
    'pc': () =>
        FakeAgentSession(
            capabilities: guard
                ? Capabilities(
                    states: {
                      ..._pcCaps.states,
                      Cap.netguard: CapabilityState.available,
                    },
                    sessionActive: true,
                    user: 'ali',
                  )
                : _pcCaps,
            pending: pendingPower
                ? PowerPending(
                    PowerAction.shutdown,
                    DateTime.now().add(const Duration(hours: 1)),
                  )
                : null,
            procs: [
              for (var i = 0; i < 30; i++)
                ProcessInfo(
                  pid: 100 + i,
                  name: 'islem$i.exe',
                  cpuPercent: 30.0 - i,
                  memoryBytes: (i + 1) * 50000000,
                  sessionId: 1,
                ),
            ],
          )
          ..messages = _sampleChat()
          ..balance = _sampleBalance()
          ..netguard = _sampleGuard()
          ..support = (FakeSupport()..autoActive = true)
          ..openWindows = const [
            WindowInfo(
              id: 'w1',
              title: 'Aylık rapor.docx - Word',
              app: 'Microsoft Word',
              active: true,
            ),
            WindowInfo(id: 'w2', title: 'Yeni sekme', app: 'Google Chrome'),
            WindowInfo(
              id: 'w3',
              title: 'Bütçe 2026 ve uzun bir dosya adı.xlsx - Excel',
              app: 'Microsoft Excel',
              minimized: true,
            ),
          ]
          ..appList = AppList([
            for (final (name, source) in const [
              ('Ayarlar', AppSource.start),
              ('Çizim', AppSource.start),
              ('Dota 2', AppSource.steam),
              ('Fortnite', AppSource.epic),
              ('Google Chrome', AppSource.start),
              ('Hesap Makinesi', AppSource.start),
              ('Microsoft Excel', AppSource.start),
              ('Microsoft Word', AppSource.start),
              ('Not Defteri', AppSource.start),
              ('Windows Terminal', AppSource.start),
            ])
              AppInfo(id: name, name: name, source: source),
          ], ready: true),
    'tel': () =>
        FakeAgentSession(
            info: const DeviceInfo(
              deviceId: 'tel',
              deviceName: 'Galaxy telefon',
              platform: 'android',
              osVersion: 'Android 16',
              appVersion: '0.9.0',
            ),
            capabilities: withNotifications(
              withClipboard(androidCaps(), read: CapabilityState.unsupported),
            ),
          )
          ..phoneNotifications = [
            // Yerel saat: görsel testler saat diliminden etkilenmez.
            note('1', time: DateTime(2026, 1, 5, 10, 30)),
            note(
              '2',
              app: 'Posta',
              title: 'Toplantı saati değişti',
              text:
                  'Yarınki toplantı 14.00 yerine 15.30\'da başlayacak. Uygun '
                  'olmayan varsa bugün haber versin.',
              time: DateTime(2026, 1, 5, 9, 12),
            ),
            note(
              '3',
              app: 'Müzik',
              title: 'Çalıyor',
              text: 'Uzun ince bir yoldayım',
              time: DateTime(2026, 1, 5, 8, 40),
              clearable: false,
            ),
          ],
  };
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        initialAppPrefsProvider.overrideWithValue(prefs),
        pairedAgentStoreProvider.overrideWithValue(
          FakeStore([
            agent('pc', name: 'Çalışma PC').copyWith(platform: 'windows'),
            agent('salon', name: 'Salon PC').copyWith(platform: 'windows'),
            agent('tel', name: 'Galaxy telefon').copyWith(platform: 'android'),
          ]),
        ),
        agentDiscoveryProvider.overrideWithValue(
          FakeDiscovery(const [
            DiscoveredAgent(
              deviceId: 'yeni',
              name: 'Yeni PC',
              host: '192.168.1.44',
              port: 47800,
              fingerprint: 'ab',
            ),
          ]),
        ),
        agentGatewayProvider.overrideWithValue(_Gateway(sessions)),
        localClipboardProvider.overrideWithValue(FakeLocalClipboard()),
        padDeviceProvider.overrideWithValue(FakePadDevice()),
        gamepadPeerFactoryProvider.overrideWithValue(FakeGamepadPeer.new),
        if (phone)
          btInputDeviceProvider.overrideWithValue(
            FakeBtInputDevice()
              ..paired = const [
                BtHost('DD', 'Salon PC', computer: true),
                BtHost('EE', 'OFIS', computer: true),
              ],
          ),
        filePrefsStoreProvider.overrideWithValue(FakeFilePrefs()),
        localAddressesProvider.overrideWith((ref) async => ['192.168.1.20']),
        adminGatewayProvider.overrideWith(
          (ref) async => FakeAdmin()
            ..settings_ = phone
                ? null
                : const AgentSettings(
                    elevationMethod: ElevationMethod.password,
                    port: 47800,
                    appVersion: '0.9.0',
                    allowClipboard: true,
                    allowAudio: false,
                    allowDirectCall: false,
                  ),
        ),
        if (!phone) desktopTrayProvider.overrideWithValue(FakeTray()),
        if (!phone)
          desktopShellProvider.overrideWithValue(
            FakeDesktopShell()..padStatus = const PadSetupStatus(),
          ),
        clientDescriptionProvider.overrideWithValue(
          ClientDescription(
            name: 'Kumandam',
            platform: phone ? 'android' : 'windows',
            appVersion: '0.9.0',
          ),
        ),
      ],
      child: RcApp(
        home: phone
            ? const PhoneShell(settings: SettingsPage(wide: false))
            : const PcShell(settings: SettingsPage(wide: true)),
      ),
    ),
  );
  await settle(t);
  return ProviderScope.containerOf(
    t.element(find.byType(phone ? PhoneShell : PcShell)),
  ).read(navProvider.notifier);
}

const btHosts = [btPc, BtHost('BB', 'Kulaklık')];

/// Bluetooth sayfasının durumları.
const btStates = {
  'yok': BtInputState(phase: BtPhase.unsupported),
  'izin': BtInputState(phase: BtPhase.permission),
  'kapalı': BtInputState(phase: BtPhase.off),
  'hata': BtInputState(phase: BtPhase.failed),
  'hazır': BtInputState(phase: BtPhase.ready, hosts: btHosts, host: btPc),
  'onay': BtInputState(
    phase: BtPhase.ready,
    hosts: btHosts,
    pending: btPc,
    notice: BtNotice.lost,
  ),
  'bağlı': BtInputState(phase: BtPhase.connected, hosts: btHosts, host: btPc),
};

FakeBtInputDevice btDeviceOf(WidgetTester t) =>
    ProviderScope.containerOf(t.element(find.byType(PhoneShell)))
            .read(btInputDeviceProvider)!
        as FakeBtInputDevice;

class _Gateway extends FakeGateway {
  _Gateway(this.byId);
  final Map<String, FakeAgentSession Function()> byId;
  @override
  Future<bool> reachable(PairedAgent a) async => byId.containsKey(a.deviceId);
  @override
  Future<AgentSession> open(PairedAgent a) async =>
      byId[a.deviceId]?.call() ??
      (throw RcUnreachableException(a.host, a.port));
}

const guardTabs = ['Siteler', 'Zaman', 'Kişiler', 'Koruma ve yönetim'];

/// Güvenlik ağının başlığını açar: PC'de sekme, telefonda kutu.
Future<void> openGuardTab(WidgetTester t, String title) async {
  await t.ensureVisible(find.text(title).last);
  await settle(t);
  await t.tap(find.text(title).last);
  await settle(t);
}

/// Bütün sayfaları sırayla açar ve her birinde [visit]'i çağırır.
Future<void> visitPages(
  WidgetTester t,
  NavNotifier nav, {
  required bool phone,
  required Future<void> Function(String page) visit,
}) async {
  Future<void> at(String name) async {
    await settle(t);
    await visit(name);
  }

  await at('Cihazlar');
  for (final s in DeviceSection.values) {
    if (s == DeviceSection.keys ||
        s == DeviceSection.notifications ||
        s == DeviceSection.camera ||
        (!phone && s == DeviceSection.gamepad)) {
      continue;
    }
    nav.openDevice('pc', section: s);
    await at('PC ${s.name}');
    if (s == DeviceSection.apps) {
      nav.setAppsView(AppsView.processes);
      await at('PC İşlemler');
    }
    if (s == DeviceSection.networkGuard) {
      final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
      // Dar yerde başlıklar sekme değil, ayrı sayfadır.
      final tabs = find.text('Özet').evaluate().isNotEmpty;
      for (final tab in guardTabs) {
        await openGuardTab(t, tab);
        await at('PC networkGuard $tab');
        if (!tabs) navigator.pop();
        await settle(t);
      }
      if (tabs) await openGuardTab(t, 'Özet');
      for (final open in ['Süreli izin ver', 'Yönettiğiniz cihaz']) {
        await t.ensureVisible(find.text(open));
        await settle(t);
        await t.tap(find.text(open));
        await at('PC networkGuard $open');
        navigator.pop();
        await settle(t);
      }
    }
    if (s == DeviceSection.call) {
      await t.ensureVisible(find.text('Görüşme iste'));
      await settle(t);
      await t.tap(find.text('Görüşme iste'));
      await at('PC görüşme sürüyor');
      nav.openSection(DeviceSection.audio);
      await at('PC görüşme satırı');
      nav.openSection(DeviceSection.call);
      await settle(t);
      await t.ensureVisible(find.text('Görüşmeyi bitir'));
      await settle(t);
      await t.tap(find.text('Görüşmeyi bitir'));
    }
  }
  nav.openSection(DeviceSection.files);
  await settle(t);
  await t.tap(find.text('Yerel Disk (C:)'));
  await at('PC klasör');
  for (final s in [
    DeviceSection.overview,
    DeviceSection.keys,
    DeviceSection.audio,
    if (!phone) DeviceSection.notifications,
    if (!phone) DeviceSection.camera,
  ]) {
    nav.openDevice('tel', section: s);
    await at('telefon ${s.name}');
  }
  final navigator = t.state<NavigatorState>(find.byType(Navigator).first);
  if (phone) {
    nav.openDevice('pc', section: DeviceSection.gamepad);
    await settle(t);
    for (final (name, page) in [
      (
        'Kol',
        GamepadScreen(
          deviceId: 'pc',
          layout: PadLayout.preset(PadProfile.general),
        ) as Widget,
      ),
      (
        'Kol düzenleyici',
        LayoutEditorScreen(
          layout: PadLayout.preset(PadProfile.race).copyWith(name: 'Ralli'),
        ),
      ),
    ]) {
      navigator.push(MaterialPageRoute<void>(builder: (_) => page));
      await at(name);
      navigator.pop();
      await settle(t);
    }
  }
  if (phone) {
    // Bekleme göstergesi hiç durmaz: sayfa hazır durumla açılır.
    final bt = btDeviceOf(t)..emit(btStates['yok']!);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const BluetoothInputPage()),
    );
    await settle(t);
    for (final MapEntry(:key, :value) in btStates.entries) {
      bt.emit(value);
      await at('Bluetooth $key');
    }
    for (final tab in ['Klavye', 'Kol']) {
      await t.tap(
        find.descendant(of: find.byType(TabBar), matching: find.text(tab)),
      );
      await at('Bluetooth $tab');
    }
    navigator.pop();
    await settle(t);
  }
  nav.openDevice('salon');
  await at('ulaşılamayan cihaz');
  nav.openDevice('salon', section: DeviceSection.networkGuard);
  await at('ulaşılamayan cihazın Güvenlik ağı');
  if (phone) {
    nav.openDevice('pc');
    nav.setMenu(true);
    await at('menü');
    nav.setMenu(false);
  }
  nav.openPage(RcPage.transfers);
  await at('Aktarımlar');
  nav.closeDevice();
  nav.openTab(RcTab.files);
  await at('Dosyalar, cihaz seçimi');
  nav.openTab(RcTab.balance);
  await at('Denge, cihaz seçimi');
  nav.openDevice('tel', section: DeviceSection.balance);
  await at('Denge, telefon');
  nav.openSettings(SettingsSection.thisDevice);
  await at('Bu cihaz');
  await t.tap(find.text('Yeni cihaz eşleştir'));
  await at('eşleştirme');
  final scroll = find
      .ancestor(
        of: find.byType(ThisDeviceScreen),
        matching: find.byType(Scrollable),
      )
      .first;
  await t.scrollUntilVisible(
    find.text('Eşleştirmeyi durdur'),
    100,
    scrollable: scroll,
  );
  await t.ensureVisible(find.text('Eşleştirmeyi durdur'));
  await settle(t);
  await t.tap(find.text('Eşleştirmeyi durdur'));
  await settle(t);
  nav.openPage(RcPage.settings);
  await at('Ayarlar');
  for (final s in SettingsSection.values) {
    nav.openSettings(s, deviceId: s == SettingsSection.devices ? 'pc' : null);
    await at('Ayarlar ${s.name}');
  }
  nav.openSettings(SettingsSection.devices, deviceId: 'pc', addresses: true);
  await at('Ayarlar adresler');
  for (final (name, page) in [
    ('Yardım', const HelpPage() as Widget),
    ('Yardım konusu', const HelpPage(topic: 'permissions')),
    ('Cihaz ekle', const AddDeviceScreen(initialHost: '192.168.1.44')),
  ]) {
    navigator.push(MaterialPageRoute<void>(builder: (_) => page));
    await at(name);
    navigator.pop();
    await settle(t);
  }
  navigator.push(
    MaterialPageRoute<void>(
      builder: (_) => GuidePage(firstOpen: true, onEnd: (_) {}),
    ),
  );
  await at('Rehber 1');
  for (final (i, label) in ['Başla', 'Devam', 'Devam'].indexed) {
    await t.tap(find.text(label));
    await at('Rehber ${i + 2}');
  }
  navigator.pop();
  await settle(t);
}
