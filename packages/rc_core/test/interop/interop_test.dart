@Tags(['interop'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Gerçek Go ajanını (`cmd/rc-testagent`) başlatır ve hazır satırını okur.
Future<(Process, Map<String, Object?>)> startAgent(
  String dataDir, {
  String? fsRoot,
}) async {
  final go =
      Platform.environment['GO'] ??
      (File(r'C:\Program Files\Go\bin\go.exe').existsSync()
          ? r'C:\Program Files\Go\bin\go.exe'
          : 'go');
  final p = await Process.start(go, [
    'run',
    './cmd/rc-testagent',
    '--data',
    dataDir,
    '--auto-approve',
    if (fsRoot != null) ...['--fs-root', fsRoot],
  ], workingDirectory: '../../windows-agent');
  final stderrBuf = StringBuffer();
  p.stderr.transform(utf8.decoder).listen(stderrBuf.write);
  final line = await p.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first
      .timeout(
        const Duration(minutes: 2),
        onTimeout: () =>
            throw StateError('rc-testagent hazır olmadı:\n$stderrBuf'),
      );
  return (p, jsonDecode(line) as Map<String, Object?>);
}

const me = ClientIdentity(
  clientId: 'interop-client',
  name: 'Birlikte Çalışma',
  platform: 'android',
  appVersion: '0.1.0',
);

void main() {
  late Process agent;
  late Map<String, Object?> ready;
  late Directory dir;
  late String fsRoot;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('rc-interop');
    final files = Directory('${dir.path}\\files')..createSync();
    fsRoot = files.resolveSymbolicLinksSync();
    (agent, ready) = await startAgent(
      '${dir.path}\\RemoteControl',
      fsRoot: fsRoot,
    );
  });
  tearDownAll(() async {
    await agent.stdin.close(); // stdin kapanınca ajan durur
    await agent.exitCode.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        agent.kill();
        return -1;
      },
    );
    await dir.delete(recursive: true);
  });

  int port() => ready['port'] as int;

  test('QR ve SAS eşleştirmesi, device.info, iptal', () async {
    final admin = await AdminClient.connect(
      port: ready['adminPort'] as int,
      token: ready['adminToken'] as String,
    );

    // QR yolu (yeni oturum; QR'daki host LAN IP'si olabilir, ajan loopback'te dinliyor).
    final offer = await admin.startPairing();
    final u = PairingUri.parse(offer.qrUri);
    expect(u.fingerprint, ready['fingerprint']);
    final qr = PairingUri(
      host: '127.0.0.1',
      port: port(),
      deviceId: u.deviceId,
      fingerprint: u.fingerprint,
      secret: u.secret,
      name: u.name,
    );
    final a1 = await pairWithQr(qr, me);
    expect(a1.deviceId, ready['deviceId']);
    expect(a1.token, hasLength(43));

    // Eşleşmiş bağlantı + device.info
    final c = await connectPaired(a1, me);
    final info = await deviceInfo(c);
    expect(info.platform, 'windows');
    expect(info.osVersion, startsWith('Windows'));
    await c.close();

    // SAS yolu: PC tarafındaki SAS ile kumandadaki aynı olmalı (auto-approve PC adına onaylar).
    final offer2 = await admin.startPairing();
    final sasEvent = admin.events.firstWhere(
      (e) => e.event == 'admin.pairing.sasPending',
    );
    final p = await SasPairing.begin(
      host: '127.0.0.1',
      port: port(),
      code: offer2.code,
      me: const ClientIdentity(
        clientId: 'interop-sas',
        name: 'SAS Telefonu',
        platform: 'android',
        appVersion: '0.1.0',
      ),
    );
    expect(
      (await sasEvent.timeout(const Duration(seconds: 5))).data['sas'],
      p.sas,
    );
    final a2 = await p.confirm();
    expect(a2.fingerprint, ready['fingerprint']);

    final devs = await admin.listDevices();
    expect(
      devs.map((d) => d.clientId),
      containsAll(['interop-client', 'interop-sas']),
    );

    // İptal: eski token reddedilir.
    await admin.revoke('interop-client');
    await expectLater(
      connectPaired(a1, me),
      throwsA(
        isA<RcPairingException>().having((e) => e.reason, 'reason', 'revoked'),
      ),
    );
    await admin.close();
  });

  test(
    'PC kontrolü: yetenekler, sistem bilgisi, işlemler, güç (dry-run)',
    () async {
      final admin = await AdminClient.connect(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      await admin.close();
      final agentInfo = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        const ClientIdentity(
          clientId: 'interop-pc',
          name: 'PC Kumandası',
          platform: 'android',
          appVersion: '0.1.0',
        ),
      );
      final c = await connectPaired(
        agentInfo,
        const ClientIdentity(
          clientId: 'interop-pc',
          name: 'PC Kumandası',
          platform: 'android',
          appVersion: '0.1.0',
        ),
      );
      final pc = PcControl(c);

      // rc-testagent oturum yardımcısı çalıştırmaz.
      final caps = await pc.capabilities();
      expect(caps.of(Cap.powerShutdown), CapabilityState.available);
      expect(caps.of(Cap.powerLock), CapabilityState.noSession);
      expect(caps.of(Cap.audioVolume), CapabilityState.noSession);
      expect(caps.sessionActive, isFalse);
      await expectLater(
        pc.audio(),
        throwsA(
          isA<RcRemoteException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );

      final s = await pc.systemInfo();
      expect(s.osVersion, startsWith('Windows'));
      expect(s.cpu.cores, greaterThan(0));
      expect(s.memory.totalBytes, greaterThan(s.memory.usedBytes));
      expect(s.disks.map((d) => d.mount.toUpperCase()), contains('C:'));

      final procs = await pc.processes();
      final self = procs.where(
        (p) => p.name.toLowerCase() == 'rc-testagent.exe',
      );
      expect(self, isNotEmpty);
      await expectLater(
        pc.killProcess(self.first.pid),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.code,
            'code',
            'permission_denied',
          ),
        ),
      );

      // Güç: rc-testagent her zaman dry-run; PC kapanmaz.
      final at = await pc.shutdown(delaySeconds: 300);
      expect(at.difference(DateTime.now().toUtc()).inSeconds, greaterThan(290));
      expect((await pc.powerState())!.action, PowerAction.shutdown);
      expect(await pc.cancelPower(), isTrue);
      expect(await pc.powerState(), isNull);
      await c.close();
    },
  );

  test('yanlış parmak izi ile bağlantı reddedilir', () async {
    await expectLater(
      RcConnection.connect(
        host: '127.0.0.1',
        port: port(),
        pinnedFingerprint: '00' * 32,
      ),
      throwsA(isA<RcPinMismatchException>()),
    );
  });

  test('dosyalar: fs.*, kesilip devam eden indirme ve yükleme', () async {
    final admin = await AdminClient.connect(
      port: ready['adminPort'] as int,
      token: ready['adminToken'] as String,
    );
    final u = PairingUri.parse((await admin.startPairing()).qrUri);
    await admin.close();
    const who = ClientIdentity(
      clientId: 'interop-files',
      name: 'Dosya Kumandası',
      platform: 'android',
      appVersion: '0.1.0',
    );
    final paired = await pairWithQr(
      PairingUri(
        host: '127.0.0.1',
        port: port(),
        deviceId: u.deviceId,
        fingerprint: u.fingerprint,
        secret: u.secret,
        name: u.name,
      ),
      who,
    );
    final c = await connectPaired(paired, who);
    final fs = FsClient(c);
    final caps = await PcControl(c).capabilities();
    expect(caps.of('fs.read'), CapabilityState.available);
    expect(caps.of('fs.recycle'), CapabilityState.noSession);

    // Yalnız --fs-root kökü görünür; dışı yasak.
    final roots = await fs.roots();
    expect(roots.roots.map((r) => r.path.toLowerCase()), [
      fsRoot.toLowerCase(),
    ]);
    await expectLater(
      fs.list(r'C:\Windows'),
      throwsA(
        isA<RcRemoteException>().having(
          (e) => e.code,
          'code',
          'permission_denied',
        ),
      ),
    );

    final content = Uint8List.fromList(
      List.generate(8 << 20, (i) => (i * 7919 + (i >> 13)) & 0xff),
    );
    final digest = sha256.convert(content);
    final src = fs.join(fsRoot, 'kaynak.bin');
    File(src).writeAsBytesSync(content);
    final listing = await fs.list(fsRoot);
    expect(listing.entries.single.name, 'kaynak.bin');
    expect(listing.entries.single.size, content.length);

    final tc = TransferClient(paired);
    addTearDown(tc.close);

    // İndirme: ~3 MiB'de iptal, ETag ile devam.
    final part = File('${dir.path}\\indirilen.part');
    var t = tc.download(src, part);
    t.progress.listen((p) {
      if (p.transferred >= 3 << 20) t.cancel();
    });
    var r = await t.done;
    expect(r.completed, isFalse);
    final cut = part.lengthSync();
    expect(cut, inInclusiveRange(3 << 20, (8 << 20) - 1));
    final resumed = <TransferProgress>[];
    t = tc.download(src, part, etag: r.etag);
    t.progress.listen(resumed.add);
    r = await t.done;
    expect(r.completed, isTrue);
    expect(r.restarted, isFalse);
    expect(resumed.first.transferred, greaterThan(cut));
    expect(sha256.convert(part.readAsBytesSync()), digest);

    // Yükleme: ~3 MiB'de iptal, ajandaki yarım parçadan devam.
    final dst = fs.join(fsRoot, 'yuklenen.bin');
    final local = File('${dir.path}\\yerel.bin')..writeAsBytesSync(content);
    t = tc.upload(local, dst);
    t.progress.listen((p) {
      if (p.transferred >= 3 << 20) t.cancel();
    });
    expect((await t.done).completed, isFalse);
    expect(File(dst).existsSync(), isFalse);
    final up = <TransferProgress>[];
    t = tc.upload(local, dst);
    t.progress.listen(up.add);
    expect((await t.done).completed, isTrue);
    expect(
      up.first.transferred,
      greaterThan(0),
      reason: 'kaldığı yerden sürmeli',
    );
    expect(sha256.convert(File(dst).readAsBytesSync()), digest);

    // Hedef var, overwrite kapalı → çakışma.
    await expectLater(
      tc.upload(local, dst).done,
      throwsA(isA<RcTransferConflict>()),
    );
    await c.close();
  });
}
