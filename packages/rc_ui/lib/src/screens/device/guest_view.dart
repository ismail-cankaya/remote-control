import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../screen/screen_tab.dart';
import '../../widgets/guest_left.dart';
import '../../widgets/page_frame.dart';
import '../../widgets/rc_box.dart';

/// Misafir olduğumuz cihazın sayfası (ADR-0097): kalan süre ve ekranı izleme; başka bölüm yok.
class GuestView extends StatelessWidget {
  const GuestView({super.key, required this.agent});
  final PairedAgent agent;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    Widget box(String title) => RcBox(
      icon: Icons.schedule,
      title: title,
      child: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(l10n.guestHere),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(p, 0, p, 0),
          child: switch (agent.guestUntil) {
            final until? => GuestLeft(
              until: until,
              builder: (_, left) => box(l10n.guestLeft(left)),
            ),
            null => box(l10n.guestMark),
          },
        ),
        Expanded(child: ScreenTab(deviceId: agent.deviceId)),
      ],
    );
  }
}
