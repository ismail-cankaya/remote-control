import 'package:material_ui/material_ui.dart';

import '../nav/nav_state.dart';
import '../widgets/motion.dart';

/// Kabuğun gösterdiği yer, geçişi seçmek için.
MotionPlace motionPlace(NavState n) => MotionPlace(
  (
    n.page,
    n.deviceId,
    n.section,
    n.settings,
    n.settingsDeviceId,
    n.settingsAddresses,
  ),
  tab: n.tab,
  depth: n.depth,
);

/// Üst sayfalar: ilk açıldığında kurulur, sonra canlı kalır (kaydırma, açık kod, oturum).
class LazyStack extends StatefulWidget {
  const LazyStack({super.key, required this.index, required this.builders});
  final int index;
  final List<WidgetBuilder> builders;

  @override
  State<LazyStack> createState() => _LazyStackState();
}

class _LazyStackState extends State<LazyStack> {
  final _seen = <int>{};

  @override
  Widget build(BuildContext context) {
    _seen.add(widget.index);
    return IndexedStack(
      index: widget.index,
      sizing: StackFit.expand,
      children: [
        for (final (i, b) in widget.builders.indexed)
          _seen.contains(i)
              // Görünmeyen sayfa Tab ile gezilmez; canlandırma ve yoklamaları durur.
              ? ExcludeFocus(
                  excluding: i != widget.index,
                  child: TickerMode(
                    enabled: i == widget.index,
                    child: Builder(builder: b),
                  ),
                )
              : const SizedBox.shrink(),
      ],
    );
  }
}
