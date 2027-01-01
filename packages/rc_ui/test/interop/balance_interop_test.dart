@Tags(['interop'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

/// Ekranların kullandığı istemci, gerçek Go ajanı ve gerçek dijital denge motoru birlikte
/// (ADR-0099). `DIGITAL_BALANCE_ENGINE`: digital-balance deposundan derlenen
/// `digitalbalance-testengine.exe`; verilmezse atlanır.
final _engine = Platform.environment['DIGITAL_BALANCE_ENGINE'];

/// Süreci başlatır ve hazır satırını okur.
Future<(Process, String)> _start(
  String exe,
  List<String> args, {
  String? workingDirectory,
}) async {
  final p = await Process.start(exe, args, workingDirectory: workingDirectory);
  final errors = StringBuffer();
  p.stderr
      .transform(const Utf8Decoder(allowMalformed: true))
      .listen(errors.write);
  final line = await p.stdout
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first
      .timeout(
        const Duration(minutes: 2),
        onTimeout: () => throw StateError('$exe hazır olmadı:\n$errors'),
      );
  return (p, line);
}

/// Sahte bir bilgisayar: motor ve ajan.
Future<(Process, Process, Map<String, Object?>)> _pc(String dir) async {
  final data = Directory('$dir\\engine')..createSync();
  final (engine, addr) = await _start(_engine!, ['--data', data.path]);
  const go = r'C:\Program Files\Go\bin\go.exe';
  final (agent, line) = await _start(
    Platform.environment['GO'] ?? (File(go).existsSync() ? go : 'go'),
    [
      'run',
      './cmd/rc-testagent',
      '--data',
      '$dir\\RemoteControl',
      '--auto-approve',
      '--balance-engine',
      addr,
    ],
    workingDirectory: '../../windows-agent',
  );
  return (engine, agent, jsonDecode(line) as Map<String, Object?>);
}

/// stdin kapanınca durur.
Future<void> _stop(List<Process> list) async {
  for (final p in list) {
    await p.stdin.close();
    await p.exitCode.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        p.kill();
        return -1;
      },
    );
  }
}

/// Yerel kanal, Yönetici Modu açık.
Future<AdminClient> _elevatedAdmin({
  required int port,
  required String token,
}) async {
  final a = await AdminClient.connect(port: port, token: token);
  await a.elevation.begin(password: 'test-parola');
  return a;
}

void main() {
  late Process engine, agent;
  late Map<String, Object?> ready;
  late Directory dir;
  int port() => ready['port'] as int;

  group('gerçek motor', () {
    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('rc-balance-interop');
      (engine, agent, ready) = await _pc(dir.path);
    });
    tearDownAll(() async {
      await _stop([agent, engine]);
      await dir.delete(recursive: true);
    });

    test('iki bilgisayarın süresi birleşir', () async {
      final other = await Directory.systemTemp.createTemp('rc-balance-other');
      final (engine2, agent2, ready2) = await _pc(other.path);
      addTearDown(() async {
        await _stop([agent2, engine2]);
        await other.delete(recursive: true);
      });
      final admins = [
        for (final r in [ready, ready2])
          await _elevatedAdmin(
            port: r['adminPort'] as int,
            token: r['adminToken'] as String,
          ),
      ];
      final [a, b] = [for (final x in admins) balanceApi(x.balance)];
      const sid = 'S-1-5-21-0-1001';
      BalanceAccount child(BalanceList l) => l.singleWhere((x) => x.sid == sid);
      if ((await a.get()).links == null) return; // motor 1.6 öncesi
      for (final x in [a, b]) {
        await x.save(sid, minutes: 60, action: BalanceAction.warn);
      }
      // Sınır konunca kendi parolasıyla açılmış yetki düşer.
      for (final x in admins) {
        await x.elevation.begin(account: 'yonetici', password: 'test-parola');
      }
      final id = 'ab' * 16, key = base64Encode(List.filled(32, 7));
      final (pcA, pcB) = (await a.linkInfo(), await b.linkInfo());
      expect(pcA.json['id'], isNot(pcB.json['id']));
      await a.link(sid, id: id, key: key, peer: pcB);
      await b.link(sid, id: id, key: key, peer: pcA);

      Future<void> until(Future<bool> Function() ok) async {
        final end = DateTime.now().add(const Duration(seconds: 75));
        while (!await ok()) {
          if (DateTime.now().isAfter(end)) fail('öbür bilgisayar öğrenmedi');
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }

      for (final x in [a, b]) {
        await until(() async => (await x.get()).links!.single.seenAt != null);
      }
      // Birinde verilen süre öbüründe de geçer.
      final rule = child(await a.get()).limit!;
      await a.ask(rule.id);
      final asked = child(await a.get()).limit!.request!.id;
      await a.answer(sid, rule.id, request: asked, minutes: 30);
      await until(
        () async =>
            child(await b.get()).limit!.remaining > const Duration(minutes: 80),
      );
      // Birinde kalkınca öbüründe de kalkar.
      await a.unlink(id);
      await until(() async => (await b.get()).links!.isEmpty);
      await a.remove(sid, rule.id);
      for (final x in admins) {
        await x.close();
      }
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
      final adminBalance = balanceApi(admin.balance);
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
      final balance = balanceApi(
        BalanceChannel(c.requestWithTimeout, c.events),
      );
      final elevation = ElevationClient(c.requestWithTimeout, c.events);
      expect(
        (await PcControl(c).capabilities()).of(Cap.balanceLimit),
        CapabilityState.available,
      );
      var accounts = await balance.get();
      for (var i = 0; accounts.isEmpty && i < 50; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        accounts = await balance.get();
      }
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
      final changed = adminBalance.changes.first;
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
      // Kapatma şifresi (1.9): her değişiklik parola ister.
      expect((await balance.get()).shutdownLock, isFalse);
      await expectLater(
        balance.shutdownLock(true, account: 'yonetici', password: 'yanlis'),
        denied('bad_password'),
      );
      for (final on in [true, false]) {
        final l = await balance.shutdownLock(
          on,
          account: 'yonetici',
          password: 'test-parola',
        );
        expect(l.shutdownLock, on);
      }
      // Kullanım saati, istisna ve geçerli kural.
      final windowed = (await balance.hours(child.sid, const [
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '00:00', to: '12:00'),
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '12:00', to: '00:00'),
      ], BalanceAction.lock)).singleWhere((a) => a.sid == child.sid);
      expect(windowed.hours!.windows, hasLength(2));
      expect(windowed.hours!.until, isNull, reason: 'bütün gün serbest');
      // Kapalı gün (1.8): boş liste kapalı günleri kaldırır.
      Future<BalanceAccount> close(List<int> days) async =>
          (await balance.hours(
            child.sid,
            const [
              BalanceWindow(days: [1], from: '00:00', to: '12:00'),
              BalanceWindow(days: [1], from: '12:00', to: '00:00'),
            ],
            BalanceAction.lock,
            closed: days,
          )).singleWhere((a) => a.sid == child.sid);
      expect((await balance.get()).hoursMax, 60);
      final shut = await close([2, 3, 4, 5, 6, 7]);
      expect(shut.hours!.closed, [2, 3, 4, 5, 6, 7]);
      expect(shut.hours!.windows, hasLength(2));
      expect((await close([])).hours!.closed, isEmpty);
      await balance.hours(
        child.sid,
        windowed.hours!.windows,
        BalanceAction.lock,
      );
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
      await adminBalance.ask(rule.id);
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
      await expectLater(adminBalance.ask(rule.id), denied('too_soon'));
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
      final skipped = await adminBalance.skip(child.sid, rule.id, true);
      expect(
        skipped.singleWhere((a) => a.sid == child.sid).limit!.skipped,
        isTrue,
      );
      // Uygulama sınırı: öndeki uygulama sayılır, listeden seçilene ayrı kural.
      final withApp = await adminBalance.save(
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
      // Site sınırı (motor 1.7): uygulama listesinde olması gerekmez.
      if (withApp.sites) {
        final site = (await adminBalance.save(
          child.sid,
          app: 'site:poki.com',
          minutes: 20,
          action: BalanceAction.dim,
        )).singleWhere((a) => a.sid == child.sid).appRules.last;
        expect((site.app!.name, site.minutes), ('poki.com', 20));
        await adminBalance.remove(child.sid, site.id);
      }
      // Test ajanında uygulama listesini okuyan yardımcı yoktur.
      await expectLater(
        balance.apps(),
        throwsA(
          isA<RcRemoteException>().having((e) => e.code, 'code', 'unavailable'),
        ),
      );
      await adminBalance.remove(child.sid, kid.appRules.single.id);
      await adminBalance.remove(child.sid, rule.id);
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
      final set = await adminBalance.password(
        password: 'ebeveyn-1',
        account: 'yonetici',
        windowsPassword: 'test-parola',
      );
      expect(set.parent!.set, isTrue);
      final asks = await admin.elevation.status();
      expect((asks.accountRequired, asks.parentPassword), (true, true));
      await admin.elevation.begin(password: 'ebeveyn-1');
      final gone = await adminBalance.password(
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
      final adminBalance = balanceApi(admin.balance);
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
      final balance = balanceApi(
        BalanceChannel(c.requestWithTimeout, c.events),
      );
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
      await adminBalance.taskDone(task.id);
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

      // Yönetici hesabı başkasıyla paylaşılır (6.6.3): onun kuralları profile geçer, süre tek olur.
      const own = 'S-1-5-21-0-1002';
      await balance.save(child.sid, minutes: 90, action: BalanceAction.lock);
      await balance.hours(child.sid, const [
        BalanceWindow(days: [1, 2, 3, 4, 5, 6, 7], from: '00:00', to: '23:59'),
      ], BalanceAction.lock);
      await balance.share(
        own,
        true,
        account: 'yonetici',
        password: 'test-parola',
      );
      list = await lendAccount(balance, own, who: child.sid);
      final both = list.kids!.single;
      expect(both.name, child.shortName);
      expect(list.canAdopt, isTrue);
      expect(list.singleWhere((a) => a.sid == child.sid).profile, both.sid);
      expect(
        (both.limit!.minutes, both.limit!.action),
        (90, BalanceAction.dim),
      );
      expect(both.hours!.action, BalanceAction.dim);
      BalanceAccount mine() => list.singleWhere((a) => a.sid == own);
      expect(mine().child, BalanceChild.off);
      expect([
        for (final a in list)
          if (a.profile == both.sid) a.sid,
      ], unorderedEquals([child.sid, own]));
      // Verirken yetki gerekmez, bağlı kişi yeniden seçilmez; geri almak yetki ister.
      final e = ElevationClient(c.requestWithTimeout, c.events);
      await e.end();
      list = await balance.child(own, true);
      expect((mine().child, mine().profile), (BalanceChild.on, both.sid));
      await expectLater(balance.child(own, false), denied('admin_required'));
      await e.begin(account: 'yonetici', password: 'test-parola');
      list = await balance.child(own, false);
      expect(mine().child, BalanceChild.off);
      await balance.profile(own, '');
      list = await balance.share(own, false);
      expect((mine().shared, mine().profile), (false, ''));
      expect(list.singleWhere((a) => a.sid == child.sid).profile, both.sid);
      await balance.removeKid(both.sid);
      // Sınır konunca bilgisayardaki yetki kapanmıştı.
      await admin.elevation.begin(account: 'yonetici', password: 'test-parola');
      await admin.revoke(id.clientId);
      await c.done;
      await admin.close();
    });
  }, skip: _engine == null ? 'DIGITAL_BALANCE_ENGINE verilmedi' : null);
}
