import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:rc_ui/rc_ui.dart';

/// Eşleştirme QR'ı mı (`rcontrol://` ile başlar)?
bool isPairingQr(String? raw) => raw != null && raw.startsWith('rcontrol://');

/// Tam ekran tarayıcıyı açar; ilk eşleştirme QR'ının metnini veya vazgeçilirse null döner.
Future<String?> scanPairingQr(BuildContext context) =>
    Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const QrScannerPage()));

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key});
  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  var _done = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      if (isPairingQr(b.rawValue)) {
        _done = true;
        Navigator.of(context).pop(b.rawValue);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: HelpTitle(l10n.scanQr, topic: 'add-pc')),
      body: MobileScanner(controller: _controller, onDetect: _onDetect),
    );
  }
}
