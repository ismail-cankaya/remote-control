import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';

/// Android yayınında görüntünün sağındaki dikey çubuk: Geri, Ana ekran, Son uygulamalar,
/// Bildirimler ve Kilitle (`android.globalAction` / `power.lock`, ADR-0030 §8).
class AndroidSideBar extends StatelessWidget {
  const AndroidSideBar({
    super.key,
    required this.onAction,
    required this.onLock,
  });

  final ValueChanged<GlobalAction> onAction;
  final VoidCallback onLock;

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    Widget b(String tip, IconData icon, VoidCallback f) => IconButton(
      tooltip: tip,
      color: Colors.white,
      icon: Icon(icon),
      onPressed: f,
    );
    return Material(
      color: Colors.black87,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            b(
              l10n.androidBack,
              Icons.arrow_back,
              () => onAction(GlobalAction.back),
            ),
            b(
              l10n.androidHome,
              Icons.circle_outlined,
              () => onAction(GlobalAction.home),
            ),
            b(
              l10n.androidRecents,
              Icons.crop_square,
              () => onAction(GlobalAction.recents),
            ),
            b(
              l10n.androidNotifications,
              Icons.notifications_none,
              () => onAction(GlobalAction.notifications),
            ),
            b(l10n.androidLock, Icons.lock_outline, onLock),
          ],
        ),
      ),
    );
  }
}
