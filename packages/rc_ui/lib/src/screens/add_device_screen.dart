import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_device.dart';
import '../help/help_here.dart';
import '../l10n/rc_localizations.dart';
import '../state/agent_gateway.dart';
import '../state/bluetooth_link.dart';
import '../state/providers.dart';
import '../widgets/page_frame.dart';
import '../widgets/rc_box.dart';
import '../widgets/settings_group.dart';
import 'bluetooth_input_page.dart';
import 'error_text.dart';
import 'sas_dialog.dart';

/// QR tarayıcı (yalnız mobil); taranan metni veya vazgeçilirse null döner.
typedef QrScanner = Future<String?> Function(BuildContext context);

/// Uygulamanın QR tarayıcısı; ekrana ayrıca verilmediğinde bu kullanılır (mobil).
final qrScannerProvider = Provider<QrScanner?>((_) => null);

/// Cihaz ekleme ekranını açar; [host] verilirse adres dolu gelir (ağda bulunan cihaz).
Future<void> openAddDevice(
  BuildContext context, {
  QrScanner? qrScanner,
  String? host,
  int? port,
  BtHost? bluetooth,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => AddDeviceScreen(
      qrScanner: qrScanner,
      initialHost: host,
      initialPort: port,
      bluetooth: bluetooth,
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
    this.bluetooth,
  });
  final QrScanner? qrScanner;
  final String? initialHost;
  final int? initialPort;

  /// Verilirse bu eşli bilgisayarla Bluetooth'tan eşleşilir; adres sorulmaz.
  final BtHost? bluetooth;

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
  QrScanner? get _scanner => widget.qrScanner ?? ref.read(qrScannerProvider);
  var _busy = false;
  String? _error;
  String? _errorHelp;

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
        final l10n = RcLocalizations.of(context);
        final tunnel = e is RcUnreachableException && widget.bluetooth != null;
        setState(() {
          _error = tunnel ? l10n.btTunnelFailed : describePairingError(l10n, e);
          _errorHelp = tunnel ? 'bluetooth' : helpForError(e, pairing: true);
        });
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
      final bt = widget.bluetooth;
      final tunnel = bt == null
          ? null
          : await ref.read(bluetoothTunnelProvider)!.open(bt.address);
      session = await ref
          .read(agentGatewayProvider)
          .beginSas(
            host: tunnel == null ? _host.text.trim() : '127.0.0.1',
            port: tunnel ?? int.parse(_port.text.trim()),
            code: _code.text.trim(),
          );
    });
    final s = session;
    if (s == null) return;
    if (!mounted) {
      await s.cancel();
      return;
    }
    final paired = await showSasDialog(context, s);
    if (paired == null || !mounted) return;
    await _run(() async {
      final bt = widget.bluetooth;
      final agent = bt == null
          ? paired
          : await bluetoothPaired(
              ref.read(agentGatewayProvider),
              ref.read(bluetoothTunnelProvider)!,
              paired,
              bt.address,
            );
      await ref.read(pairedAgentsProvider.notifier).add(agent);
      if (mounted) Navigator.of(context).pop(agent);
    });
  }

  Future<void> _qr() async {
    final raw = await _scanner!(context);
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
        help: widget.bluetooth != null
            ? 'bluetooth'
            : ref.watch(clientDescriptionProvider).platform == 'android'
            ? 'add-pc'
            : 'add-phone',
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
                          onTap: () => openBluetoothInput(
                            context,
                            computer: widget.bluetooth?.name,
                          ),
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
        if (widget.bluetooth case final bt?) ...[
          Text(bt.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(l10n.btPairHint),
          const SizedBox(height: 16),
        ] else if (_scanner != null) ...[
          FilledButton.tonalIcon(
            onPressed: _busy ? null : _qr,
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(l10n.scanQr),
          ),
          const SizedBox(height: 24),
        ],
        if (widget.bluetooth == null)
          TextFormField(
            key: const Key('host'),
            controller: _host,
            decoration: InputDecoration(labelText: l10n.hostLabel),
            keyboardType: TextInputType.url,
            validator: (v) =>
                (v ?? '').trim().isEmpty ? l10n.hostRequired : null,
          ),
        if (widget.bluetooth == null)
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                HelpLinkButton(_errorHelp),
              ],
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
