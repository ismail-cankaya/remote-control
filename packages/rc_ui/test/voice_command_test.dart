import 'package:flutter_test/flutter_test.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/src/voice/voice_command.dart';

import 'fakes.dart';

void main() {
  group('cümle → eylem', () {
    for (final (text, want) in [
      ('Bilgisayarı kilitle', 'lock:computer'),
      ('kilitle', 'lock'),
      ('Lock the computer.', 'lock:computer'),
      ('Bilgisayarı kilitleme', null),
      ("don't lock the computer", null),
      ('Bilgisayarı kapat', 'shutdown:computer'),
      ("PC'yi kapatır mısın", 'shutdown:computer'),
      ('Shut down the computer', 'shutdown:computer'),
      ('kapat', null),
      ('ışığı kapat', null),
      ("Spotify'ı kapat", null),
      ('ekranı kapat', null),
      ('Bilgisayarı kapatma', null),
      ('kapatmayı iptal et', 'cancelPower'),
      ('cancel the shutdown', 'cancelPower'),
      ('iptal', null),
      ('Bilgisayarı yeniden başlat', 'restart:computer'),
      ('restart', 'restart'),
      ('oturumu kapat', 'logoff'),
      ('Bilgisayarı uyut', 'sleep:computer'),
      ('hazırda beklet', 'hibernate'),
      ('Sesi aç', 'unmute'),
      ('sesi kapat', 'mute'),
      ('telefonu sessize al', 'mute:phone'),
      ('unmute', 'unmute'),
      ('Sesi kıs', 'volumeDown'),
      ('sesi 20 azalt', 'volumeDown:20'),
      ("sesi 20'ye düşür", 'volumeSet:20'),
      ('Sesi %30 yap', 'volumeSet:30'),
      ('sesi yüzde 30 yap', 'volumeSet:30'),
      ('sesi yarıya indir', 'volumeSet:50'),
      ('volume up', 'volumeUp'),
      ('turn the volume up by 5', 'volumeUp:5'),
      ('lower the volume to 15', 'volumeSet:15'),
      ('sesi 300 yap', null),
      ('sonraki şarkı', 'next'),
      ('önceki şarkıya geç', 'previous'),
      ('müziği durdur', 'pause'),
      ('müziği kapat', 'pause'),
      ('müzik çal', 'play'),
      ('play', 'play'),
      ('Telefonumu bul', 'ring:phone'),
      ('Find my phone', 'ring:phone'),
      ('ekranı göster', 'screen'),
      ('ekranı kilitle', 'lock'),
      ('show the screen', 'screen'),
      ("Spotify'ı aç", 'openApp:spotify i'),
      ('open visual studio code', 'openApp:visual studio code'),
      ('bilgisayarda hesap makinesini aç', 'openApp:hesap makinesini:computer'),
      ('bugün hava nasıl', null),
      ('', null),
    ]) {
      test('"$text" → $want', () => expect(parseVoice(text)?.toString(), want));
    }
  });

  test('cihaz adı cümleden ayrılır, uzun ad kazanır', () {
    final agents = [agent('a', name: 'Salon'), agent('b', name: 'Salon PC')];
    final d = voiceDevice("Salon PC'yi kapat", agents);
    expect(d.agent?.deviceId, 'b');
    expect(parseVoice(d.rest), isNull);
    expect(parseVoice(d.rest, named: true)?.action, VoiceAction.shutdown);
    expect(voiceDevice('salonu kilitle', agents).agent?.deviceId, 'a');
    expect(voiceDevice('kilitle', agents).agent, isNull);
  });

  test('uygulama adı ekli, boşluklu ve kısmi söylenir', () {
    const apps = [
      AppInfo(id: '1', name: 'Spotify', source: AppSource.start),
      AppInfo(id: '2', name: 'Visual Studio Code', source: AppSource.start),
      AppInfo(id: '3', name: 'Visual Studio', source: AppSource.start),
      AppInfo(id: '4', name: 'Hesap Makinesi', source: AppSource.start),
      AppInfo(id: '5', name: 'YouTube Music', source: AppSource.start),
    ];
    String? id(String s) => findSpokenApp(s, apps)?.id;
    expect(id('spotify i'), '1');
    expect(id('spotifyi'), '1');
    expect(id('visual studio'), '3');
    expect(id('visual studio code u'), '2');
    expect(id('hesap makinesini'), '4');
    expect(id('you tube'), '5');
    expect(id('photoshop'), isNull);
    expect(id('i'), isNull);
  });

  test('hedef: tür, açık cihaz, son kullanılan, tek uygun', () {
    final pc1 = agent('pc1'), pc2 = agent('pc2');
    final phone = agent('tel').copyWith(platform: 'android');
    const lock = VoiceCommand(VoiceAction.lock);
    const lockPc = VoiceCommand(VoiceAction.lock, kind: VoiceKind.computer);
    const ring = VoiceCommand(VoiceAction.ring, kind: VoiceKind.phone);
    final all = [pc1, pc2, phone];
    expect(voiceTarget(lock, all, current: 'tel', last: 'pc1'), phone);
    expect(voiceTarget(lockPc, all, current: 'tel', last: 'pc1'), pc1);
    expect(voiceTarget(lockPc, all, current: 'tel'), isNull);
    expect(voiceTarget(ring, all, current: 'pc1'), phone);
    expect(voiceTarget(lock, all, named: pc2, current: 'pc1'), pc2);
    expect(voiceTarget(lock, []), isNull);
  });
}
