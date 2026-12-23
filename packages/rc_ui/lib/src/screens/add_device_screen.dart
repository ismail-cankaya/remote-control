import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../bluetooth_input/bt_device.dart';
import '../l10n/rc_localizations.dart';
import '../state/agent_gateway.dart';
import '../state/providers.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'bluetooth_input_page.dart';
import 'error_text.dart';
import 'sas_dialog.dart';

/// QR tarayıcı (yalnız mobil); taranan metni veya vazgeçilirse null döner.
typedef QrScanner = Future<String?> Function(BuildContext context);

/// Cihaz ekleme ekranını açar; [host] verilirse adres dolu gelir (ağda bulunan cihaz).
Future<void> openAddDevice(
  BuildContext context, {
  QrScanner? qrScanner,
  String? host,
  int? port,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => AddDeviceScreen(
      qrScanner: qrScanner,
      initialHost: host,
      initialPort: port,
    ),
  ),
);

/// Cihaz ekleme: QR (tarayıcı verilmişse) veya adres + port + 6 haneli kod (SAS).
class AddDeviceScreen extends ConsumerStatefulWidget {
  const AddDeviceScreen({
    super.key,
    this.qrScanner,
    this.initialHost,
    this.initialPort,
  });
  final QrScanner? qrScanner;
  final String? initialHost;
  final int? initialPort;

  @override
  ConsumerState<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

class _AddDeviceScreenState extends ConsumerState<AddDeviceScreen> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.initialHost ?? '');
  late final _port = TextEditingController(
    text: '${widget.initialPort ?? 47800}',
  );
  final _code = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = describePairingError(RcLocalizations.of(context), e),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manual() async {
    if (!_form.currentState!.validate()) return;
    // Meşgul göstergesi yalnız bağlantı kurulurken; SAS penceresi kendi durumunu gösterir.
    SasSession? session;
    await _run(() async {
      session = await ref
          .read(agentGatewayProvider)
          .beginSas(
            host: _host.text.trim(),
            port: int.parse(_port.text.trim()),
            code: _code.text.trim(),
          );
    });
    final s = session;
    if (s == null) return;
    if (!mounted) {
      await s.cancel();
      return;
    }
    final agent = await showSasDialog(context, s);
    if (agent == null || !mounted) return;
    await _run(() async {
      await ref.read(pairedAgentsProvider.notifier).add(agent);
      if (mounted) Navigator.of(context).pop(agent);
    });
  }

  Future<void> _qr() async {
    final raw = await widget.qrScanner!(context);
    if (raw == null || !mounted) return;
    await _run(() async {
      final agent = await ref.read(agentGatewayProvider).pairWithQr(raw);
      await ref.read(pairedAgentsProvider.notifier).add(agent);
      if (mounted) Navigator.of(context).pop(agent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    return Scaffold(
      body: PageFrame(
        title: l10n.addDevice,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: () => Navigator.of(context).pop(),
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(p, 0, p, 24),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RcBox(child: _fields(l10n)),
                  if (ref.watch(btInputDeviceProvider) != null) ...[
                    const SizedBox(height: 20),
                    SettingsGroup(
                      children: [
                        NavRow(
                          icon: Icons.bluetooth,
                          title: l10n.btAddEntry,
                          subtitle: l10n.btAddEntryHint,
                          onTap: () => openBluetoothInput(context),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fields(RcLocalizations l10n) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.qrScanner != null) ...[
          FilledButton.tonalIcon(
            onPressed: _busy ? null : _qr,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l10n.scanQr),
          ),
          const SizedBox(height: 24),
        ],
        TextFormField(
          key: const Key('host'),
          controller: _host,
          decoration: InputDecoration(labelText: l10n.hostLabel),
          keyboardType: TextInputType.url,
          validator: (v) => (v ?? '').trim().isEmpty ? l10n.hostRequired : null,
        ),
        TextFormField(
          key: const Key('port'),
          controller: _port,
          decoration: InputDecoration(labelText: l10n.portLabel),
          keyboardType: TextInputType.number,
          validator: (v) {
            final p = int.tryParse((v ?? '').trim());
            return p == null || p < 1 || p > 65535 ? l10n.portInvalid : null;
          },
        ),
        TextFormField(
          key: const Key('code'),
          controller: _code,
          decoration: InputDecoration(
            labelText: l10n.codeLabel,
            helperText: l10n.codeHint,
          ),
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [LengthLimitingTextInputFormatter(6)],
          validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim())
              ? null
              : l10n.codeInvalid,
        ),
        const SizedBox(height: 16),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          onPressed: _busy ? null : _manual,
          child: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l10n.connect),
        ),
      ],
    ),
  );
}
