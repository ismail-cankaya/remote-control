import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../theme/rc_palettes.dart';
import '../../widgets/duration_text.dart';
import '../sas_dialog.dart';

/// Açık eşleştirme oturumu: QR, büyük kod ve geri sayım. Süre dolunca [onExpired].
class PairingOfferCard extends StatefulWidget {
  const PairingOfferCard({
    super.key,
    required this.offer,
    required this.onStop,
    required this.onExpired,
  });
  final PairingOffer offer;
  final VoidCallback onStop;
  final VoidCallback onExpired;

  @override
  State<PairingOfferCard> createState() => _PairingOfferCardState();
}

class _PairingOfferCardState extends State<PairingOfferCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_remaining() <= Duration.zero) {
        _timer?.cancel();
        widget.onExpired();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Duration _remaining() => widget.offer.expiresAt.difference(DateTime.now());

  static String _clock(Duration d) {
    final s = d.isNegative ? 0 : d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Wrap(
          spacing: 32,
          runSpacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              color: kQrBackground,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: widget.offer.qrUri, size: 200),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatSas(widget.offer.code),
                    style: theme.textTheme.displayMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(l10n.pairingCodeValid(_clock(_remaining()))),
                  const SizedBox(height: 16),
                  if (widget.offer.guest case final guest?) ...[
                    Text(
                      l10n.guestOffer(durationText(l10n, guest)),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(l10n.pairingInstructions),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: widget.onStop,
                    child: Text(l10n.stopPairing),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
