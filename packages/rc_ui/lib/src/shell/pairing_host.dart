import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import '../screens/sas_dialog.dart';
import '../screens/this_device/admin_gateway.dart';
import '../widgets/motion.dart';
import 'lock_host.dart';

/// Bu cihazda açık olan eşleştirme oturumu (kod ve QR); yoksa null.
class PairingOfferNotifier extends Notifier<PairingOffer?> {
  @override
  PairingOffer? build() => null;

  /// Yeni oturum açar; açılamazsa hatayı fırlatır.
  Future<void> start({Duration? guest}) async {
    final gw = await ref.read(adminGatewayProvider.future);
    final offer = await gw.startPairing(guest: guest);
    if (ref.mounted) state = offer;
  }

  /// Oturumu kapatır; ajan yanıt vermese de kart kalkar (kodun süresi zaten dolar).
  Future<void> stop() async {
    state = null;
    try {
      await (await ref.read(adminGatewayProvider.future)).cancelPairing();
    } catch (_) {}
  }

  /// Oturum bitti (tamamlandı, başarısız oldu ya da süresi doldu).
  void clear() => state = null;
}

final pairingOfferProvider =
    NotifierProvider<PairingOfferNotifier, PairingOffer?>(
      PairingOfferNotifier.new,
    );

/// Kabuğun kökünde durur: bu cihaza eşleşme isteği hangi sayfada, hatta uzak ekran
/// görünümünde olunursa olunsun sorulur (pencere kök `Navigator`'da açılır).
class PairingHost extends ConsumerStatefulWidget {
  const PairingHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<PairingHost> createState() => _PairingHostState();
}

class _PairingHostState extends ConsumerState<PairingHost> {
  StreamSubscription<RcEvent>? _events;
  AdminGateway? _subscribed;
  ModalRoute<Object?>? _sasDialog; // açık SAS penceresi

  @override
  void initState() {
    super.initState();
    ref.listenManual(adminGatewayProvider, (_, next) {
      if (next case AsyncData(:final value)) _subscribe(value);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  void _subscribe(AdminGateway gw) {
    if (identical(gw, _subscribed)) return;
    _events?.cancel();
    _subscribed = gw;
    _events = gw.events.listen((e) => _onEvent(gw, e));
  }

  void _snack(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  void _closeSasDialog() {
    final r = _sasDialog;
    _sasDialog = null;
    // Üstünde başka pencere olabilir: yalnız SAS penceresi kapanır.
    if (r != null && r.isActive) r.navigator?.removeRoute(r);
  }

  Future<void> _onEvent(AdminGateway gw, RcEvent e) async {
    if (!mounted) return;
    final l10n = RcLocalizations.of(context);
    switch (e.event) {
      case 'admin.pairing.sasPending':
        _closeSasDialog(); // yanıtsız kalmış eski istek yeni isteğin yerine onaylanmasın
        final approve = await _askSas(
          e.data['sas'] as String? ?? '',
          e.data['clientName'] as String? ?? '',
          guest: e.data['guest'] == true,
        );
        if (approve == null) return;
        try {
          await gw.decide(approve);
        } catch (err) {
          if (mounted) _snack(describeError(l10n, err));
        }
      case 'admin.pairing.completed':
        _closeSasDialog();
        ref.read(pairingOfferProvider.notifier).clear();
        ref.invalidate(pairedClientsProvider);
        _snack(l10n.pairingCompleted(e.data['name'] as String? ?? ''));
      case 'admin.pairing.failed':
        _closeSasDialog();
        ref.read(pairingOfferProvider.notifier).clear();
        _snack(l10n.pairingFailed);
    }
  }

  /// true: onay, false: ret, null: pencere olay nedeniyle kapandı.
  Future<bool?> _askSas(String sas, String clientName, {bool guest = false}) {
    final l10n = RcLocalizations.of(context);
    return showRcDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) {
        _sasDialog = ModalRoute.of(c);
        void close(bool approve) {
          _sasDialog = null;
          Navigator.of(c).pop(approve);
        }

        return PopScope(
          canPop: false, // geri tuşu yanıtsız bırakmasın; Reddet açıkça seçilir
          child: AlertDialog(
            scrollable: true,
            title: Text(l10n.sasApproveTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(formatSas(sas), style: Theme.of(c).textTheme.displaySmall),
                const SizedBox(height: 16),
                Text(
                  guest
                      ? l10n.guestSasBody(clientName)
                      : l10n.sasApproveBody(clientName),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => close(false),
                child: Text(l10n.reject),
              ),
              FilledButton(
                onPressed: () => close(true),
                child: Text(l10n.approve),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => LockHost(child: widget.child);
}
