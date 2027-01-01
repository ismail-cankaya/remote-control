import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../guide/first_device.dart';
import '../guide/first_open.dart';
import '../guide/guide_page.dart';
import '../l10n/rc_localizations.dart';
import '../nav/nav_state.dart';
import '../screen/desktop_shell.dart';
import '../screens/settings/about_settings.dart';
import '../state/app_prefs.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/motion.dart';
import '../widgets/page_frame.dart';
import '../widgets/settings_group.dart';
import '../widgets/side_item.dart';
import 'library.dart';
import 'scene.dart';
import 'topic.dart';

/// Yardımı açar; [topic] verilirse o anlatımla.
Future<void> openHelp(BuildContext context, {String? topic}) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(builder: (_) => HelpPage(topic: topic)));

/// Yardım (ADR-0118): arama, başlıklar ve resimli anlatımlar. Dar ekranda sayfa sayfa, geniş
/// ekranda liste solda, anlatım sağda.
class HelpPage extends ConsumerStatefulWidget {
  const HelpPage({super.key, this.topic});
  final String? topic;

  @override
  ConsumerState<HelpPage> createState() => _HelpPageState();
}

/// Açık yer: ana sayfa (ikisi de null), başlık ya da konu.
typedef _Place = ({HelpCategory? category, String? topic});

class _HelpPageState extends ConsumerState<HelpPage> {
  static const _home = (category: null, topic: null);
  final _search = TextEditingController();
  late final _trail = <_Place>[
    _home,
    if (widget.topic case final t?) (category: null, topic: t),
  ];

  HelpLibrary? _library;
  String? _language;

  /// Geniş düzende listede seçili konu ve en son kaydırılan konu.
  final _selected = GlobalKey();
  HelpTopic? _shown;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(_Place p) => setState(() => _trail.add(p));

  /// Seçili konuyu listede görünür kılar; yeni açılan başlık konularıyla birlikte üste gelir.
  void _reveal(HelpTopic topic, bool sameCategory) {
    if (identical(topic, _shown)) return;
    _shown = topic;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _selected.currentContext;
      if (at == null || !at.mounted) return;
      if (!sameCategory) {
        unawaited(Scrollable.ensureVisible(at, alignment: .12));
        return;
      }
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        unawaited(Scrollable.ensureVisible(at, alignmentPolicy: edge));
      }
    });
  }

  void _back() {
    if (_trail.length > 1) {
      setState(_trail.removeLast);
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = RcLocalizations.of(context);
    if (_language != l.localeName) {
      _library = HelpLibrary(l);
      _language = l.localeName;
    }
    final lib = _library!;
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 900;
        final back = SquareButton(
          icon: Icons.arrow_back,
          tooltip: l.goBack,
          onPressed: _back,
        );
        return PopScope(
          canPop: _trail.length == 1,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _back();
          },
          child: Scaffold(
            body: wide ? _wide(l, lib, back) : _narrow(l, lib, back),
          ),
        );
      },
    );
  }

  Widget _narrow(RcLocalizations l, HelpLibrary lib, Widget back) {
    final at = _trail.last;
    final topic = at.topic == null ? null : lib.byId(at.topic!);
    final category = at.category;
    final p = pagePadding(context);
    return PageFrame(
      title:
          topic?.title ??
          (category == null ? l.aboutHelp : helpCategoryLabel(l, category)),
      leading: back,
      child: topic != null
          ? _article(l, lib, topic, EdgeInsets.fromLTRB(p, 0, p, 24))
          : ListView(
              key: ValueKey(at),
              padding: EdgeInsets.fromLTRB(p, 0, p, 24),
              children: category == null
                  ? [
                      _field(l),
                      const SizedBox(height: 16),
                      ..._results(l, lib) ??
                          [
                            SettingsGroup(
                              children: [
                                for (final MapEntry(:key, :value)
                                    in lib.topics.entries)
                                  NavRow(
                                    icon: helpCategoryIcon(key),
                                    title: helpCategoryLabel(l, key),
                                    value: '${value.length}',
                                    onTap: () =>
                                        _open((category: key, topic: null)),
                                  ),
                              ],
                            ),
                            const HelpFooter(),
                          ],
                    ]
                  : [_rows(lib.topics[category] ?? const [])],
            ),
    );
  }

  Widget _wide(RcLocalizations l, HelpLibrary lib, Widget back) {
    final topic =
        lib.byId(_trail.last.topic ?? '') ??
        lib.topics[_trail.last.category]?.firstOrNull ??
        lib.all.first;
    final open = lib.topics.entries
        .firstWhere((e) => e.value.contains(topic))
        .key;
    final searching = _search.text.trim().isNotEmpty;
    if (!searching) {
      _reveal(topic, lib.topics[open]!.contains(_shown));
    }
    return PageFrame(
      title: l.aboutHelp,
      leading: back,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            // Büyük yazıda satırlardaki düğmeler de sığsın.
            width: MediaQuery.textScalerOf(context).scale(340).clamp(340, 460),
            // Tembel liste değil: başka sayfadan gelinen konuya da kaydırılabilmeli.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 4, 12, 12),
                  child: _field(l),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 0, 12, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (searching)
                          ..._results(l, lib)!
                        else ...[
                          for (final MapEntry(:key, :value)
                              in lib.topics.entries) ...[
                            SideItem(
                              icon: helpCategoryIcon(key),
                              label: helpCategoryLabel(l, key),
                              selected: false,
                              onTap: () => _open((category: key, topic: null)),
                            ),
                            if (key == open)
                              for (final t in value)
                                _TopicItem(
                                  key: t == topic ? _selected : null,
                                  title: t.title,
                                  selected: t == topic,
                                  onTap: () =>
                                      _open((category: null, topic: t.id)),
                                ),
                          ],
                          const SizedBox(height: 16),
                          const HelpFooter(),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 28, 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      topic.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                Expanded(
                  child: _article(
                    l,
                    lib,
                    topic,
                    const EdgeInsets.fromLTRB(20, 0, 28, 24),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(RcLocalizations l) => TextField(
    key: const Key('helpSearch'),
    controller: _search,
    onChanged: (_) => setState(() {}),
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      hintText: l.helpSearchHint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: l.helpSearchClear,
              icon: const Icon(Icons.close),
              onPressed: () => setState(_search.clear),
            ),
    ),
  );

  /// Aranan konular; arama boşsa null.
  List<Widget>? _results(RcLocalizations l, HelpLibrary lib) {
    final q = _search.text.trim();
    if (q.isEmpty) return null;
    final found = lib.search(l, q);
    return [
      if (found.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Semantics(
            liveRegion: true,
            child: Text(
              l.helpSearchNone(q),
              style: TextStyle(color: RcColors.of(context).muted),
            ),
          ),
        )
      else
        _rows(found),
    ];
  }

  Widget _rows(Iterable<HelpTopic> topics) => SettingsGroup(
    children: [
      for (final t in topics)
        NavRow(
          title: t.title,
          onTap: () => _open((category: null, topic: t.id)),
        ),
    ],
  );

  Widget _article(
    RcLocalizations l,
    HelpLibrary lib,
    HelpTopic topic,
    EdgeInsets padding,
  ) {
    final related = [for (final id in topic.related) ?lib.byId(id)];
    final phone = ref.watch(clientDescriptionProvider).platform == 'android';
    final go = topic.go;
    final here = phone ? HelpAt.phone : HelpAt.pc;
    return ListView(
      key: ValueKey(topic.id),
      padding: padding,
      children: [
        Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HelpArticle(topic),
                if (go != null && (go.only == null || go.only == here))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: FilledButton(
                      onPressed: () => _go(go),
                      child: Text(switch (go.guide) {
                        GuideEnd.addDevice => l.addDevice,
                        GuideEnd.showCode => l.guideShowCode,
                        _ => l.helpGo,
                      }, textAlign: TextAlign.center),
                    ),
                  ),
                if (related.isNotEmpty) ...[
                  GroupTitle(l.helpRelated),
                  _rows(related),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _go(HelpGo go) {
    if (go.guide case final g?) {
      // Sayfaları kapatıp işi yapan `FirstOpen`'dır.
      ref.read(guideRequestProvider.notifier).ask(g);
      return;
    }
    final nav = ref.read(navProvider.notifier);
    if (go.settings case final s?) {
      nav.openSettings(s);
    } else if (go.section case final s?) {
      final want = go.onPhone ? 'android' : 'windows';
      final agents = [
        for (final a in ref.read(pairedAgentsProvider).value ?? const [])
          if (a.platform == null || a.platform == want) a,
      ];
      final ids = [
        ref.read(navProvider).deviceId,
        ref.read(appPrefsProvider).lastDeviceId,
      ];
      final to =
          [
            for (final id in ids)
              for (final a in agents)
                if (a.deviceId == id) a,
          ].firstOrNull ??
          agents.firstOrNull;
      if (to == null) {
        nav.closeDevice();
      } else {
        nav.openDevice(to.deviceId, section: s);
      }
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// Yardımın altındaki satırlar: rehber ve sorun kaydı.
class HelpFooter extends ConsumerWidget {
  const HelpFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsGroup(
    children: [
      const GuideAgainRow(),
      if (ref.watch(desktopShellProvider) != null)
        LogExportRow(title: RcLocalizations.of(context).helpReport),
    ],
  );
}

/// Geniş yerleşimde başlığın altındaki konu adı.
class _TopicItem extends StatelessWidget {
  const _TopicItem({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? c.selected : c.ground,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(42, 8, 10, 8),
              child: Text(
                title,
                style: TextStyle(
                  color: selected ? c.onSelected : c.ink,
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bir konu: adım adım ilerleyen resim, altında aynı adımların yazısı.
class HelpArticle extends StatefulWidget {
  HelpArticle(this.topic) : super(key: ValueKey(topic.id));
  final HelpTopic topic;

  @override
  State<HelpArticle> createState() => _HelpArticleState();
}

class _HelpArticleState extends State<HelpArticle> {
  var _at = 0;
  Timer? _timer;

  List<HelpStep> get _steps => widget.topic.steps;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _play() {
    if (_timer != null) {
      setState(_stop);
      return;
    }
    setState(() {
      if (_at == _steps.length - 1) _at = 0;
      _wait();
    });
  }

  /// Uzun yazılı adım biraz daha durur.
  void _wait() {
    final ms = (1200 + _steps[_at].text.length * 35).clamp(2600, 6000);
    _timer = Timer(Duration(milliseconds: ms), () {
      setState(() {
        _at++;
        _at < _steps.length - 1 ? _wait() : _stop();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final t = widget.topic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(t.intro, style: TextStyle(color: c.muted)),
        ),
        AnimatedSwitcher(
          duration: motionOff(context) ? Duration.zero : kMotionShort,
          child: HelpArt(_steps[_at].scene, key: ValueKey(_at)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: HelpDots(
                count: _steps.length,
                at: _at,
                label: l.helpStep(_at + 1, _steps.length),
              ),
            ),
            if (_steps.length > 1)
              SoftButton(
                icon: _timer == null ? Icons.play_arrow : Icons.pause,
                label: _timer == null ? l.helpPlay : l.helpPause,
                onPressed: _play,
              ),
          ],
        ),
        const SizedBox(height: 8),
        SettingsGroup(
          children: [
            for (final (i, s) in _steps.indexed)
              MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: i == _at,
                  child: InkWell(
                    onTap: () => setState(() {
                      _stop();
                      _at = i;
                    }),
                    child: Ink(
                      color: i == _at ? c.selected : null,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: HelpStepLine(
                        number: i + 1,
                        current: i == _at,
                        tag:
                            s.tag ??
                            switch (s.at) {
                              HelpAt.pc => l.helpOnPc,
                              HelpAt.phone => l.helpOnPhone,
                              HelpAt.both => l.helpOnBoth,
                            },
                        child: HelpRich(s.text),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (t.note case final n?)
          Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.selected,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 20, color: c.onSelected),
                const SizedBox(width: 10),
                Expanded(child: HelpRich(n, color: c.onSelected)),
              ],
            ),
          ),
      ],
    );
  }
}

/// `**…**` ve `{{…}}` arasını kalın yazar.
class HelpRich extends StatelessWidget {
  const HelpRich(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  static final mark = RegExp(r'\*\*(.+?)\*\*|\{\{(.+?)\}\}');

  @override
  Widget build(BuildContext context) {
    final spans = <TextSpan>[];
    var from = 0;
    for (final m in mark.allMatches(text)) {
      spans
        ..add(TextSpan(text: text.substring(from, m.start)))
        ..add(
          TextSpan(
            text: m[1] ?? m[2],
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      from = m.end;
    }
    spans.add(TextSpan(text: text.substring(from)));
    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(color: color),
    );
  }
}
