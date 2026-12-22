import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

const _channel = MethodChannel('rc/send_text');

/// `SendTextActivity`'nin (Android) uygulaması: paylaşılan metin ya da dosyalar.
Future<void> runSendText() async {
  WidgetsFlutterBinding.ensureInitialized();
  final text = await _channel.invokeMethod<String>('text') ?? '';
  // Dosyayla gelen açıklama yazısı değil, dosya gönderilir.
  final files = await _channel.invokeListMethod<String>('files') ?? const [];
  await runRcApp(
    RcApp(
      home: files.isEmpty
          ? SendTextSheet(text: text, onClose: _close)
          : SendFilesSheet(
              names: files,
              share: ChannelFileShare(_channel),
              onClose: _close,
            ),
    ),
    overrides: [
      meteredProvider.overrideWithValue(
        () async => await _channel.invokeMethod<bool>('metered') ?? true,
      ),
    ],
  );
}

void _close() => _channel.invokeMethod<void>('close');
