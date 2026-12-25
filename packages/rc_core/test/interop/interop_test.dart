@Tags(['interop'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

/// Birlikte çalışma testlerinin koştuğu ajanlar: Go (`windows-agent/cmd/rc-testagent`)
/// ve JVM (`mobile-app/android/agent-core`, Android ajanının çekirdeği).
enum AgentKind { go, jvm }

/// `RC_INTEROP_AGENTS` (virgülle ayrılmış; varsayılan `go,jvm`).
List<AgentKind> interopAgents() =>
    (Platform.environment['RC_INTEROP_AGENTS'] ?? 'go,jvm')
        .split(',')
        .map((s) => AgentKind.values.byName(s.trim()))
        .toList();

/// JDK 17+ (JVM test ajanı için): `RC_JAVA_HOME`, `JAVA_HOME` veya Android Studio'nun JBR'si.
String javaHome() {
  final env = Platform.environment;
  const studio = r'C:\Program Files\Android\Android Studio\jbr';
  return env['RC_JAVA_HOME'] ??
      (Directory(studio).existsSync() ? studio : null) ??
      env['JAVA_HOME'] ??
      (throw StateError('JDK 17+ bulunamadı: RC_JAVA_HOME ayarlayın'));
}

Future<void>? _jvmBuild;

/// JVM test ajanını (`:agent-core:installDist`) bir kez derler.
Future<void> buildJvmAgent() => _jvmBuild ??= () async {
  final dir = Directory('../../mobile-app/android').absolute.path;
  final sep = Platform.pathSeparator;
  final r = await Process.run(
    Platform.isWindows ? '$dir${sep}gradlew.bat' : '$dir${sep}gradlew',
    [':agent-core:installDist', '-q', '--console=plain'],
    workingDirectory: dir,
    environment: {'JAVA_HOME': javaHome()},
    runInShell: Platform.isWindows,
  );
  if (r.exitCode != 0) {
    throw StateError('JVM test ajanı derlenemedi:\n${r.stdout}\n${r.stderr}');
  }
}();

/// Gerçek ajanı başlatır ve hazır satırını okur.
Future<(Process, Map<String, Object?>)> startAgent(
  String dataDir, {
  String? fsRoot,
  AgentKind kind = AgentKind.go,
}) async {
  final args = [
    '--data',
    dataDir,
    '--auto-approve',
    if (fsRoot != null) ...['--fs-root', fsRoot],
    '--screen-fake', // Go: sahte yardımcı; JVM: sahte telefon ekranı
    if (kind == AgentKind.jvm)
      '--camera-fake'
    else ...[
      '--support-fake',
      '$dataDir-ticket',
    ],
  ];
  final Process p;
  if (kind == AgentKind.go) {
    final go =
        Platform.environment['GO'] ??
        (File(r'C:\Program Files\Go\bin\go.exe').existsSync()
            ? r'C:\Program Files\Go\bin\go.exe'
            : 'go');
    p = await Process.start(go, [
      'run',
      './cmd/rc-testagent',
      ...args,
    ], workingDirectory: '../../windows-agent');
  } else {
    await buildJvmAgent();
    final lib = Directory(
      '../../mobile-app/build/agent-core/install/rc-testagent-jvm/lib',
    ).absolute.path;
    final java =
        '${javaHome()}${Platform.pathSeparator}bin${Platform.pathSeparator}java';
    p = await Process.start(java, [
      '-cp',
      '$lib${Platform.pathSeparator}*',
      'io.rcontrol.agent.testagent.MainKt',
      ...args,
    ]);
  }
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

/// Yerel kanal, Yönetici Modu açık. Android ajanında bu mod yoktur.
Future<AdminClient> _elevatedAdmin({
  required int port,
  required String token,
}) async {
  final a = await AdminClient.connect(port: port, token: token);
  try {
    await a.elevation.begin(password: 'test-parola');
  } on RcRemoteException catch (e) {
    if (e.code != 'unknown_method') rethrow;
  }
  return a;
}

void main() {
  for (final kind in interopAgents()) {
    group(kind.name, () => agentTests(kind));
  }
}

void agentTests(AgentKind kind) {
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
      kind: kind,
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

  test('misafir yalnız izler, dosyaya ve ötekilere erişemez', () async {
    final admin = await _elevatedAdmin(
      port: ready['adminPort'] as int,
      token: ready['adminToken'] as String,
    );
    addTearDown(admin.close);
    const guest = ClientIdentity(
      clientId: 'interop-guest',
      name: 'Misafir',
      platform: 'android',
      appVersion: '0.1.0',
    );
    final offer = await admin.startPairing(guest: const Duration(minutes: 5));
    final u = PairingUri.parse(offer.qrUri);
    final a = await pairWithQr(
      PairingUri(
        host: '127.0.0.1',
        port: port(),
        deviceId: u.deviceId,
        fingerprint: u.fingerprint,
        secret: u.secret,
        name: u.name,
      ),
      guest,
    );
    final left = a.guestUntil!.difference(DateTime.now());
    expect(left.inSeconds, inInclusiveRange(4 * 60, 5 * 60 + 5));
    final row = (await admin.listDevices()).singleWhere(
      (d) => d.clientId == guest.clientId,
    );
    expect(row.guestUntil, isNotNull);

    final c = await connectPaired(a, guest);
    addTearDown(c.close);
    final caps = Capabilities.fromJson(await c.request('device.capabilities'));
    expect(caps.guest, isTrue);
    expect(caps.of(Cap.fsRead), CapabilityState.unsupported);
    await c.request('screen.monitors');
    for (final method in ['fs.roots', 'power.lock', 'system.info']) {
      await expectLater(
        c.request(method),
        throwsA(
          isA<RcRemoteException>().having((e) => e.reason, method, 'guest'),
        ),
      );
    }

    // İptal, misafirin açık bağlantısını da kapatır.
    await admin.revoke(guest.clientId);
    await c.done.timeout(const Duration(seconds: 5));
    await expectLater(
      connectPaired(a, guest),
      throwsA(
        isA<RcPairingException>().having((e) => e.reason, 'reason', 'revoked'),
      ),
    );
  });

  test('QR ve SAS eşleştirmesi, device.info, iptal', () async {
    final admin = await _elevatedAdmin(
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
    expect(info.platform, kind == AgentKind.go ? 'windows' : 'android');
    expect(
      info.osVersion,
      startsWith(kind == AgentKind.go ? 'Windows' : 'Android'),
    );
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

  // --run-skipped atlananları da koşturduğu için platforma özgü testler koşulla eklenir.
  if (kind == AgentKind.go) {
    test(
      'Yönetici Modu: yetkisiz ayar değişmez, yetki bağlantıyla biter',
      () async {
        Future<AdminClient> open() => AdminClient.connect(
          port: ready['adminPort'] as int,
          token: ready['adminToken'] as String,
        );
        final required = throwsA(
          isA<RcRemoteException>().having(
            (e) => e.reason,
            'reason',
            'admin_required',
          ),
        );
        final a = await open();
        await expectLater(a.setAllowSas(true), required);
        await expectLater(a.startPairing(), required);
        expect((await a.settings()).elevationIdleMinutes, 10);
        final opened = a.elevation.changes.first;
        final st = await a.elevation.begin(password: 'test-parola');
        expect(st.active, isTrue);
        expect(st.idle, const Duration(minutes: 10));
        expect((await opened).active, isTrue);
        expect((await a.setElevationIdle(15)).elevationIdleMinutes, 15);
        await a.setElevationIdle(10);
        // Denetim günlüğü: yapılanlar yazılmış ve zincir sağlam.
        final page = await a.audit.list(const AuditFilter());
        expect(
          page.entries.map((e) => (e.action, e.result)),
          containsAllInOrder([
            ('audit.list', AuditResult.allowed),
            ('admin.settings.set', AuditResult.allowed),
            ('elevation.begin', AuditResult.allowed),
            ('admin.pairing.start', AuditResult.denied),
          ]),
        );
        expect(page.clients['local'], 'Bu bilgisayar');
        final report = await a.audit.verify();
        expect(report.ok, isTrue);
        expect((await a.audit.verify(known: report.last)).ok, isTrue);
        final fake = AuditMark(report.last!.id, report.last!.at, 'cd' * 32);
        expect(
          (await a.audit.verify(known: fake)).problems.single.kind,
          AuditProblemKind.rewritten,
        );
        final b = await open();
        expect((await b.elevation.status()).active, isFalse);
        await expectLater(b.setAllowSas(true), required);
        expect((await a.elevation.end()).active, isFalse);
        await expectLater(a.setAllowSas(true), required);
        await a.close();
        await b.close();
      },
    );

    test('görüşme: istek, bilet, sinyal ve bitiş', () async {
      const id = ClientIdentity(
        clientId: 'interop-call',
        name: 'Görüşen Telefon',
        platform: 'android',
        appVersion: '0.1.0',
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      final info = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(info, id);
      final phone = SupportClient(c.requestWithTimeout, c.events);
      final pc = admin.support;
      await expectLater(
        phone.request({SupportMedium.pcMic}),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.reason,
            'reason',
            'admin_required',
          ),
        ),
      );
      await ElevationClient(
        c.requestWithTimeout,
        c.events,
      ).begin(password: 'test-parola');

      final states = <SupportState>[];
      final sub = phone.events.listen((e) {
        if (e is SupportStateChanged) states.add(e.state);
      });
      final offered = phone.events.firstWhere((e) => e is SupportSdp);
      final call = await phone.request({...SupportMedium.values});
      final file = File('${dir.path}\\RemoteControl-ticket');
      for (var i = 0; i < 100 && !file.existsSync(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final ticket = file.readAsStringSync();
      await expectLater(pc.join('yanlış'), throwsA(isA<RcRemoteException>()));
      final joined = await pc.join(ticket);
      expect(joined.callId, call);
      expect(joined.name, id.name);
      expect(joined.media, {...SupportMedium.values});
      await expectLater(pc.join(ticket), throwsA(isA<RcRemoteException>()));

      String sdp(String type) =>
          'v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\n'
          'm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\n'
          'a=rtpmap:111 opus/48000/2\r\na=mid:0\r\na=sendrecv\r\n'
          'a=setup:$type\r\n';
      await pc.offer(call, sdp('actpass'));
      expect(((await offered) as SupportSdp).sdp, contains('actpass'));
      final answered = pc.events.firstWhere((e) => e is SupportSdp);
      await phone.answer(call, sdp('active'));
      expect(((await answered) as SupportSdp).sdp, contains('setup:active'));
      final active = phone.events.firstWhere(
        (e) => e is SupportStateChanged && e.state == SupportState.active,
      );
      await pc.connected(call);
      await active;
      expect(states, contains(SupportState.connecting));

      final media = phone.events.firstWhere((e) => e is SupportMediaChanged);
      await phone.close(call, SupportMedium.adminMic);
      expect(((await media) as SupportMediaChanged).media, {
        SupportMedium.pcMic,
        SupportMedium.pcCam,
        SupportMedium.adminCam,
      });
      final lost = pc.events.firstWhere((e) => e is SupportMediaChanged);
      await pc.close(call, SupportMedium.pcCam, failed: true);
      expect(((await lost) as SupportMediaChanged).failed, SupportMedium.pcCam);
      // Kapatılan ortam yeniden sorularak eklenir.
      final grown = pc.events.firstWhere(
        (e) => e is SupportMediaChanged && e.added.isNotEmpty,
      );
      await phone.add(call, {SupportMedium.pcCam, SupportMedium.adminMic});
      expect(((await grown) as SupportMediaChanged).added, {
        SupportMedium.adminMic,
        SupportMedium.pcCam,
      });
      await expectLater(
        phone.add(call, {SupportMedium.pcMic}),
        throwsA(isA<RcRemoteException>()),
      );
      final atPhone = phone.events.firstWhere((e) => e is SupportEnded);
      final atPc = pc.events.firstWhere((e) => e is SupportEnded);
      await pc.end(call);
      expect(((await atPhone) as SupportEnded).reason, SupportEnd.userEnded);
      expect(((await atPc) as SupportEnded).callId, call);
      await pc.left(call);

      await sub.cancel();
      await admin.revoke(id.clientId);
      await admin.close();
      await c.close();
    });

    test('mesajlaşma iki yönde, tekrar eleme', () async {
      const id = ClientIdentity(
        clientId: 'interop-chat',
        name: 'Yazışan Telefon',
        platform: 'android',
        appVersion: '0.1.0',
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      final info = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(info, id);
      final phone = MessageClient(c.requestWithTimeout, c.events);
      final pc = admin.chat(id.clientId);
      expect(
        (await PcControl(c).capabilities()).of(Cap.messageChat),
        CapabilityState.available,
      );
      final atPc = pc.events.first;
      final key = newMessageKey();
      final sent = await phone.send(key, 'şğü 👋\nikinci satır');
      expect(((await atPc) as ChatReceived).message.text, sent.text);
      expect((await phone.send(key, sent.text)).id, sent.id);
      final atPhone = phone.events.firstWhere(
        (e) => e is ChatReceived && e.message.fromPc,
      );
      final reply = await pc.send(newMessageKey(), 'yanıt');
      expect(((await atPhone) as ChatReceived).message.id, reply.id);
      final page = await phone.list();
      expect([for (final m in page.messages) m.id], [sent.id, reply.id]);
      expect((page.unread, page.more), (1, false));
      final seen = pc.events.firstWhere((e) => e is ChatRead);
      expect(await phone.read(reply.id), 0);
      expect(((await seen) as ChatRead).upTo, reply.id);
      expect((await pc.list()).messages.last.read, isTrue);
      final conv = (await admin.conversations()).singleWhere(
        (x) => x.clientId == id.clientId,
      );
      expect((conv.unread, conv.last?.id), (1, reply.id));
      await admin.revoke(id.clientId);
      await admin.close();
      await c.close();
    });

    test('uzaktan ayarlar ve sıkı mod', () async {
      const id = ClientIdentity(
        clientId: 'interop-remote',
        name: 'Uzak Yönetici',
        platform: 'android',
        appVersion: '0.1.0',
      );
      Matcher denied(String reason) => throwsA(
        isA<RcRemoteException>().having((e) => e.reason, 'reason', reason),
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      final info = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(info, id);
      final remote = RemoteAdminClient(c.requestWithTimeout, c.events);
      final elevation = ElevationClient(c.requestWithTimeout, c.events);
      final caps = await PcControl(c).capabilities();
      expect(caps.of(Cap.adminRemote), CapabilityState.available);
      expect((await remote.settings()).strictMode, isFalse);
      await expectLater(
        remote.change(allowClipboard: false),
        denied('admin_required'),
      );
      await elevation.begin(password: 'test-parola');

      final seen = admin.events.firstWhere(
        (e) => e.event == AdminChange.settings.event,
      );
      expect(
        (await remote.change(allowClipboard: false)).allowClipboard,
        isFalse,
      );
      expect(AgentSettings.fromJson((await seen).data).allowClipboard, isFalse);
      await remote.change(allowClipboard: true);
      await expectLater(
        c.requestWithTimeout('admin.settings.set', {
          'allowSas': true,
        }, const Duration(seconds: 5)),
        denied('pc_only'),
      );
      expect(
        (await remote.listDevices()).map((d) => d.clientId),
        contains(id.clientId),
      );

      await elevation.end();
      final strict = elevation.changes.firstWhere((s) => s.reason == 'strict');
      await admin.setStrictMode(true);
      expect((await strict).strict, isTrue);
      await PcControl(c).systemInfo();
      await expectLater(PcControl(c).processes(), denied('admin_required'));
      await expectLater(FsClient(c).roots(), denied('admin_required'));
      await elevation.begin(password: 'test-parola');
      await PcControl(c).processes();
      await admin.setStrictMode(false);

      // Kendi eşleşmesini kaldıran kumanda yanıtı alır, sonra bağlantı kapanır.
      await remote.revoke(id.clientId);
      await c.done;
      await admin.close();
    });

    test('dijital denge: sınır, yönetici hesabı, bugün uygulama', () async {
      const id = ClientIdentity(
        clientId: 'interop-balance',
        name: 'Denge Kumandası',
        platform: 'android',
        appVersion: '0.1.0',
      );
      Matcher denied(String reason) => throwsA(
        isA<RcRemoteException>().having((e) => e.reason, 'reason', reason),
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      final info = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(info, id);
      final balance = BalanceClient(c.requestWithTimeout, c.events);
      final elevation = ElevationClient(c.requestWithTimeout, c.events);
      expect(
        (await PcControl(c).capabilities()).of(Cap.balanceLimit),
        CapabilityState.available,
      );
      final accounts = await balance.get();
      final child = accounts.singleWhere((a) => !a.admin);
      final parent = accounts.singleWhere((a) => a.admin);
      expect(child.current, isTrue);
      await expectLater(
        balance.save(child.sid, minutes: 60, action: BalanceAction.warn),
        denied('admin_required'),
      );
      expect((await elevation.status()).accountRequired, isFalse);
      await elevation.begin(password: 'test-parola');
      // Tek yönetici hesabına sınır konamaz.
      await expectLater(
        balance.save(parent.sid, minutes: 60, action: BalanceAction.warn),
        denied('no_other_admin'),
      );
      final changed = admin.balance.changes.first;
      final after = await balance.save(
        child.sid,
        minutes: 60,
        action: BalanceAction.warn,
      );
      await changed;
      final rule = after.singleWhere((a) => a.sid == child.sid).limit!;
      expect((rule.minutes, rule.action), (60, BalanceAction.warn));
      // Kendi parolasıyla açılmış yerel yetki düşer; artık yönetici hesabı gerekir.
      expect((await admin.elevation.status()).active, isFalse);
      expect((await admin.elevation.status()).accountRequired, isTrue);
      // Kullanım saati, istisna ve geçerli kural.
      final windowed = (await balance.hours(child.sid, const [
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '00:00', to: '12:00'),
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '12:00', to: '00:00'),
      ], BalanceAction.lock)).singleWhere((a) => a.sid == child.sid);
      expect(windowed.hours!.windows, hasLength(2));
      expect(windowed.hours!.until, isNull, reason: 'bütün gün serbest');
      expect(windowed.limit!.id, rule.id);
      expect(windowed.now!.rule, rule.id);
      final free = (await balance.exempt(
        child.sid,
        'start:ders',
        true,
      )).singleWhere((a) => a.sid == child.sid);
      expect(free.exempt.single.id, 'start:ders');
      await balance.exempt(child.sid, 'start:ders', false);
      await balance.remove(child.sid, windowed.hours!.id);
      final off = (await balance.save(
        child.sid,
        minutes: 60,
        action: BalanceAction.warn,
        offDays: [1, 2, 3, 4, 5, 6, 7],
      )).singleWhere((a) => a.sid == child.sid);
      expect((off.limit!.off, off.now!.reason), (true, BalanceReason.dayOff));
      await balance.save(
        child.sid,
        minutes: 60,
        action: BalanceAction.warn,
        offDays: [],
      );
      // Ek süre: bilgisayardan yetkisiz istenir, telefondan verilir; ikinci yanıt eklemez.
      await admin.balance.ask(rule.id);
      final asked = (await balance.get())
          .singleWhere((a) => a.sid == child.sid)
          .limit!;
      expect(asked.asking, isTrue);
      Future<BalanceList> give() => balance.answer(
        child.sid,
        rule.id,
        request: asked.request!.id,
        minutes: 30,
      );
      final given = (await give()).singleWhere((a) => a.sid == child.sid);
      expect(given.limit!.extra, const Duration(minutes: 30));
      expect(given.limit!.remaining, greaterThan(const Duration(minutes: 80)));
      await expectLater(give(), denied('answered'));
      await expectLater(admin.balance.ask(rule.id), denied('too_soon'));
      await expectLater(
        balance.ask(rule.id),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.code,
            'code',
            'unknown_method',
          ),
        ),
      );
      await expectLater(
        admin.elevation.begin(password: 'test-parola'),
        denied('account_required'),
      );
      await expectLater(
        admin.elevation.begin(password: 'test-parola', account: 'cocuk'),
        denied('not_admin'),
      );
      await admin.elevation.begin(password: 'test-parola', account: 'yonetici');
      final skipped = await admin.balance.skip(child.sid, rule.id, true);
      expect(
        skipped.singleWhere((a) => a.sid == child.sid).limit!.skipped,
        isTrue,
      );
      // Uygulama sınırı: öndeki uygulama sayılır, listeden seçilene ayrı kural.
      final withApp = await admin.balance.save(
        child.sid,
        app: 'steam:42',
        minutes: 30,
        action: BalanceAction.dim,
      );
      expect(
        withApp.expand((a) => a.appRules).single.action,
        BalanceAction.dim,
      );
      final kid = withApp.singleWhere((a) => a.sid == child.sid);
      expect(kid.apps, isNotNull);
      expect(kid.limit!.id, rule.id);
      expect(kid.appRules.single.app!.id, 'steam:42');
      // Test ajanında uygulama listesini okuyan yardımcı yoktur.
      await expectLater(
        balance.apps(),
        throwsA(
          isA<RcRemoteException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );
      await admin.balance.remove(child.sid, kid.appRules.single.id);
      await admin.balance.remove(child.sid, rule.id);
      expect((await admin.elevation.status()).accountRequired, isFalse);
      // Ortak hesap: parola doğrulanınca tek yöneticinin kendi hesabına da sınır konur.
      await elevation.begin(password: 'test-parola');
      await expectLater(
        balance.share(
          parent.sid,
          true,
          account: 'yonetici',
          password: 'yanlis',
        ),
        denied('bad_password'),
      );
      final shared = await balance.share(
        parent.sid,
        true,
        account: 'yonetici',
        password: 'test-parola',
      );
      expect(shared.singleWhere((a) => a.sid == parent.sid).shared, isTrue);
      expect(shared.parent!.set, isFalse);
      expect(shared.parent!.account, contains('yonetici'));
      await expectLater(
        balance.save(parent.sid, minutes: 60, action: BalanceAction.lock),
        denied('shared_action'),
      );
      final own = (await balance.save(
        parent.sid,
        minutes: 60,
        action: BalanceAction.dim,
      )).singleWhere((a) => a.sid == parent.sid);
      expect((own.limit!.action, own.canAdmin), (BalanceAction.dim, true));
      // Ebeveyn parolası konunca Yönetici Modu'nu hesap adı olmadan açar.
      final set = await admin.balance.password(
        password: 'ebeveyn-1',
        account: 'yonetici',
        windowsPassword: 'test-parola',
      );
      expect(set.parent!.set, isTrue);
      final asks = await admin.elevation.status();
      expect((asks.accountRequired, asks.parentPassword), (true, true));
      await admin.elevation.begin(password: 'ebeveyn-1');
      final gone = await admin.balance.password(
        password: '',
        current: 'ebeveyn-1',
      );
      expect(gone.parent!.set, isFalse);
      await expectLater(
        balance.share(parent.sid, false),
        denied('no_other_admin'),
      );
      await balance.remove(parent.sid, own.limit!.id);
      expect(
        (await balance.share(
          parent.sid,
          false,
        )).singleWhere((a) => a.sid == parent.sid).shared,
        isFalse,
      );
      await admin.revoke(id.clientId);
      await c.done;
      await admin.close();
    });

    test('dijital denge: çocuk profili ve 5.6 kuralları birlikte', () async {
      const id = ClientIdentity(
        clientId: 'interop-kids',
        name: 'Çocuk Kumandası',
        platform: 'android',
        appVersion: '0.1.0',
      );
      Matcher denied(String reason) => throwsA(
        isA<RcRemoteException>().having((e) => e.reason, 'reason', reason),
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      final info = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(info, id);
      final balance = BalanceClient(c.requestWithTimeout, c.events);
      await ElevationClient(
        c.requestWithTimeout,
        c.events,
      ).begin(password: 'test-parola');
      final child = (await balance.get()).singleWhere((a) => a.current);

      // Çocuk profili; süresi bağlı hesapta işler.
      var list = await balance.kid(null, 'Ali', '5-7');
      final ali = list.kids!.single;
      BalanceAccount kid() => list.singleWhere((a) => a.sid == ali.sid);
      list = await balance.profile(child.sid, ali.sid);
      expect(kid().current, isTrue);
      await expectLater(
        balance.save(ali.sid, minutes: 60, action: BalanceAction.lock),
        denied('shared_action'),
      );
      list = await balance.save(
        ali.sid,
        minutes: 60,
        action: BalanceAction.dim,
        dayMinutes: [60, 60, 60, 60, 60, 120, 120],
      );
      expect(kid().limit!.minutesOn(6), 120);
      expect(kid().limit!.todayMinutes, isIn([60, 120]));

      // Kategori ve uygulama sınırı yan yana durur.
      list = await balance.save(
        ali.sid,
        app: BalanceCategory.game.appId,
        minutes: 45,
        action: BalanceAction.dim,
      );
      list = await balance.category('start:oyun', BalanceCategory.game);
      list = await balance.save(
        ali.sid,
        app: 'start:oyun',
        minutes: 30,
        action: BalanceAction.dim,
      );
      expect(
        [for (final r in kid().appRules) (r.category, r.minutes)],
        [(BalanceCategory.game, 45), (null, 30)],
      );
      expect(list.categorized!.single.category, BalanceCategory.game);

      // Tatil, engelli uygulama, yeni uygulama onayı, ödev saati ve mola.
      final day = DateTime.now().add(const Duration(days: 10));
      list = await balance.holidays([BalanceHoliday(day, day)]);
      expect(list.holidays!.single.days, 1);
      await balance.gateApp(ali.sid, 'start:kapali', BalanceAppRule.block);
      list = await balance.gate(ali.sid, BalanceGateMode.approve);
      expect(kid().gate!.mode, BalanceGateMode.approve);
      expect(kid().gate!.blocked.single.id, 'start:kapali');
      list = await balance.homework(ali.sid, const [
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '00:00', to: '12:00'),
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '12:00', to: '00:00'),
      ]);
      expect(kid().homework!.until, isNotNull);
      expect(kid().now!.reason, isNot(BalanceReason.none));
      list = await balance.homeworkSkip(ali.sid, true);
      expect(kid().homework!.skipped, isTrue);
      const breaks = BalanceBreaks(eyes: true, every: 45, length: 5);
      list = await balance.breaks(ali.sid, breaks);
      expect(kid().breaks!.toJson(), breaks.toJson());

      // Görev: çocuk bilgisayardan bitirir, telefondan onaylanır; süre bir kez eklenir.
      list = await balance.taskSave(
        ali.sid,
        const BalanceTask(name: 'Kitap oku', minutes: 20, daily: true),
      );
      final task = kid().tasks!.single;
      await admin.balance.taskDone(task.id);
      list = await balance.get();
      expect(kid().tasks!.single.state, BalanceTaskState.waiting);
      list = await balance.taskAnswer(ali.sid, task.id, allow: true);
      expect(kid().limit!.extra, const Duration(minutes: 20));
      await expectLater(
        balance.taskAnswer(ali.sid, task.id, allow: true),
        denied('answered'),
      );

      // Hızlı işlem açık Yönetici Modu'yla değil, kendi kanıtıyla yapılır.
      await expectLater(
        balance.quick(
          BalanceQuick.pause(ali.sid, true),
          account: 'yonetici',
          password: 'yanlis',
        ),
        denied('bad_password'),
      );
      list = await balance.quick(
        BalanceQuick.pause(ali.sid, true),
        account: 'yonetici',
        password: 'test-parola',
      );
      expect((kid().paused, kid().now!.reason), (true, BalanceReason.paused));
      list = await balance.quick(
        BalanceQuick.pause(ali.sid, false),
        account: 'yonetici',
        password: 'test-parola',
      );
      expect(kid().paused, isFalse);

      final week = await balance.week(ali.sid, 0);
      expect(week.days, hasLength(7));
      expect(week.days.last.extra, const Duration(minutes: 20));

      // Profil silinince hesap yeniden sınırsızdır.
      await balance.category('start:oyun', null, auto: true);
      await balance.holidays(const []);
      list = await balance.removeKid(ali.sid);
      expect(list.kids, isEmpty);
      expect(list.singleWhere((a) => a.sid == child.sid).profile, isEmpty);
      expect(list.any((a) => a.limited), isFalse);
      // Sınır konunca bilgisayardaki yetki kapanmıştı.
      await admin.elevation.begin(password: 'test-parola');
      await admin.revoke(id.clientId);
      await c.done;
      await admin.close();
    });
    test('ekran yayını sinyalleşmesi (sahte yardımcı)', () async {
      const id = ClientIdentity(
        clientId: 'interop-screen',
        name: 'Ekran Kumandası',
        platform: 'android',
        appVersion: '0.1.0',
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final settings = await admin.settings();
      expect(settings.elevationMethod, ElevationMethod.password);
      expect(settings.allowSas, isFalse);
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      expect(settings.deviceId, u.deviceId);
      final agentInfo = await pairWithQr(
        PairingUri(
          host: '127.0.0.1',
          port: port(),
          deviceId: u.deviceId,
          fingerprint: u.fingerprint,
          secret: u.secret,
          name: u.name,
        ),
        id,
      );
      final c = await connectPaired(agentInfo, id);
      final screen = ScreenClient(c);
      final events = <ScreenEvent>[];
      final sub = screen.events.listen(events.add);

      final caps = await PcControl(c).capabilities();
      expect(caps.of(Cap.screenView), CapabilityState.available);
      expect((await screen.monitors()).single.width, 1280);

      final offer = await screen.start(quality: ScreenQuality.low);
      expect(offer.sdp, contains('m=video'));
      // Ctrl+Alt+Del izni PC'de varsayılan olarak kapalı (ADR-0035).
      await expectLater(
        screen.sendSas(),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.reason,
            'reason',
            'sas_not_allowed',
          ),
        ),
      );
      expect(offer.sdp, contains('H264'));
      expect(offer.fps, 30);

      await expectLater(
        screen.start(),
        throwsA(
          isA<RcRemoteException>().having((e) => e.reason, 'reason', 'busy'),
        ),
      );
      await expectLater(
        screen.answer('bu bir SDP değil'),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.code,
            'code',
            'invalid_params',
          ),
        ),
      );
      await expectLater(
        screen.elevate(password: 'yanlış'),
        throwsA(
          isA<RcRemoteException>()
              .having((e) => e.reason, 'reason', 'bad_password')
              .having((e) => e.remainingAttempts, 'kalan', 4),
        ),
      );
      await screen.elevate(password: 'test-parola');
      await screen.stop();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(events.whereType<ScreenElevated>(), hasLength(1));
      expect(events.whereType<ScreenStopped>().map((e) => e.reason), [
        'client',
      ]);
      await expectLater(
        screen.stop(),
        throwsA(
          isA<RcRemoteException>().having(
            (e) => e.reason,
            'reason',
            'not_streaming',
          ),
        ),
      );

      // Ayar değişikliği olaylara yansır.
      await admin.setElevationMethod(ElevationMethod.prompt);
      expect((await admin.settings()).elevationMethod, ElevationMethod.prompt);
      await admin.setElevationMethod(ElevationMethod.password);
      await admin.close();
      await sub.cancel();
      await c.close();
    });

    test(
      'PC kontrolü: yetenekler, sistem bilgisi, işlemler, güç (dry-run)',
      () async {
        final admin = await _elevatedAdmin(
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
            isA<RcRemoteException>().having(
              (e) => e.code,
              'code',
              'unavailable',
            ),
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
        expect(
          at.difference(DateTime.now().toUtc()).inSeconds,
          greaterThan(290),
        );
        expect((await pc.powerState())!.action, PowerAction.shutdown);
        expect(await pc.cancelPower(), isTrue);
        expect(await pc.powerState(), isNull);
        await c.close();
      },
    );
  }

  if (kind == AgentKind.jvm) {
    test(
      'Android kamerası: yalnız seçilen bilgisayar görür, bir kez açılır',
      () async {
        final admin = await _elevatedAdmin(
          port: ready['adminPort'] as int,
          token: ready['adminToken'] as String,
        );
        Future<RcConnection> pair(String id) async {
          final u = PairingUri.parse((await admin.startPairing()).qrUri);
          final who = ClientIdentity(
            clientId: id,
            name: 'PC $id',
            platform: 'windows',
            appVersion: '0.1.0',
          );
          return connectPaired(
            await pairWithQr(
              PairingUri(
                host: '127.0.0.1',
                port: port(),
                deviceId: u.deviceId,
                fingerprint: u.fingerprint,
                secret: u.secret,
                name: u.name,
              ),
              who,
            ),
            who,
          );
        }

        Matcher refused(String reason) => throwsA(
          isA<RcRemoteException>().having((e) => e.reason, 'reason', reason),
        );

        final other = await pair('interop-camera-other');
        await expectLater(
          CameraClient(other).start(),
          refused('camera_not_started'),
        );
        // Eşleşince test ajanı "Kamerayı başlat"a basılmış gibi davranır.
        final c = await pair('interop-camera');
        await admin.close();
        final pc = PcControl(c);
        final until = DateTime.now().add(const Duration(seconds: 5));
        while ((await pc.capabilities()).of(Cap.cameraStream) !=
            CapabilityState.available) {
          if (DateTime.now().isAfter(until)) fail('camera.stream açılmadı');
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        expect(
          (await PcControl(other).capabilities()).of(Cap.cameraStream),
          CapabilityState.noPermission,
        );
        await expectLater(
          CameraClient(other).start(),
          refused('camera_not_started'),
        );

        final cam = CameraClient(c);
        final offer = await cam.start();
        expect(offer.sdp, contains('kamera'));
        expect((offer.settings.width, offer.settings.height), (1280, 720));
        await cam.answer('v=0');
        final s = await cam.configure(
          facing: CameraFacing.back,
          resolution: CameraResolution.fullHd,
          rotation: 90,
        );
        expect((s.facing, s.width, s.rotation), (CameraFacing.back, 1920, 90));
        await cam.stop();
        await expectLater(cam.start(), refused('camera_not_started'));
        await c.close();
        await other.close();
      },
    );

    test('Android ekran yayını: onay olayı, tek yayın, yeniden başlatma', () async {
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      Future<RcConnection> pairAndConnect(String id) async {
        final u = PairingUri.parse((await admin.startPairing()).qrUri);
        final who = ClientIdentity(
          clientId: id,
          name: 'Ekran $id',
          platform: 'windows',
          appVersion: '0.1.0',
        );
        final info = await pairWithQr(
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
        return connectPaired(info, who);
      }

      final c = await pairAndConnect('interop-ascreen-1');
      final c2 = await pairAndConnect('interop-ascreen-2');
      await admin.close();
      final screen = ScreenClient(c);
      final events = <ScreenEvent>[];
      final sub = screen.events.listen(events.add);

      final caps = await PcControl(c).capabilities();
      expect(caps.of(Cap.screenView), CapabilityState.available);
      final mons = await screen.monitors();
      expect([mons.single.width, mons.single.height], [1080, 2400]);

      final offer = await screen.start(quality: ScreenQuality.medium);
      expect(events.first, isA<ScreenConsentPending>());
      expect((events.first as ScreenConsentPending).auto, isFalse);
      expect(offer.sdp, contains('H264'));
      expect([offer.width, offer.height], [864, 1920]);

      await expectLater(
        ScreenClient(c2).start(),
        throwsA(
          isA<RcRemoteException>().having((e) => e.reason, 'reason', 'busy'),
        ),
      );
      await screen.answer(offer.sdp);
      await screen.stop();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(events.whereType<ScreenStopped>().map((e) => e.reason), [
        'client',
      ]);

      // Durduktan sonra yeniden başlar ("açık tut" kapalı: yeniden onay ister).
      events.clear();
      await screen.start(quality: ScreenQuality.low);
      expect(events.whereType<ScreenConsentPending>(), hasLength(1));
      await screen.stop();
      await sub.cancel();
      await c.close();
      await c2.close();
    });

    test('Android kontrolü: yetenekler, ses, desteklenmeyen güç', () async {
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      await admin.close();
      const who = ClientIdentity(
        clientId: 'interop-android',
        name: 'Android Kumandası',
        platform: 'windows',
        appVersion: '0.1.0',
      );
      final agentInfo = await pairWithQr(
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
      final c = await connectPaired(agentInfo, who);
      final pc = PcControl(c);
      final caps = await pc.capabilities();
      expect(caps.sessionActive, isTrue);
      expect(caps.of(Cap.powerLock), CapabilityState.available);
      expect(caps.of(Cap.androidGlobalAction), CapabilityState.available);
      expect(caps.of(Cap.powerShutdown), CapabilityState.unsupported);
      expect(caps.of(Cap.fsRecycle), CapabilityState.unsupported);
      final a = await pc.setVolume(30);
      expect(a.volume, 30);
      expect((await pc.setMuted(true)).muted, isTrue);
      expect((await pc.setMuted(false)).volume, 30);
      await pc.lock();
      await expectLater(
        pc.shutdown(delaySeconds: 300),
        throwsA(
          isA<RcRemoteException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );
      await c.close();
    });
  }

  test(
    'kopan kumanda yeniden bağlanınca yayını yeniden başlatabilir (ADR-0034)',
    () async {
      const who = ClientIdentity(
        clientId: 'interop-reconnect',
        name: 'Yeniden Bağlanan',
        platform: 'android',
        appVersion: '0.1.0',
      );
      final admin = await _elevatedAdmin(
        port: ready['adminPort'] as int,
        token: ready['adminToken'] as String,
      );
      final u = PairingUri.parse((await admin.startPairing()).qrUri);
      await admin.close();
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

      // Yayın sürerken bağlantı kopar.
      final c1 = await connectPaired(paired, who);
      await ScreenClient(c1).start(quality: ScreenQuality.high, monitor: 0);
      await c1.close();
      await c1.done;

      // Kumanda hemen yeniden bağlanır: kimlik aynı, yayın "meşgul" almadan yeniden başlar.
      final c2 = await connectPaired(paired, who);
      expect((await deviceInfo(c2)).deviceId, ready['deviceId']);
      final screen = ScreenClient(c2);
      final offer = await screen.start(quality: ScreenQuality.high, monitor: 0);
      expect(offer.sdp, contains('m=video'));
      await screen.stop();
      await c2.close();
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

  // Kumanda sessiz kopmayı ping/pong ile fark eder (ADR-0034); ajan pong vermezse
  // canlı bağlantı da kapanırdı.
  test('ajan ping\'e pong verir: boştaki bağlantı açık kalır', () async {
    final c = await RcConnection.connect(
      host: '127.0.0.1',
      port: port(),
      pinnedFingerprint: ready['fingerprint'] as String,
      keepAlive: const Duration(milliseconds: 150),
    );
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(c.isClosed, isFalse);
    await c.close();
  });

  test('dosyalar: fs.*, kesilip devam eden indirme ve yükleme', () async {
    final admin = await _elevatedAdmin(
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
    expect(
      caps.of('fs.recycle'),
      kind == AgentKind.go
          ? CapabilityState.noSession
          : CapabilityState.unsupported,
    );

    // Yalnız --fs-root kökü görünür; dışı yasak.
    final roots = await fs.roots();
    expect(roots.roots.map((r) => r.path.toLowerCase()), [
      fsRoot.toLowerCase(),
    ]);
    // Go: --fs-root dışı yasak; JVM (Android kuralı): ajanın kendi veri klasörü yasak.
    await expectLater(
      fs.list(
        kind == AgentKind.go ? r'C:\Windows' : '${dir.path}\\RemoteControl',
      ),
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
    if (kind == AgentKind.go) {
      expect(caps.of(Cap.fsSearch), CapabilityState.available);
      final hit = (await fs.search('KAYNAK')).entries.single;
      expect(hit.path!.toLowerCase(), src.toLowerCase());
    } else {
      expect(caps.of(Cap.fsSearch), CapabilityState.unsupported);
    }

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

    // Silme: Android'de Geri Dönüşüm yok; kalıcı silme iki ajanda da çalışır.
    if (kind == AgentKind.jvm) {
      await expectLater(
        fs.delete([dst]),
        throwsA(
          isA<RcRemoteException>()
              .having((e) => e.code, 'code', 'unavailable')
              .having((e) => (e.data as Map)['reason'], 'reason', 'no_recycle'),
        ),
      );
      expect(File(dst).existsSync(), isTrue);
    }
    final del = await fs.delete([dst], permanent: true);
    expect(del.single.ok, isTrue);
    expect(File(dst).existsSync(), isFalse);
    await c.close();
  });
}
