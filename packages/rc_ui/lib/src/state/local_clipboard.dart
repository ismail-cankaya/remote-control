import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

/// Bu cihazın panosuna erişilemedi.
class LocalClipboardException implements Exception {
  const LocalClipboardException(this.reason);

  /// `busy` (başka programda açık), `too_large` ya da `failed`.
  final String reason;

  @override
  String toString() => 'LocalClipboardException($reason)';
}

/// Bu cihazın panosu (ADR-0038, ADR-0043); yalnız `ClipboardSync` kullanır.
abstract class LocalClipboard {
  /// Hassas içeriğin metni yalnız [allowSensitive] ile gelir.
  Future<ClipboardContent> read({bool allowSensitive = false});

  /// Dönen değer true ise kopyalamayı sistem kendisi bildirir (Android 13+).
  Future<bool> write(String text, {bool sensitive = false});

  /// Panodaki görsel (ADR-0053).
  Future<ClipboardImage> readImage();

  /// Yalnız telefon: PNG ya da JPEG'i panoya koyar.
  Future<void> writeImage(Uint8List image);

  /// Yalnız telefon: panoya bakmanın zamanı geldi (uygulama öne geldi ya da öndeyken
  /// kopyalandı). Masaüstünde haber bu PC'nin ajanından gelir (`admin.clipboard.changed`).
  Stream<void> get changes;

  /// Yalnız telefon: panodaki metni bu cihazda biri kopyaladıysa ne zaman kopyaladığı. Metni
  /// okumaz, bu yüzden Android uyarı göstermez. Bizim yazdığımız metinde null.
  Future<ClipboardMark?> mark();
}

/// `rc/clipboard` kanalı: Android `ClipboardChannel`, Windows `runner/flutter_window.cpp`.
class ChannelLocalClipboard implements LocalClipboard {
  ChannelLocalClipboard([
    this._channel = const MethodChannel('rc/clipboard'),
    this._timeout = const Duration(seconds: 3),
  ]) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') _changes.add(null);
    });
  }
  final _changes = StreamController<void>.broadcast();
  final MethodChannel _channel;

  /// Panonun sahibi olan program yanıt vermezse beklenen süre.
  final Duration _timeout;

  @override
  Future<ClipboardContent> read({bool allowSensitive = false}) async {
    final m = await _call('read', {'allowSensitive': allowSensitive});
    try {
      return ClipboardContent.fromJson(m);
    } on RcProtocolMismatchException {
      throw const LocalClipboardException('failed');
    }
  }

  @override
  Future<bool> write(String text, {bool sensitive = false}) async =>
      (await _call('write', {
        'text': text,
        'sensitive': sensitive,
      }))['notified'] ==
      true;

  @override
  Future<ClipboardImage> readImage() async {
    // Büyük fotoğrafı telefonda çevirmek sürer.
    final m = await _call('readImage', const {}, _timeout * 5);
    if (m['sensitive'] == true) return const ClipboardImage(sensitive: true);
    final data =
        m['png'] ??
        switch (m['bmp']) {
          final Uint8List bmp => await _toPng(bmp),
          _ => null,
        };
    if (data is! Uint8List) return const ClipboardImage();
    if (data.length > kMaxClipboardImageBytes) {
      throw const LocalClipboardException('too_large');
    }
    return ClipboardImage(data: data);
  }

  static Future<Uint8List> _toPng(Uint8List bmp) async {
    try {
      final codec = await ui.instantiateImageCodec(bmp);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return png!.buffer.asUint8List();
    } catch (_) {
      throw const LocalClipboardException('failed');
    }
  }

  @override
  Future<void> writeImage(Uint8List image) =>
      _call('writeImage', {'image': image});

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Future<ClipboardMark?> mark() async {
    try {
      return ClipboardMark.fromJson(await _call('mark', const {}));
    } on LocalClipboardException {
      return null; // masaüstü ya da pano okunamıyor
    } on RcProtocolMismatchException {
      return null;
    }
  }

  Future<Map<String, Object?>> _call(
    String method,
    Map<String, Object?> args, [
    Duration? timeout,
  ]) async {
    try {
      final r = await _channel
          .invokeMapMethod<String, Object?>(method, args)
          .timeout(
            timeout ?? _timeout,
            onTimeout: () => throw const LocalClipboardException('busy'),
          );
      return r ?? const {};
    } on PlatformException catch (e) {
      throw LocalClipboardException(switch (e.code) {
        'busy' || 'too_large' => e.code,
        _ => 'failed',
      });
    } on MissingPluginException {
      throw const LocalClipboardException('failed');
    }
  }
}

final localClipboardProvider = Provider<LocalClipboard>(
  (_) => ChannelLocalClipboard(),
);
