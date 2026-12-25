import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Konuşma tanımanın neden bittiği.
enum SpeechProblem {
  /// Mikrofon izni yok.
  permission,

  /// Telefonda konuşma tanıma hizmeti yok ya da kapalı.
  unavailable,

  /// Dil, telefonun konuşma tanımasında yok.
  language,

  /// Bir şey duyulmadı ya da anlaşılmadı.
  noMatch,

  /// Tanıma hizmeti ağa ulaşamadı.
  network,

  /// Mikrofon başka bir işte.
  busy,
  other;

  static SpeechProblem parse(Object? code) =>
      values.where((v) => v.name == code).firstOrNull ?? other;
}

sealed class SpeechEvent {
  const SpeechEvent();
}

/// Konuşma sürerken o ana kadar anlaşılan.
class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);
  final String text;
}

/// Konuşma bitti; olasılık sırasıyla metinler.
class SpeechDone extends SpeechEvent {
  const SpeechDone(this.texts);
  final List<String> texts;
}

class SpeechFailed extends SpeechEvent {
  const SpeechFailed(this.problem);
  final SpeechProblem problem;
}

/// Telefonun konuşma tanıması (Android `VoiceChannel`, ADR-0098).
abstract interface class SpeechInput {
  /// Bir cümle dinler; [SpeechDone] ya da [SpeechFailed] ile biter. Abonelik kapanınca
  /// mikrofon da kapanır. [locale]: "tr-TR" gibi.
  Stream<SpeechEvent> listen(String locale);
}

class ChannelSpeechInput implements SpeechInput {
  const ChannelSpeechInput();
  static const _m = MethodChannel('rc/voice');

  @override
  Stream<SpeechEvent> listen(String locale) {
    late final StreamController<SpeechEvent> out;
    void finish(SpeechEvent e) {
      if (out.isClosed) return;
      out.add(e);
      unawaited(out.close());
    }

    out = StreamController(
      onListen: () {
        _m.setMethodCallHandler((c) async {
          final a = c.arguments;
          switch (c.method) {
            case 'partial' when a is String && !out.isClosed:
              out.add(SpeechPartial(a));
            case 'done' when a is List:
              finish(SpeechDone(a.whereType<String>().toList()));
            case 'error':
              finish(SpeechFailed(SpeechProblem.parse(a)));
          }
        });
        _m
            .invokeMethod<void>('start', locale)
            .catchError(
              (Object _) =>
                  finish(const SpeechFailed(SpeechProblem.unavailable)),
            );
      },
      onCancel: () => _m.invokeMethod<void>('stop').catchError((Object _) {}),
    );
    return out.stream;
  }
}

/// Telefon uygulaması override eder; null: bu cihazda sesli komut yok (bilgisayar).
final speechInputProvider = Provider<SpeechInput?>((_) => null);
