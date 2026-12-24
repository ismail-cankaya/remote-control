import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import 'support_call.dart';

/// Görüşmenin görüntüleri: karşıdan gelen büyük, bu cihazın kamerası köşede küçük.
class CallVideo extends StatelessWidget {
  const CallVideo(
    this.call, {
    super.key,
    required this.pcSide,
    this.height,
    this.dense = false,
  });
  final SupportCall call;

  /// Bu uç görüşülen bilgisayardır.
  final bool pcSide;
  final double? height;

  /// Boşluksuz ve köşesiz (canlı ekrandaki kutu).
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final peer = call.peer;
    final theirs = pcSide ? SupportMedium.adminCam : SupportMedium.pcCam;
    final mine = pcSide ? SupportMedium.pcCam : SupportMedium.adminCam;
    if (peer == null || !call.media.any((m) => m.video)) {
      return const SizedBox.shrink();
    }
    final l10n = RcLocalizations.of(context);
    final h =
        height ??
        (MediaQuery.sizeOf(context).height * 0.5).clamp(180, 640).toDouble();
    return Padding(
      padding: EdgeInsets.only(bottom: dense ? 0 : 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(dense ? 0 : 16),
        child: ColoredBox(
          color: Colors.black,
          child: SizedBox(
            height: h,
            width: double.infinity,
            child: ListenableBuilder(
              listenable: peer.videos,
              builder: (context, _) {
                Widget? view(SupportMedium m, String label) {
                  final v = call.media.contains(m) ? peer.video(m) : null;
                  return v == null
                      ? null
                      : Semantics(
                          key: ValueKey(m),
                          label: label,
                          image: true,
                          child: v,
                        );
                }

                final own = view(mine, l10n.callOwnVideo);
                final other = view(theirs, l10n.callOtherVideo(call.name));
                if (!call.media.contains(theirs)) {
                  return own ?? const _Waiting();
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    other ?? const _Waiting(),
                    if (own != null)
                      PositionedDirectional(
                        end: 12,
                        bottom: 12,
                        width: h * 0.32,
                        height: h * 0.32,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: ColoredBox(color: Colors.black87, child: own),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      RcLocalizations.of(context).callVideoWaiting,
      style: const TextStyle(color: Colors.white),
    ),
  );
}
