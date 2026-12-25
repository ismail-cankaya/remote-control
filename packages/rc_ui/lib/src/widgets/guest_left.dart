import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../screens/balance/balance_text.dart';

/// Misafirin kalan süresini yazar ve kendini günceller (ADR-0097).
class GuestLeft extends StatefulWidget {
  const GuestLeft({super.key, required this.until, required this.builder});
  final DateTime until;
  final Widget Function(BuildContext context, String left) builder;

  @override
  State<GuestLeft> createState() => _GuestLeftState();
}

class _GuestLeftState extends State<GuestLeft> {
  late final Timer _timer = Timer.periodic(
    const Duration(seconds: 15),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(
    context,
    balanceTime(
      RcLocalizations.of(context),
      widget.until.difference(DateTime.now()),
      roundUp: true,
    ),
  );
}
