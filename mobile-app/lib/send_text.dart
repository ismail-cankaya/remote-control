import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

const _channel = MethodChannel('rc/send_text');

/// `SendTextActivity`'nin (Android) uygulaması.
Future<void> runSendText() async {
  WidgetsFlutterBinding.ensureInitialized();
  final text = await _channel.invokeMethod<String>('text') ?? '';
  await runRcApp(SendTextApp(text));
}

class SendTextApp extends StatelessWidget {
  const SendTextApp(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => RcApp(
    home: SendTextSheet(
      text: text,
      onClose: () => _channel.invokeMethod<void>('close'),
    ),
  );
}
