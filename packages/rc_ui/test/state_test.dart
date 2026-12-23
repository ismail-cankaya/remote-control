import 'dart:convert';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'fakes.dart';

BonsoirService svc(
  Map<String, String> attr, {
  List<String> hosts = const ['fe80::1', '192.168.1.20'],
  int port = 47800,
}) => BonsoirService(
  name: 'Ofis PC',
  type: '_rcontrol._tcp',
  port: port,
  hostAddresses: hosts,
  attributes: attr,
);

void main() {
  group('mDNS TXT', () {
    final ok = {
      'v': '1',
      'id': 'pc-1',
      'name': 'Çalışma Masası',
      'platform': 'windows',
      'fp': fp,
    };

    test('geçerli kayıt; IPv4 adres tercih edilir', () {
      final a = BonsoirAgentDiscovery.toAgent(svc(ok))!;
      expect(a.deviceId, 'pc-1');
      expect(a.name, 'Çalışma Masası');
      expect(a.host, '192.168.1.20');
      expect(a.fingerprint, fp);
    });

    for (final (name, attr) in [
      ('v=2', {...ok, 'v': '2'}),
      ('id yok', {...ok}..remove('id')),
      ('fp kısa', {...ok, 'fp': 'abcd'}),
    ]) {
      test(
        'reddedilir: $name',
        () => expect(BonsoirAgentDiscovery.toAgent(svc(attr)), isNull),
      );
    }

    test('çözülmemiş (adressiz) hizmet reddedilir', () {
      expect(BonsoirAgentDiscovery.toAgent(svc(ok, hosts: const [])), isNull);
    });
  });

  group('SecurePairedAgentStore', () {
    test('kaydet/yükle ve kalıcı clientId', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final s = SecurePairedAgentStore();
      expect(await s.load(), isEmpty);
      await s.save([agent('pc-1'), agent('pc-2')]);
      final loaded = await SecurePairedAgentStore().load();
      expect(loaded.map((a) => a.deviceId), ['pc-1', 'pc-2']);
      expect(loaded.first.token, 't-pc-1');
      final id = await s.clientId();
      expect(id, hasLength(36));
      expect(await SecurePairedAgentStore().clientId(), id);
    });

    test('bozuk kayıt atlanır, diğerleri korunur', () async {
      FlutterSecureStorage.setMockInitialValues({
        'rc.pairedAgents.v1': jsonEncode([
          {'deviceId': 'eksik'},
          agent('pc-1').toJson(),
        ]),
      });
      expect((await SecurePairedAgentStore().load()).single.deviceId, 'pc-1');
    });
  });

  group('cihaz kaydı', () {
    (ProviderContainer, _SlowStore) make({
      List<PairedAgent>? agents,
      AgentDiscovery? discovery,
      FakeGateway? gateway,
      AppPrefs prefs = const AppPrefs(),
    }) {
      final store = _SlowStore(agents ?? [agent('pc-1')]);
      final c = ProviderContainer(
        overrides: [
          initialAppPrefsProvider.overrideWithValue(prefs),
          appPrefsStoreProvider.overrideWithValue(FakePrefsStore()),
          pairedAgentStoreProvider.overrideWithValue(store),
          agentDiscoveryProvider.overrideWithValue(
            discovery ?? FakeDiscovery(),
          ),
          agentGatewayProvider.overrideWithValue(gateway ?? FakeGateway()),
        ],
      );
      addTearDown(c.dispose);
      return (c, store);
    }

    test('aynı anda gelen adres ve platform birbirini ezmez', () async {
      final (c, store) = make();
      final n = c.read(pairedAgentsProvider.notifier);
      const vpn = (host: '100.64.0.7', port: 47800);
      await Future.wait([
        n.promote('pc-1', vpn),
        n.setInfo('pc-1', platform: 'windows', osVersion: 'Windows 11'),
      ]);
      final a = store.agents.single;
      expect(a.addresses.first, vpn);
      expect((a.platform, a.osVersion), ('windows', 'Windows 11'));
    });

    test('yazılamayan değişiklik sonrakini engellemez', () async {
      final (c, store) = make();
      final n = c.read(pairedAgentsProvider.notifier);
      store.fail = true;
      await expectLater(n.rename('pc-1', 'Salon'), throwsStateError);
      store.fail = false;
      await n.rename('pc-1', 'Ofis');
      expect(store.agents.single.displayName, 'Ofis');
    });

    test('rename: boş ad siler, uzun ad kırpılır', () async {
      final (c, store) = make();
      final n = c.read(pairedAgentsProvider.notifier);
      await n.rename('pc-1', ' Salon ');
      expect(store.agents.single.customName, 'Salon');
      await n.rename('pc-1', '  ');
      expect(store.agents.single.customName, isNull);
      await n.rename('pc-1', 'x' * 80);
      expect(store.agents.single.customName, hasLength(64));
    });

    test('yeniden eşleştirmede görünen ad korunur', () async {
      final (c, store) = make();
      final n = c.read(pairedAgentsProvider.notifier);
      await n.rename('pc-1', 'Salon');
      await n.add(agent('pc-1', name: 'Yeni ad'));
      expect(store.agents.single.name, 'Yeni ad');
      expect(store.agents.single.displayName, 'Salon');
    });

    test('ek adres: tekrar eklenmez, sınır yok, sonuncusu silinmez', () async {
      final (c, store) = make();
      final n = c.read(pairedAgentsProvider.notifier);
      AgentAddress ip(int i) => (host: '10.0.0.$i', port: 47800);
      for (var i = 1; i <= 8; i++) {
        await n.addAddress('pc-1', ip(i));
      }
      final saves = store.saves;
      await n.addAddress('pc-1', ip(2));
      expect(store.saves, saves);
      await n.addAddress('pc-1', ip(9), name: ' Ev ');
      expect(store.agents.single.addresses, hasLength(10));
      expect(store.agents.single.addressNames, {ip(9): 'Ev'});
      await n.nameAddress('pc-1', ip(9), '  ');
      expect(store.agents.single.addressNames, isEmpty);
      for (final a in store.agents.single.addresses) {
        await n.removeAddress('pc-1', a);
      }
      expect(store.agents.single.addresses, [ip(1)]);
    });

    test('oturum açılınca tür bir kez kaydedilir', () async {
      final (c, store) = make();
      final sub = c.listen(agentSessionProvider('pc-1'), (_, _) {});
      await c.read(agentSessionProvider('pc-1').future);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.agents.single.platform, 'windows');
      expect(store.agents.single.osVersion, sampleInfo.osVersion);
      expect(store.saves, 1);
      sub.close();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      c.listen(agentSessionProvider('pc-1'), (_, _) {});
      await c.read(agentSessionProvider('pc-1').future);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(store.saves, 1);
    });

    test('presence: bağlı, ağda, görünmüyor; oturum başlatmaz', () async {
      final gw = FakeGateway();
      final (c, _) = make(
        agents: [agent('pc-1'), agent('pc-2')],
        gateway: gw,
        discovery: FakeDiscovery([
          const DiscoveredAgent(
            deviceId: 'pc-1',
            name: 'PC',
            host: '192.168.1.20',
            port: 47800,
            fingerprint: fp,
          ),
        ]),
      );
      Presence of(String id) => c.read(presenceProvider(id));
      c.listen(presenceProvider('pc-1'), (_, _) {});
      c.listen(presenceProvider('pc-2'), (_, _) {});
      await pumpEventQueue();
      expect(of('pc-1'), Presence.onNetwork);
      expect(of('pc-2'), Presence.notSeen);
      expect(gw.openCalls, 0);
      final sub = c.listen(agentSessionProvider('pc-1'), (_, _) {});
      await c.read(agentSessionProvider('pc-1').future);
      expect(of('pc-1'), Presence.connected);
      sub.close(); // presence dinleniyor olsa da oturum kapanır
      await pumpEventQueue();
      expect(gw.session.closed, isTrue);
      expect(of('pc-1'), Presence.onNetwork);
    });

    test('ağda arama kapalıyken mDNS dinlenmez, durum bilinmez', () async {
      final d = _CountingDiscovery();
      final (c, _) = make(
        discovery: d,
        prefs: const AppPrefs(discovery: false),
      );
      c.listen(discoveredAgentsProvider, (_, _) {});
      await c.read(pairedAgentsProvider.future);
      await pumpEventQueue();
      expect(d.watches, 0);
      expect(c.read(discoveredAgentsProvider), isEmpty);
      expect(c.read(presenceProvider('pc-1')), Presence.unknown);
      await c
          .read(appPrefsProvider.notifier)
          .change((p) => p.copyWith(discovery: true));
      await pumpEventQueue();
      expect(d.watches, 1);
    });
  });
}

/// Yazması geciken depo: yarışları görünür kılar.
class _SlowStore extends FakeStore {
  _SlowStore(super.initial);
  var saves = 0;
  var fail = false;
  @override
  Future<void> save(List<PairedAgent> a) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (fail) throw StateError('yazılamadı');
    saves++;
    await super.save(a);
  }
}

class _CountingDiscovery implements AgentDiscovery {
  var watches = 0;
  @override
  Stream<List<DiscoveredAgent>> watch() {
    watches++;
    return Stream.value(const []);
  }
}
