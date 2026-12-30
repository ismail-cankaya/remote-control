import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import 'device_icon.dart';
import 'motion.dart';
import 'page_frame.dart';
import 'status_dot.dart';

/// Eşli cihazlar yan yana; seçili olan görünür yere kaydırılır. [onAll] verilirse sonda [allLabel]
/// ("Tüm cihazlar") durur. [onHere] verilirse başta bu cihaz vardır; [selected] null iken seçilidir.
class DeviceChips extends ConsumerStatefulWidget {
  const DeviceChips({
    super.key,
    required this.selected,
    required this.onPick,
    this.onAll,
    this.allLabel,
    this.onHere,
    this.agents,
  });
  final String? selected;
  final ValueChanged<String> onPick;
  final VoidCallback? onAll, onHere;
  final String? allLabel;

  /// null: bütün eşli cihazlar.
  final List<PairedAgent>? agents;

  @override
  ConsumerState<DeviceChips> createState() => _DeviceChipsState();
}

class _DeviceChipsState extends ConsumerState<DeviceChips> {
  final _selected = GlobalKey();
  late final _scroll = _StripController(_place);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Seçili cihazı ortalayan kaydırma; satır yeni yerleşti, daha çizilmedi. Boyut yerine komşu
  /// kutuların yeri okunur.
  double? _place(double viewport, double max) {
    final item = _selected.currentContext?.findRenderObject();
    if (item is! RenderBox) return null;
    final place = item.parentData! as FlexParentData;
    final from = place.offset.dx;
    final next = place.nextSibling?.parentData as FlexParentData?;
    final p = pagePadding(context);
    final to = next?.offset.dx ?? max + viewport - 2 * p;
    return p + (from + to) / 2 - viewport / 2;
  }

  @override
  Widget build(BuildContext context) {
    final DeviceChips(:selected, :onPick, :onAll, :allLabel, :onHere) = widget;
    final l10n = RcLocalizations.of(context);
    final agents =
        widget.agents ?? ref.watch(pairedAgentsProvider).value ?? const [];
    final p = pagePadding(context);
    return SingleChildScrollView(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(p, 0, p, 12),
      child: Row(
        children: [
          if (onHere case final here?)
            Padding(
              key: selected == null ? _selected : null,
              padding: const EdgeInsets.only(right: 8),
              child: _Chip(
                icon: Icons.computer,
                label: l10n.thisDeviceTitle,
                selected: selected == null,
                onTap: here,
              ),
            ),
          for (final a in agents)
            Padding(
              key: a.deviceId == selected ? _selected : ValueKey(a.deviceId),
              padding: const EdgeInsets.only(right: 8),
              child: _Chip(
                icon: deviceIcon(a.platform),
                label: a.displayName,
                presence: ref.watch(presenceProvider(a.deviceId)),
                selected: a.deviceId == selected,
                onTap: () => onPick(a.deviceId),
              ),
            ),
          if (onAll case final all?)
            _Chip(
              icon: Icons.grid_view_outlined,
              label: allLabel ?? l10n.allDevices,
              selected: false,
              onTap: all,
            ),
        ],
      ),
    );
  }
}

/// İlk yerleşimde, çizilmeden önce seçili kutuyu görünür yere getirir.
class _StripController extends ScrollController {
  _StripController(this.place);
  final double? Function(double viewport, double max) place;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _StripPosition(
    place,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );
}

class _StripPosition extends ScrollPositionWithSingleContext {
  _StripPosition(
    this.place, {
    required super.physics,
    required super.context,
    super.oldPosition,
  });
  final double? Function(double viewport, double max) place;
  var _placed = false;

  @override
  bool applyContentDimensions(double min, double max) {
    if (!_placed) {
      if (place(viewportDimension, max) case final to?) {
        _placed = true;
        correctPixels(to.clamp(min, max));
      }
    }
    return super.applyContentDimensions(min, max);
  }
}

class _Chip extends StatefulWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.presence,
  });
  final IconData icon;
  final String label;
  final Presence? presence;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Chip> createState() => _ChipState();
}

class _ChipState extends State<_Chip> {
  @override
  void didUpdateWidget(_Chip old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _reveal();
  }

  void _reveal() {
    if (!widget.selected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Yalnız kendi yatay listesi kayar; sayfa yerinde kalır.
      Scrollable.of(context).position.ensureVisible(
        context.findRenderObject()!,
        alignment: .5,
        duration: motionOff(context) ? Duration.zero : kMotionShort,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final color = widget.selected ? c.onSelected : c.ink;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: widget.selected,
        child: Material(
          color: widget.selected ? c.selected : c.surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: widget.selected ? c.accent : c.line,
              width: widget.selected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(kButtonRadius),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: kTouchTarget,
                // Uzun ad ekranı kaplamasın.
                maxWidth: MediaQuery.sizeOf(context).width * .7,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(widget.icon, size: 19, color: color),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge
                            ?.copyWith(color: color),
                      ),
                    ),
                    if (widget.presence case final p?) ...[
                      const SizedBox(width: 8),
                      StatusDot(p, compact: true),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
