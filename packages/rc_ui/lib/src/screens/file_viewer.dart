import 'dart:async';
import 'dart:io';
import 'dart:math' show max;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:video_player/video_player.dart';

import '../gamepad/landscape_scope.dart';
import '../l10n/rc_localizations.dart';
import '../help/help_here.dart';
import '../screen/desktop_shell.dart';
import '../state/open_kind.dart';
import '../state/transfers.dart';
import '../state/view_cache.dart';
import '../theme.dart';
import '../widgets/motion.dart';
import 'error_text.dart';
import 'panel/format.dart';

/// Dokunulan dosyayı önbelleğe indirip açar (ADR-0045): fotoğraf ve video burada, diğerleri
/// cihazın varsayılan uygulamasında. Uygulama açılınca sayfa kapanır. Video inerken oynar
/// (ADR-0103).
class FileViewer extends ConsumerStatefulWidget {
  const FileViewer({
    super.key,
    required this.agent,
    required this.path,
    required this.entry,
    required this.onDownload,
  });
  final PairedAgent agent;
  final String path;
  final FsEntry entry;

  /// Dosyayı İndirilenler'e kaydeder.
  final VoidCallback onDownload;

  @override
  ConsumerState<FileViewer> createState() => _FileViewerState();
}

class _FileViewerState extends ConsumerState<FileViewer> {
  late final _kind = openKindOf(widget.entry.name);
  late final _opener = ref.read(localFileOpenerProvider);
  TransferHandle? _handle;
  int _got = 0;

  /// İnmiş ve burada gösterilen dosya.
  File? _ready;
  String? _error;
  var _canRetry = true;

  /// Asıl fotoğraf inene dek gösterilen küçük hali.
  RemotePreview? _small;

  /// Bundan küçük fotoğraf zaten hemen iner.
  static const _smallFrom = 256 << 10;

  /// İnerken oynatılan video.
  StreamFile? _stream;
  StreamSubscription<void>? _streamSub;

  /// Oynatıcı videoyu açabildi.
  var _playing = false;

  /// Oynatıcı inerken açamadı: bütünü inince yeniden denenir.
  var _whole = false;
  Timer? _drawn;
  Timer? _swap;

  /// Bağlantı kopunca kalınan yer.
  Duration _at = Duration.zero;

  /// Video tam ekranda.
  var _full = false;

  @override
  void initState() {
    super.initState();
    if (_kind != OpenKind.blocked && _opener != null) unawaited(_load());
  }

  @override
  void dispose() {
    _handle?.cancel();
    unawaited(_closeStream());
    super.dispose();
  }

  Future<void> _load() async {
    final e = widget.entry;
    try {
      final cache = _opener!.cache;
      final f = await cache.file(
        widget.agent.deviceId,
        widget.path,
        e.name,
        e.size,
        e.modified,
      );
      if (!mounted) return;
      if (!await cache.hit(f, e.size)) {
        if (_kind == OpenKind.video && await _startStream(cache, f)) return;
        if (_kind == OpenKind.image && e.size > _smallFrom) {
          unawaited(_loadSmall());
        }
        if (!mounted || !await _download(cache, f)) return;
      }
      if (!mounted) return;
      if (_kind == OpenKind.external) {
        await _openExternal(f);
      } else {
        setState(() => _ready = f);
      }
    } on Exception catch (err) {
      _fail(describeActionError(_l10n, err));
    }
  }

  Future<void> _loadSmall() async {
    if (_small != null) return;
    try {
      final p = await ref
          .read(transferGatewayProvider)
          .preview(widget.agent, widget.path);
      if (mounted && p != null && _ready == null) setState(() => _small = p);
    } on RcClientException {
      // asıl fotoğrafın inmesi hatayı gösterir
    }
  }

  Future<bool> _startStream(ViewCache cache, File f) async {
    final gateway = ref.read(transferGatewayProvider);
    final s = await StreamFile.open(
      f,
      widget.entry.size,
      (start, end, etag) =>
          gateway.range(widget.agent, widget.path, start, end, etag: etag),
      sparse: cache.sparse,
    );
    if (s == null) return false;
    if (!mounted) {
      await s.close();
      return true;
    }
    _streamSub = s.changes.listen((_) => _streamChanged());
    setState(() {
      _stream = s;
      _playing = _whole = false;
    });
    _streamChanged(); // dinlemeden önce olan (ajan hemen reddetti)
    return true;
  }

  Future<bool> _closeStream() async {
    final s = _stream;
    _stream = null;
    _drawn?.cancel();
    _drawn = null;
    _swap?.cancel();
    _swap = null;
    unawaited(_streamSub?.cancel());
    return await s?.close() ?? false;
  }

  void _streamChanged() {
    final s = _stream;
    if (s == null) return;
    if (s.fatal != null && !_playing) return unawaited(_streamFailed(_at));
    if (s.complete && !_playing) {
      // Bütünü indi; oynatıcı hâlâ açamadıysa dosyadan denenir.
      if (_whole) return unawaited(_useWhole());
      _swap ??= Timer(const Duration(seconds: 3), () {
        if (!_playing) unawaited(_useWhole());
      });
    }
    // İlerleme saniyede birkaç kez çizilir.
    _drawn ??= Timer(const Duration(milliseconds: 250), () {
      _drawn = null;
      if (mounted) setState(() {});
    });
  }

  Future<void> _useWhole() async {
    final f = _stream?.file;
    final done = await _closeStream();
    if (!mounted || f == null) return;
    done ? setState(() => _ready = f) : unawaited(_downloadWhole(f));
  }

  /// İnerken oynatılamadı. Bağlantı yoksa kalınan yerden yeniden denenir; oynatıcı türü
  /// açamıyorsa bütünü iner ve başka uygulamada açılır.
  Future<void> _streamFailed(Duration at) async {
    final s = _stream;
    if (s == null || !mounted) return;
    _at = at;
    final lost = s.changed ? null : s.fatal ?? s.error;
    if (lost != null) {
      final text = describeActionError(_l10n, lost);
      await _closeStream();
      return _fail(text);
    }
    if (s.complete) return _useWhole();
    if (s.changed || s.unsaved) {
      await _closeStream();
      return _downloadWhole(s.file);
    }
    setState(() {
      _full = _playing = false;
      _whole = true;
    });
  }

  Future<void> _downloadWhole(File f) async {
    if (!mounted) return;
    setState(() {
      _full = false;
      _got = 0;
    });
    try {
      if (!await _download(_opener!.cache, f) || !mounted) return;
      setState(() => _ready = f);
    } on Exception catch (err) {
      if (mounted) _fail(describeActionError(_l10n, err));
    }
  }

  RcLocalizations get _l10n => RcLocalizations.of(context);

  /// Yarım dosya ayrı adla iner; tamamlanınca asıl adını alır. Vazgeçildiyse false.
  Future<bool> _download(ViewCache cache, File f) async {
    // Yarım kalan ajan sürümüyle eşleşmeyebilir: baştan inilir.
    final part = File('${f.path}.${identityHashCode(this)}.part');
    final h = _handle = ref
        .read(transferGatewayProvider)
        .download(widget.agent, widget.path, part);
    final sub = h.progress.listen((p) {
      if (mounted) setState(() => _got = p.transferred);
    });
    var ok = false;
    try {
      ok = (await h.done).completed;
      if (!ok) return false;
      await part.rename(f.path);
      await cache.touch(f);
      return true;
    } finally {
      await sub.cancel();
      _handle = null;
      if (!ok) {
        try {
          await part.delete();
        } on FileSystemException {
          // hiç yazılmamış
        }
      }
    }
  }

  Future<void> _openExternal(File f) async {
    final ok = await _opener!.open(f);
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop();
    _fail(_l10n.viewerNoApp, retry: false);
  }

  /// Burada gösterilemeyen fotoğraf ya da video varsayılan uygulamaya verilir.
  void _cannotShow() {
    final f = _ready;
    if (!mounted || f == null) return;
    setState(() {
      _ready = null;
      _small = null;
      _full = false;
    });
    unawaited(_openExternal(f));
  }

  void _fail(String text, {bool retry = true}) {
    if (!mounted) return;
    setState(() {
      _full = false;
      _error = text;
      _canRetry = retry;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final f = _ready;
    final s = _stream;
    return PopScope(
      // Geri tuşu önce tam ekrandan çıkar.
      canPop: !_full,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _full = false);
      },
      child: Scaffold(
        backgroundColor: _full ? kVideoGround : null,
        appBar: _full
            ? null
            : AppBar(
                title: HelpTitle(widget.entry.name, topic: 'open-media'),
                actions: [
                  IconButton(
                    tooltip: l10n.filesDownload,
                    icon: const Icon(Icons.download_outlined),
                    onPressed: widget.onDownload,
                  ),
                ],
              ),
        body: SafeArea(
          left: !_full,
          top: !_full,
          right: !_full,
          bottom: !_full,
          child: _kind == OpenKind.blocked || _opener == null
              ? _Message(l10n.viewerBlocked)
              : _error != null
              ? _Message(
                  _error!,
                  action: !_canRetry
                      ? null
                      : FilledButton(
                          onPressed: () {
                            setState(() {
                              _error = null;
                              _got = 0;
                            });
                            unawaited(_load());
                          },
                          child: Text(l10n.retry),
                        ),
                )
              : s != null && !_whole
              ? _MediaView(
                  key: ObjectKey(s),
                  s.file,
                  _streamFailed,
                  stream: s,
                  at: _at,
                  note: _streamNote(l10n, s),
                  onReady: () => _playing = true,
                  full: _full,
                  onFull: (v) => setState(() => _full = v),
                  shell: ref.watch(desktopShellProvider),
                )
              : f != null && _kind == OpenKind.image || _small != null
              ? _ImageView(
                  f,
                  _cannotShow,
                  small: _small,
                  progress: _got == 0 || widget.entry.size == 0
                      ? null
                      : (_got / widget.entry.size).clamp(0, 1),
                )
              : f == null
              ? _progress(l10n, s?.bytes ?? _got)
              : _MediaView(
                  f,
                  (_) => _cannotShow(),
                  at: _at,
                  full: _full,
                  onFull: (v) => setState(() => _full = v),
                  shell: ref.watch(desktopShellProvider),
                ),
        ),
      ),
    );
  }

  String? _streamNote(RcLocalizations l10n, StreamFile s) => s.unsaved
      ? l10n.viewerUnsaved
      : s.complete
      ? null
      : l10n.viewerStreaming(
          l10n.usedOfTotal(formatBytes(s.bytes), formatBytes(s.size)),
        );

  Widget _progress(RcLocalizations l10n, int got) {
    final size = widget.entry.size;
    return _Message(
      '${l10n.viewerLoading}\n'
      '${l10n.usedOfTotal(formatBytes(got), formatBytes(size))}',
      action: Column(
        children: [
          SizedBox(
            width: 240,
            child: LinearProgressIndicator(
              value: got == 0 || size == 0 ? null : (got / size).clamp(0, 1),
            ),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (action case final a?) ...[const SizedBox(height: 16), a],
        ],
      ),
    ),
  );
}

/// Fotoğraf; asıl dosya inene dek [small] görünür. Yakınlaştırma geçişte bozulmaz.
class _ImageView extends StatelessWidget {
  const _ImageView(this.file, this.onFailed, {this.small, this.progress});

  /// null: hâlâ iniyor.
  final File? file;
  final VoidCallback onFailed;
  final RemotePreview? small;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final p = small;
    // Küçük hali de asıl fotoğrafın yerini kaplar.
    final width = p?.width.toDouble(), height = p?.height.toDouble();
    final f = file;
    return Stack(
      fit: StackFit.expand,
      children: [
        InteractiveViewer(
          maxScale: 8,
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (p != null)
                  Image.memory(
                    p.jpeg,
                    width: width,
                    height: height,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                if (f != null)
                  Image.file(
                    f,
                    width: width,
                    height: height,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) {
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => onFailed(),
                      );
                      return const SizedBox.shrink();
                    },
                  ),
              ],
            ),
          ),
        ),
        if (f == null)
          Align(
            alignment: Alignment.bottomCenter,
            child: LinearProgressIndicator(value: progress),
          ),
      ],
    );
  }
}

/// Önbellekteki ya da inmekte olan videoyu oynatır.
class _MediaView extends StatefulWidget {
  const _MediaView(
    this.file,
    this.onFailed, {
    super.key,
    required this.full,
    required this.onFull,
    this.shell,
    this.stream,
    this.at = Duration.zero,
    this.note,
    this.onReady,
  });
  final File file;

  /// Oynatılamadı; kalınan yerle çağrılır.
  final void Function(Duration at) onFailed;

  /// Dolu ise [file] hâlâ iniyordur, buradan okunur.
  final StreamFile? stream;

  /// Başlanacak yer.
  final Duration at;

  /// İnme durumu.
  final String? note;
  final VoidCallback? onReady;
  final bool full;
  final ValueChanged<bool> onFull;

  /// Bilgisayarda pencereyi tam ekran yapar.
  final DesktopShell? shell;

  @override
  State<_MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<_MediaView> {
  static const _hideAfter = Duration(seconds: 3);
  VideoPlayerController? _player;
  var _ready = false;
  final _focus = FocusNode(debugLabel: 'video');

  /// Tam ekranda düğmeler görünüyor.
  var _shown = true;
  Timer? _hide;

  @override
  void didUpdateWidget(_MediaView old) {
    super.didUpdateWidget(old);
    if (old.full == widget.full) return;
    unawaited(widget.shell?.setFullscreen(widget.full));
    _shown = true;
    _focus.requestFocus();
    _hideLater();
  }

  /// Düğmeler birkaç saniye sonra kaybolur; ekran okuyucu açıksa kalır.
  void _hideLater() {
    _hide?.cancel();
    if (!widget.full || MediaQuery.accessibleNavigationOf(context)) return;
    _hide = Timer(_hideAfter, () => _show(false));
  }

  void _show(bool v) {
    if (!mounted) return;
    if (v != _shown) setState(() => _shown = v);
    if (v) {
      _hideLater();
    } else {
      _hide?.cancel();
      _focus.requestFocus(); // gizli düğme tuşla basılmasın
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    switch (e.logicalKey) {
      case LogicalKeyboardKey.keyF:
        widget.onFull(!widget.full);
      case LogicalKeyboardKey.escape when widget.full:
        widget.onFull(false);
      default:
        if (widget.full) _show(true);
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final s = widget.stream;
      final p = _player = s == null
          ? VideoPlayerController.file(widget.file)
          : VideoPlayerController.networkUrl(s.url);
      await p.initialize();
      if (!mounted) return;
      widget.onReady?.call();
      _last = widget.at;
      if (_last > Duration.zero) await p.seekTo(_last);
      if (!mounted) return;
      p.addListener(_changed);
      setState(() => _ready = true);
      await p.play();
    } on Exception {
      if (mounted) widget.onFailed(widget.at);
    }
  }

  /// Hata gelince konum sıfırlanır; kalınan yer için saklanır.
  var _last = Duration.zero;

  void _changed() {
    final v = _player!.value;
    if (v.hasError) {
      _player!.removeListener(_changed);
      return widget.onFailed(_last);
    }
    _last = v.position;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _hide?.cancel();
    _focus.dispose();
    if (widget.full) unawaited(widget.shell?.setFullscreen(false));
    _player?.removeListener(_changed);
    unawaited(_player?.dispose() ?? Future.value());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _player;
    if (!_ready || p == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            const CircularProgressIndicator(),
            if (widget.note case final n?) Text(n, textAlign: TextAlign.center),
          ],
        ),
      );
    }
    final v = p.value;
    final full = widget.full;
    final video = Center(
      child: AspectRatio(
        aspectRatio: v.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            VideoPlayer(p),
            if (widget.stream != null && v.isBuffering)
              const Center(child: CircularProgressIndicator()),
          ],
        ),
      ),
    );
    final controls = MediaControls(
      position: v.position,
      duration: v.duration,
      playing: v.isPlaying,
      onToggle: () => v.isPlaying ? p.pause() : p.play(),
      onSeek: p.seekTo,
      parts: widget.stream?.parts,
      note: widget.note,
      full: full,
      onFull: v.size.isEmpty ? null : () => widget.onFull(!full),
    );
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (full)
            LandscapeScope(
              portrait: v.aspectRatio < 1,
              child: const SizedBox.shrink(),
            ),
          Column(
            children: [
              Expanded(
                child: MouseRegion(
                  cursor: full && !_shown
                      ? SystemMouseCursors.none
                      : MouseCursor.defer,
                  onHover: full ? (_) => _show(true) : null,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: full ? () => _show(!_shown) : null,
                    onDoubleTap: widget.shell == null || v.size.isEmpty
                        ? null
                        : () => widget.onFull(!full),
                    child: video,
                  ),
                ),
              ),
              if (!full) controls,
            ],
          ),
          if (full)
            Align(
              alignment: Alignment.bottomCenter,
              child: IgnorePointer(
                ignoring: !_shown,
                child: ExcludeFocus(
                  excluding: !_shown,
                  child: AnimatedOpacity(
                    opacity: _shown ? 1 : 0,
                    duration: motionOff(context) ? Duration.zero : kMotionShort,
                    child: Listener(
                      onPointerDown: (_) => _hide?.cancel(),
                      onPointerUp: (_) => _hideLater(),
                      onPointerCancel: (_) => _hideLater(),
                      child: MouseRegion(
                        onHover: (_) => _hideLater(),
                        child: Theme(
                          data: buildRcTheme(Brightness.dark),
                          child: Material(
                            color: kVideoShade,
                            child: SafeArea(
                              top: false,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: controls,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Oynat/duraklat, konum, süre ve tam ekran.
class MediaControls extends StatefulWidget {
  const MediaControls({
    super.key,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onToggle,
    required this.onSeek,
    this.full = false,
    this.onFull,
    this.parts,
    this.note,
  });
  final Duration position;
  final Duration duration;
  final bool playing;
  final VoidCallback onToggle;
  final void Function(Duration) onSeek;
  final bool full;

  /// null: tam ekran düğmesi yok.
  final VoidCallback? onFull;

  /// İnen yerler (0–1); null: dosyanın bütünü burada.
  final List<(double, double)>? parts;

  /// İnme durumu.
  final String? note;

  @override
  State<MediaControls> createState() => _MediaControlsState();
}

class _MediaControlsState extends State<MediaControls> {
  /// Sürüklenen konum (ms); bırakınca oraya gidilir.
  double? _drag;

  static String time(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final m = two(d.inMinutes.remainder(60)),
        s = two(d.inSeconds.remainder(60));
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final length = widget.duration.inMilliseconds.toDouble();
    final at = (_drag ?? widget.position.inMilliseconds.toDouble()).clamp(
      0.0,
      length,
    );
    final slider = Slider(
      value: at,
      max: length <= 0 ? 1 : length,
      semanticFormatterCallback: (v) => time(Duration(milliseconds: v.round())),
      onChanged: length <= 0 ? null : (v) => setState(() => _drag = v),
      onChangeEnd: (v) {
        setState(() => _drag = null);
        widget.onSeek(Duration(milliseconds: v.round()));
      },
    );
    final row = Padding(
      padding: EdgeInsets.fromLTRB(8, 0, widget.onFull == null ? 16 : 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: widget.playing ? l10n.viewerPause : l10n.viewerPlay,
            icon: Icon(widget.playing ? Icons.pause : Icons.play_arrow),
            onPressed: widget.onToggle,
          ),
          Text(time(Duration(milliseconds: at.round()))),
          Expanded(
            child: switch (widget.parts) {
              null => slider,
              final parts => SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackShape: _PartsTrack(
                    parts,
                    Theme.of(context).colorScheme.primary
                        .withValues(alpha: .45),
                  ),
                ),
                child: slider,
              ),
            },
          ),
          Text(time(widget.duration)),
          if (widget.onFull case final toggle?)
            IconButton(
              tooltip: widget.full
                  ? l10n.screenExitFullscreen
                  : l10n.screenFullscreen,
              icon: Icon(
                widget.full ? Icons.fullscreen_exit : Icons.fullscreen,
              ),
              onPressed: toggle,
            ),
        ],
      ),
    );
    if (widget.note == null) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            widget.note!,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// İnen yerleri de gösteren kaydırma çubuğu.
class _PartsTrack extends RoundedRectSliderTrackShape {
  const _PartsTrack(this.parts, this.color);
  final List<(double, double)> parts;
  final Color color;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    final r = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final paint = Paint()..color = color;
    for (final (a, b) in parts) {
      // Oynatılan kısım zaten doludur.
      final from = max(r.left + a * r.width, thumbCenter.dx);
      final to = r.left + b * r.width;
      if (to - from < 1) continue;
      context.canvas.drawRRect(
        RRect.fromLTRBR(from, r.top, to, r.bottom, const Radius.circular(2)),
        paint,
      );
    }
  }
}
