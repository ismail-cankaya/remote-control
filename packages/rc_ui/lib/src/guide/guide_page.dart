import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/scene.dart';
import '../l10n/rc_localizations.dart';
import '../state/app_prefs.dart';
import '../state/providers.dart';
import '../theme.dart';
import '../theme/rc_colors.dart';
import '../widgets/motion.dart';
import '../widgets/settings_group.dart';
import 'app_mark.dart';

/// Rehber nasıl bitti.
enum GuideEnd { later, addDevice, showCode }

/// Dört sayfalık tanıtım (ADR-0118): ne işe yarar, kim kimi yönetecek, işlevler, ilk cihaz.
class GuidePage extends ConsumerStatefulWidget {
  const GuidePage({super.key, required this.onEnd, this.firstOpen = false});
  final ValueChanged<GuideEnd> onEnd;

  /// Uygulama ilk kez açıldı: ilk sayfada dil de seçilir.
  final bool firstOpen;

  @override
  ConsumerState<GuidePage> createState() => _GuidePageState();
}

class _GuidePageState extends ConsumerState<GuidePage> {
  static const _pages = 4;
  var _page = 0;

  /// Bu cihaz yöneten mi.
  var _controls = true;
  var _feature = 0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _go(int page) {
    setState(() => _page = page);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final (scene, body) = switch (_page) {
      0 => _welcome(l),
      1 => _direction(l, phone),
      2 => _features(l),
      _ => _first(l, phone),
    };
    final last = _page == _pages - 1;
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_page - 1);
      },
      child: Scaffold(
        backgroundColor: c.ground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = box.maxWidth >= 760;
                  final p = wide ? 32.0 : 20.0;
                  final art = HelpArt(scene);
                  final text = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: body,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: EdgeInsets.fromLTRB(p, 12, p - 8, 4),
                        child: _top(l, c, last),
                      ),
                      Expanded(
                        child: Align(
                          alignment: wide
                              ? Alignment.center
                              : Alignment.topCenter,
                          child: SingleChildScrollView(
                            controller: _scroll,
                            padding: EdgeInsets.fromLTRB(p, 8, p, 16),
                            child: AnimatedSwitcher(
                              duration: motionOff(context)
                                  ? Duration.zero
                                  : kMotionShort,
                              child: KeyedSubtree(
                                key: ValueKey(_page),
                                child: wide
                                    ? Row(
                                        children: [
                                          Expanded(flex: 11, child: art),
                                          const SizedBox(width: 36),
                                          Expanded(flex: 10, child: text),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          art,
                                          const SizedBox(height: 20),
                                          text,
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(p, 8, p, 20),
                        child: _buttons(l, wide, last),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _top(RcLocalizations l, RcColors c, bool last) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: kTouchTarget),
    child: Row(
      children: [
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: HelpDots(
              count: _pages,
              at: _page,
              label: l.guidePage(_page + 1, _pages),
            ),
          ),
        ),
        if (widget.firstOpen && _page == 0)
          for (final x in AppLanguage.values)
            if (x != ref.watch(appPrefsProvider.select((p) => p.language)))
              TextButton.icon(
                onPressed: () => ref
                    .read(appPrefsProvider.notifier)
                    .changeQuietly((p) => p.copyWith(language: x)),
                icon: const Icon(Icons.language, size: 18),
                label: Text(x.label),
              ),
        if (!last)
          TextButton(
            onPressed: () => widget.onEnd(GuideEnd.later),
            child: Text(l.guideSkip),
          ),
      ],
    ),
  );

  Widget _buttons(RcLocalizations l, bool wide, bool last) {
    final side = last
        ? SoftButton(
            label: l.guideLater,
            onPressed: () => widget.onEnd(GuideEnd.later),
          )
        : _page > 0
        ? SoftButton(label: l.goBack, onPressed: () => _go(_page - 1))
        : null;
    final main = FilledButton(
      onPressed: last
          ? () =>
                widget.onEnd(_controls ? GuideEnd.addDevice : GuideEnd.showCode)
          : () => _go(_page + 1),
      child: Text(
        last
            ? (_controls ? l.addDevice : l.guideShowCode)
            : _page == 0
            ? l.guideStart
            : l.guideNext,
        textAlign: TextAlign.center,
      ),
    );
    if (wide) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (side != null) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 140),
              child: side,
            ),
            const SizedBox(width: 12),
          ],
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 180),
            child: main,
          ),
        ],
      );
    }
    return Row(
      children: [
        if (side != null) ...[Expanded(child: side), const SizedBox(width: 10)],
        Expanded(flex: 2, child: main),
      ],
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(t, style: Theme.of(context).textTheme.headlineMedium),
    ),
  );

  Widget _lead(String t) => Text(
    t,
    style: Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: RcColors.of(context).muted),
  );

  (HelpScene, List<Widget>) _welcome(RcLocalizations l) => (
    const HelpScene(
      HelpScreen.desk(cursor: Offset(.62, .56)),
      HelpScreen([HDesk(touch: Offset(.62, .56))], centered: true),
      link: HelpLink.dots,
    ),
    [
      const AppMark(size: 72),
      const SizedBox(height: 14),
      _title(l.guideWelcome),
      _lead(l.guideWelcomeBody),
    ],
  );

  (HelpScene, List<Widget>) _direction(RcLocalizations l, bool phone) {
    final pc = phone != _controls; // bilgisayar yöneten mi
    HelpScreen side(bool on, IconData icon) {
      final items = [
        HIcon(icon, size: 44),
        HText(on ? l.guideController : l.guideControlled, center: true),
      ];
      return on ? HelpScreen.filled(items) : HelpScreen(items, centered: true);
    }

    return (
      HelpScene(
        side(pc, Icons.computer),
        side(!pc, Icons.smartphone),
        link: pc ? HelpLink.toRight : HelpLink.toLeft,
      ),
      [
        _title(l.guideDirection),
        _lead(l.guideDirectionBody),
        const SizedBox(height: 14),
        for (final (v, t) in [
          (true, phone ? l.guidePhoneControls : l.guidePcControls),
          (false, phone ? l.guidePhoneControlled : l.guidePcControlled),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Option(
              icon: phone ? Icons.smartphone : Icons.computer,
              text: t,
              selected: v == _controls,
              onTap: () => setState(() => _controls = v),
            ),
          ),
      ],
    );
  }

  (HelpScene, List<Widget>) _features(RcLocalizations l) {
    final f = _guideFeatures(l);
    return (
      f[_feature].scene,
      [
        _title(l.guideFeatures),
        LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final n = (box.maxWidth / (100 * scale)).floor().clamp(1, 3);
            final w = (box.maxWidth - 8 * (n - 1)) / n;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (i, x) in f.indexed)
                  SizedBox(
                    width: w,
                    child: _FeatureTile(
                      icon: x.icon,
                      text: x.title,
                      selected: i == _feature,
                      onTap: () => setState(() => _feature = i),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Semantics(liveRegion: true, child: _lead(f[_feature].body)),
      ],
    );
  }

  (HelpScene, List<Widget>) _first(RcLocalizations l, bool phone) {
    final pc = phone != _controls; // bilgisayar yöneten mi
    final code = [const HQr(size: 58), const HText.big('418 203')];
    return (
      pc
          ? HelpScene(
              HelpScreen([
                HButton(l.addDevice, hit: true),
              ], title: l.devicesTitle),
              HelpScreen(code, title: l.thisDeviceTitle),
            )
          : HelpScene(
              HelpScreen(code, title: l.thisDeviceTitle),
              HelpScreen([HButton(l.scanQr, hit: true)], title: l.devicesTitle),
            ),
      [
        _title(l.guideFirst),
        HelpStepLine(
          number: 1,
          tag: pc ? l.helpOnPhone : l.helpOnPc,
          child: Text(_controls ? l.guideOpenAndShow : l.guidePressShow),
        ),
        HelpStepLine(
          number: 2,
          tag: pc ? l.helpOnPc : l.helpOnPhone,
          child: Text(pc ? l.guideAddOnPc : l.guideAddOnPhone),
        ),
        if (_controls) ...[
          const SizedBox(height: 10),
          _lead(phone ? l.guideInstallPc : l.guideInstallPhone),
        ],
      ],
    );
  }
}

class _Feature {
  const _Feature(this.icon, this.title, this.body, this.scene);
  final IconData icon;
  final String title;
  final String body;
  final HelpScene scene;
}

List<_Feature> _guideFeatures(RcLocalizations l) => [
  _Feature(
    Icons.desktop_windows_outlined,
    l.panelScreenTab,
    l.guideFxScreenBody,
    const HelpScene(
      HelpScreen.desk(cursor: Offset(.66, .6)),
      HelpScreen([HDesk(touch: Offset(.66, .6))], centered: true),
    ),
  ),
  _Feature(
    Icons.folder_outlined,
    l.panelFilesTab,
    l.guideFxFilesBody,
    HelpScene(
      HelpScreen([
        HRow(l.guideArtReport),
        HRow(l.guideArtPhoto, end: l.guideArtArrived, selected: true),
        HRow(l.guideArtNotes),
      ], title: l.panelFilesTab),
      HelpScreen([
        HRow(l.guideArtPhoto, selected: true),
        const HRow('Video.mp4'),
        HRow(l.guideArtNotes),
      ], title: l.panelFilesTab),
      link: HelpLink.toLeft,
    ),
  ),
  _Feature(
    Icons.mouse_outlined,
    l.guideFxMouse,
    l.guideFxMouseBody,
    const HelpScene(
      HelpScreen.desk(cursor: Offset(.6, .5)),
      HelpScreen([HIcon(Icons.touch_app_outlined, size: 64)], centered: true),
      link: HelpLink.toLeft,
    ),
  ),
  _Feature(
    Icons.volume_up_outlined,
    l.guideFxPower,
    l.guideFxPowerBody,
    HelpScene(
      const HelpScreen.desk(
        items: [HIcon(Icons.volume_up, size: 20), HMeter(.6)],
      ),
      HelpScreen([
        const HMeter(.6),
        HRow(l.actionLock),
        HRow(l.actionSleep),
        HRow(l.actionShutdown),
      ], title: l.guideFxPower),
    ),
  ),
  _Feature(
    Icons.notifications_outlined,
    l.sectionNotifications,
    l.guideFxNotesBody,
    HelpScene(
      HelpScreen.desk(
        items: [HText.muted(l.sectionMessages), HText(l.guideArtMessage)],
      ),
      HelpScreen([
        HRow(l.guideArtMessage, icon: Icons.chat_outlined, selected: true),
      ], title: l.sectionNotifications),
      link: HelpLink.toLeft,
    ),
  ),
  _Feature(
    Icons.hourglass_bottom_outlined,
    l.sectionBalance,
    l.guideFxBalanceBody,
    HelpScene(
      HelpScreen.desk(
        items: [HText.muted(l.guideArtLeft), HText.big(l.guideArtMinutes)],
      ),
      HelpScreen([
        HText.big(l.guideArtHours),
        const HMeter(.62),
      ], title: l.guideArtDaily),
    ),
  ),
];

class _Option extends StatelessWidget {
  const _Option({
    required this.icon,
    required this.text,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final ink = selected ? c.onSelected : c.ink;
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: _tapBox(
          c,
          selected: selected,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              children: [
                Icon(icon, color: ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected ? c.accent : c.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.text,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    final ink = selected ? c.onSelected : c.ink;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: _tapBox(
          c,
          selected: selected,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: ink),
                  const SizedBox(height: 6),
                  Text(
                    text,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ink,
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _tapBox(
  RcColors c, {
  required bool selected,
  required VoidCallback onTap,
  required Widget child,
}) => Material(
  color: selected ? c.selected : c.surface,
  clipBehavior: Clip.antiAlias,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
    side: BorderSide(color: selected ? c.accent : c.line, width: 1.5),
  ),
  child: InkWell(onTap: onTap, child: child),
);

/// Kaçıncı sayfada ya da adımda olunduğu.
class HelpDots extends StatelessWidget {
  const HelpDots({
    super.key,
    required this.count,
    required this.at,
    required this.label,
  });
  final int count;
  final int at;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Semantics(
      label: label,
      child: Wrap(
        spacing: 7,
        runSpacing: 4,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: i == at ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == at ? c.accent : c.muted.withValues(alpha: .45),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}

/// Numaralı adım. Üstünde hangi cihazda yapılacağı yazar.
class HelpStepLine extends StatelessWidget {
  const HelpStepLine({
    super.key,
    required this.number,
    required this.tag,
    required this.child,
    this.current = true,
  });
  final int number;
  final String tag;
  final Widget child;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: current ? c.accent : c.raised,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: current ? c.onAccent : c.ink,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tag,
                  style: TextStyle(
                    color: c.onSelected,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                child,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
