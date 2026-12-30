import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../nav/device_sections.dart';
import '../../nav/nav_state.dart';
import '../../screen/last_frame.dart';
import '../../screen/screen_session.dart';
import '../../screen/screen_top_bar.dart' show qualityLabel;
import '../../state/app_prefs.dart';
import '../../state/last_value.dart';
import '../../theme.dart';
import '../../theme/rc_colors.dart';
import '../panel/format.dart';

/// Genel bakışın en büyük kutusu: Ekran. İçindeki resim çizim ya da kapanan yayının silik son
/// karesidir; canlı önizleme değildir, yayın başlatmaz.
class ScreenHero extends ConsumerWidget {
  const ScreenHero({
    super.key,
    required this.deviceId,
    required this.state,
    required this.android,
    this.artHeight = 190,
  });
  final String deviceId;
  final CapabilityState state;
  final bool android;
  final double artHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final text = Theme.of(context).textTheme;
    final on = state == CapabilityState.available;
    final monitors = on
        ? watchLast(ref, screenMonitorsProvider(deviceId))?.length
        : null;
    final quality = ref.watch(
      appPrefsProvider.select((p) => qualityFor(p, deviceId)),
    );
    final frame = ref.watch(lastFramesProvider.select((m) => m[deviceId]));
    final info = on
        ? [
            if (monitors != null && monitors > 0)
              monitors == 1 ? l10n.screenOne : l10n.screenMany(monitors),
            l10n.screenQualityOf(qualityLabel(l10n, quality)),
            if (frame != null) l10n.lastFrameAt(_when(frame.at)),
          ].join(' · ')
        : capabilityReason(l10n, state);
    final open = on || state == CapabilityState.locked
        ? () => ref.read(navProvider.notifier).openSection(DeviceSection.screen)
        : null;
    return Material(
      color: c.hero,
      borderRadius: BorderRadius.circular(kBoxRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        excludeFromSemantics: true, // düğmesi zaten okunur ve odaklanır
        canRequestFocus: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: SizedBox(
                  height: artHeight,
                  child: frame == null
                      ? CustomPaint(
                          painter: _ScreenArt(c.onHero, android: android),
                        )
                      : _LastFrameView(frame),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.panelScreenTab,
                        style: text.titleMedium?.copyWith(color: c.onHero),
                      ),
                      Text(
                        info,
                        style: text.bodySmall?.copyWith(color: c.heroMuted),
                      ),
                    ],
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.heroButton,
                      foregroundColor: c.onHeroButton,
                    ),
                    onPressed: open,
                    child: Text(l10n.openScreen),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bugünse saat, değilse gün ve saat.
String _when(DateTime t) =>
    DateFormat(DateUtils.isSameDay(t, DateTime.now()) ? 'HH:mm' : 'dd.MM HH:mm')
        .format(t);

/// Kapanan yayının silik son karesi; dik kare kırpılmaz.
class _LastFrameView extends StatelessWidget {
  const _LastFrameView(this.frame);
  final LastFrame frame;

  @override
  Widget build(BuildContext context) {
    final image = frame.image;
    return ClipRRect(
      borderRadius: BorderRadius.circular(kButtonRadius),
      child: Opacity(
        opacity: .55,
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: RawImage(
            image: image,
            fit: image.height > image.width ? BoxFit.contain : BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
        ),
      ),
    );
  }
}

/// İki pencere (PC) ya da telefon çizimi; rengi temanın kutu yazısından türer.
class _ScreenArt extends CustomPainter {
  const _ScreenArt(this.color, {required this.android});
  final Color color;
  final bool android;

  @override
  void paint(Canvas canvas, Size s) {
    Paint fill(double a) => Paint()..color = color.withValues(alpha: a);
    RRect box(Rect r, double radius) =>
        RRect.fromRectAndRadius(r, Radius.circular(radius));
    canvas.drawRRect(box(Offset.zero & s, kButtonRadius), fill(.09));
    if (android) {
      final h = s.height * .84;
      final w = h * .72;
      final left = (s.width - w) / 2;
      final top = s.height - h;
      canvas.save();
      canvas.clipRect(Offset.zero & s);
      canvas.drawRRect(
        box(Rect.fromLTWH(left, top, w, h + 30), 18),
        Paint()
          ..color = color.withValues(alpha: .5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      final cell = w / 4.6;
      for (var r = 0; r < 3; r++) {
        for (var k = 0; k < 3; k++) {
          canvas.drawRRect(
            box(
              Rect.fromLTWH(
                left + w * .13 + k * cell * 1.2,
                top + h * .14 + r * cell * 1.2,
                cell,
                cell,
              ),
              7,
            ),
            fill(.3),
          );
        }
      }
      canvas.restore();
      return;
    }
    for (final r in [
      Rect.fromLTWH(
        s.width * .09,
        s.height * .14,
        s.width * .46,
        s.height * .6,
      ),
      Rect.fromLTWH(s.width * .4, s.height * .28, s.width * .5, s.height * .56),
    ]) {
      canvas.drawRRect(box(r, 6), fill(.2));
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(r.left, r.top, r.width, 9),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        fill(.25),
      );
    }
  }

  @override
  bool shouldRepaint(_ScreenArt old) =>
      old.color != color || old.android != android;
}
