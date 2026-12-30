import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/providers.dart';
import '../../widgets/motion.dart';

const kDefaultAgentPort = 47800;

/// Geçerli IPv4 adresi ya da ağ adı mı? Yalnız rakam ve noktadan oluşan metin IPv4 sayılır:
/// `192.168.1.300` ad olarak kabul edilmez.
bool isValidHost(String host) {
  if (RegExp(r'^[0-9.]+$').hasMatch(host)) {
    final parts = host.split('.');
    return parts.length == 4 &&
        parts.every((p) => p.isNotEmpty && p.length <= 3 && int.parse(p) < 256);
  }
  return host.length <= 253 &&
      host
          .split('.')
          .every(
            (l) =>
                RegExp(r'^[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$')
                    .hasMatch(l),
          );
}

/// Elle ek adres ve isteğe bağlı adını sorar; vazgeçilirse null.
Future<(AgentAddress, String)?> showAddressDialog(BuildContext context) =>
    showRcDialog<(AgentAddress, String)>(
      context: context,
      builder: (_) => const _AddressDialog(),
    );

class _AddressDialog extends StatefulWidget {
  const _AddressDialog();

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  final _form = GlobalKey<FormState>();
  final _host = TextEditingController();
  final _port = TextEditingController();
  final _name = TextEditingController();

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _name.dispose();
    super.dispose();
  }

  int? get _portValue {
    final t = _port.text.trim();
    if (t.isEmpty) return kDefaultAgentPort;
    final p = int.tryParse(t);
    return p == null || p < 1 || p > 65535 ? null : p;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (
      (host: _host.text.trim(), port: _portValue!),
      _name.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.addressNew),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const Key('addressHost'),
                controller: _host,
                autofocus: true,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: l10n.addressTitle,
                  errorMaxLines: 2,
                ),
                validator: (v) =>
                    isValidHost((v ?? '').trim()) ? null : l10n.addressInvalid,
              ),
              TextFormField(
                key: const Key('addressPort'),
                controller: _port,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: l10n.portTitle,
                  helperText: l10n.addressPortHelp,
                  errorMaxLines: 2,
                ),
                validator: (_) => _portValue == null ? l10n.portInvalid : null,
              ),
              TextFormField(
                key: const Key('addressName'),
                controller: _name,
                maxLength: kMaxClientNameLength,
                decoration: InputDecoration(
                  labelText: l10n.addressNameTitle,
                  helperText: l10n.addressNameHint,
                  helperMaxLines: 2,
                ),
                onFieldSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.addressAdd)),
      ],
    );
  }
}
