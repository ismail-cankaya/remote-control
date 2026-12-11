import 'dart:convert';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
