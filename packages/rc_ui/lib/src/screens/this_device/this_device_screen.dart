import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../error_text.dart';
import '../../shell/pairing_host.dart';
import 'admin_gateway.dart';
import 'paired_clients_list.dart';
import 'pairing_offer_card.dart';

/// "Bu cihaz": bu cihazın ajanına kumanda eşleştirme, erişim iptali. Eşleşme isteğinin onayı
/// burada değil, kabuğun kökündeki `PairingHost`'ta sorulur.
/// [header] listenin başına eklenir (telefonda ajan aç/kapa ve "İzinler" girişi).
class ThisDeviceScreen extends ConsumerStatefulWidget {
  const ThisDeviceScreen({super.key, this.header});

  final Widget? header;
  @override
  ConsumerState<ThisDeviceScreen> createState() => _ThisDeviceScreenState();
}

class _ThisDeviceScreenState extends ConsumerState<ThisDeviceScreen> {
  void _snack(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _start() async {
    try {
      await ref.read(pairingOfferProvider.notifier).start();
    } catch (e) {
      if (mounted) _snack(describeError(RcLocalizations.of(context), e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final gateway = ref.watch(adminGatewayProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.thisDeviceTitle)),
      body: switch (gateway) {
        AsyncData(:final value) => _content(value, l10n),
        AsyncError() => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(l10n.serviceUnavailable),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => ref.invalidate(adminGatewayProvider),
                child: Text(l10n.serviceRetry),
              ),
            ],
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _content(AdminGateway gw, RcLocalizations l10n) {
    final offer = ref.watch(pairingOfferProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.header case final h?) ...[h, const SizedBox(height: 16)],
        if (offer == null)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.qr_code_2),
              label: Text(l10n.pairNewDevice),
            ),
          )
        else
          PairingOfferCard(
            offer: offer,
            onStop: ref.read(pairingOfferProvider.notifier).stop,
            onExpired: () {
              ref.read(pairingOfferProvider.notifier).clear();
              _snack(l10n.pairingExpired);
            },
          ),
        const SizedBox(height: 24),
        Text(
          l10n.pairedSection,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const PairedClientsList(),
        _ElevationMethodSetting(gw),
      ],
    );
  }
}

/// Yönetici kontrolü onay yöntemi (yalnız ayarı destekleyen ajanda; Windows).
/// Seçim anında kaydedilir; hata olursa önceki değer kalır ve bildirim gösterilir.
class _ElevationMethodSetting extends StatefulWidget {
  const _ElevationMethodSetting(this.gw);
  final AdminGateway gw;

  @override
  State<_ElevationMethodSetting> createState() =>
      _ElevationMethodSettingState();
}

class _ElevationMethodSettingState extends State<_ElevationMethodSetting> {
  ElevationMethod? _method;
  bool _hidden = false; // ADR-0029 izni
  bool _sas = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ElevationMethodSetting old) {
    super.didUpdateWidget(old);
    if (!identical(old.gw, widget.gw)) _load();
  }

  Future<void> _load() async {
    try {
      final s = await widget.gw.settings();
      if (mounted) {
        setState(() {
          _method = s?.elevationMethod;
          _hidden = s?.allowHiddenIndicator ?? false;
          _sas = s?.allowSas ?? false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _method = null); // eski ajan: satır gizli
    }
  }

  Future<void> _set(ElevationMethod m) async {
    final prev = _method;
    if (m == prev || _saving) return;
    setState(() {
      _method = m;
      _saving = true;
    });
    try {
      final s = await widget.gw.setElevationMethod(m);
      if (mounted) setState(() => _method = s.elevationMethod);
    } catch (e) {
      if (!mounted) return;
      final l10n = RcLocalizations.of(context);
      setState(() => _method = prev);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(l10n.settingSaveFailed(describeActionError(l10n, e))),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Anahtarı hemen çevirir, ajan kaydedemezse eski haline döndürür.
  Future<void> _toggle(
    bool prev,
    bool v,
    void Function(bool v) apply,
    Future<bool> Function() save,
  ) async {
    if (v == prev || _saving) return;
    setState(() {
      apply(v);
      _saving = true;
    });
    try {
      final saved = await save();
      if (mounted) setState(() => apply(saved));
    } catch (e) {
      if (!mounted) return;
      final l10n = RcLocalizations.of(context);
      setState(() => apply(prev));
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(l10n.settingSaveFailed(describeActionError(l10n, e))),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setHidden(bool v) => _toggle(
    _hidden,
    v,
    (x) => _hidden = x,
    () async =>
        (await widget.gw.setAllowHiddenIndicator(v)).allowHiddenIndicator,
  );

  Future<void> _setSas(bool v) => _toggle(
    _sas,
    v,
    (x) => _sas = x,
    () async => (await widget.gw.setAllowSas(v)).allowSas,
  );

  @override
  Widget build(BuildContext context) {
    final method = _method;
    if (method == null) return const SizedBox.shrink();
    final l10n = RcLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.elevationMethodSection,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(l10n.elevationMethodHint),
          RadioGroup<ElevationMethod>(
            groupValue: method,
            onChanged: (v) {
              if (v != null) _set(v);
            },
            child: Column(
              children: [
                RadioListTile<ElevationMethod>(
                  value: ElevationMethod.password,
                  enabled: !_saving,
                  title: Text(l10n.elevationMethodPassword),
                  subtitle: Text(l10n.elevationMethodPasswordHint),
                ),
                RadioListTile<ElevationMethod>(
                  value: ElevationMethod.prompt,
                  enabled: !_saving,
                  title: Text(l10n.elevationMethodPrompt),
                  subtitle: Text(l10n.elevationMethodPromptHint),
                ),
              ],
            ),
          ),
          SwitchListTile(
            value: _hidden,
            onChanged: _saving ? null : _setHidden,
            title: Text(l10n.allowHiddenIndicator),
            subtitle: Text(l10n.allowHiddenIndicatorHint),
          ),
          SwitchListTile(
            value: _sas,
            onChanged: _saving ? null : _setSas,
            title: Text(l10n.allowSas),
            subtitle: Text(l10n.allowSasHint),
          ),
        ],
      ),
    );
  }
}
