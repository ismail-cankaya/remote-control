import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/agent_session.dart';
import 'voice_command.dart';

/// Sesle kapatma ve yeniden başlatma bu kadar bekler: "kapatmayı iptal et" denebilsin.
const kVoicePowerDelay = Duration(seconds: 30);

/// "Sesi aç/kıs" denince olağan adım.
const kVoiceVolumeStep = 10;

/// Bu cihazda yapılamayan komut.
class VoiceUnsupported implements Exception {
  const VoiceUnsupported();
}

/// İşlev bu cihazda kilitli (ADR-0109).
class VoiceFunctionLocked implements Exception {
  const VoiceFunctionLocked();
}

/// Söylenen uygulama cihazda yok.
class VoiceAppMissing implements Exception {
  const VoiceAppMissing(this.name);
  final String name;
}

/// Komutu cihazda yapar ve ne olduğunu söyler. [VoiceAction.screen] burada yapılmaz (sayfa açar).
Future<String> runVoice(
  VoiceCommand c,
  AgentSession s,
  Capabilities caps,
  RcLocalizations l10n,
) async {
  void need(String cap) {
    if (caps.of(cap) == CapabilityState.locked) {
      throw const VoiceFunctionLocked();
    }
    if (caps.of(cap) == CapabilityState.unsupported) {
      throw const VoiceUnsupported();
    }
  }

  switch (c.action) {
    case VoiceAction.lock:
      need(Cap.powerLock);
      await s.lock();
      return l10n.voiceLocked;
    case VoiceAction.sleep:
      need(Cap.powerSleep);
      await s.sleep();
      return l10n.sleepStarted;
    case VoiceAction.hibernate:
      need(Cap.powerHibernate);
      await s.hibernate();
      return l10n.hibernateStarted;
    case VoiceAction.logoff:
      need(Cap.powerLogoff);
      await s.logoff();
      return l10n.logoffStarted;
    case VoiceAction.shutdown:
      need(Cap.powerShutdown);
      await s.shutdown(delaySeconds: kVoicePowerDelay.inSeconds);
      return l10n.voiceShutdownIn(kVoicePowerDelay.inSeconds);
    case VoiceAction.restart:
      need(Cap.powerRestart);
      await s.restart(delaySeconds: kVoicePowerDelay.inSeconds);
      return l10n.voiceRestartIn(kVoicePowerDelay.inSeconds);
    case VoiceAction.cancelPower:
      need(Cap.powerShutdown);
      return await s.cancelPower()
          ? l10n.voicePowerCancelled
          : l10n.voiceNothingPending;
    case VoiceAction.volumeUp ||
        VoiceAction.volumeDown ||
        VoiceAction.volumeSet ||
        VoiceAction.mute ||
        VoiceAction.unmute:
      return _volume(c, s, caps, l10n);
    case VoiceAction.play || VoiceAction.pause:
      final action = c.action == VoiceAction.play
          ? MediaAction.play
          : MediaAction.pause;
      // Çalan medya biliniyorsa kesin eylem; yoksa tek tuş (çal/duraklat).
      if (caps.of(Cap.mediaNowPlaying) == CapabilityState.available &&
          (await s.nowPlaying()).active) {
        await s.controlMedia(action);
      } else {
        need(Cap.audioMedia);
        await s.mediaKey(MediaKey.playPause);
      }
      return l10n.voiceDone;
    case VoiceAction.next || VoiceAction.previous:
      need(Cap.audioMedia);
      await s.mediaKey(
        c.action == VoiceAction.next ? MediaKey.next : MediaKey.previous,
      );
      return l10n.voiceDone;
    case VoiceAction.ring:
      need(Cap.androidRing);
      await s.ring(on: true);
      return l10n.voiceRinging;
    case VoiceAction.openApp:
      need(Cap.appLaunch);
      final app = findSpokenApp(c.app!, (await s.apps()).apps);
      if (app == null) throw VoiceAppMissing(c.app!);
      await s.launchApp(app.id);
      return l10n.voiceOpened(app.name);
    case VoiceAction.screen:
      throw const VoiceUnsupported();
  }
}

Future<String> _volume(
  VoiceCommand c,
  AgentSession s,
  Capabilities caps,
  RcLocalizations l10n,
) async {
  final phone = caps.of(Cap.audioStreams) == CapabilityState.available;
  if (caps.of(Cap.audioStreams) == CapabilityState.locked ||
      caps.of(Cap.audioVolume) == CapabilityState.locked) {
    throw const VoiceFunctionLocked();
  }
  if (!phone && caps.of(Cap.audioVolume) == CapabilityState.unsupported) {
    throw const VoiceUnsupported();
  }
  Future<AudioState> read() async => phone
      ? AudioState(
          (await s.audioStreams())
                  .where((v) => v.stream == AudioStream.media)
                  .firstOrNull
                  ?.volume ??
              0,
          false,
        )
      : await s.audio();
  Future<String> set(int v) async {
    final to = v.clamp(0, 100);
    if (phone) {
      await s.setStream(AudioStream.media, to);
    } else {
      final now = await s.setVolume(to);
      if (now.muted && to > 0) await s.setMuted(false);
    }
    return l10n.voiceVolume(to);
  }

  final step = c.amount ?? kVoiceVolumeStep;
  switch (c.action) {
    case VoiceAction.volumeSet:
      return set(c.amount!);
    case VoiceAction.volumeUp:
      return set((await read()).volume + step);
    case VoiceAction.volumeDown:
      return set((await read()).volume - step);
    case VoiceAction.mute:
      if (phone) return set(0);
      await s.setMuted(true);
      return l10n.voiceMuted;
    default: // "sesi aç": kapalıysa açar, zaten açıksa yükseltir
      final now = await read();
      if (!now.muted) return set(now.volume + step);
      await s.setMuted(false);
      return l10n.voiceVolume(now.volume);
  }
}
