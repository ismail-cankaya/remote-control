import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:video_player/video_player.dart';

import '../l10n/rc_localizations.dart';
import '../state/open_kind.dart';
import '../state/transfers.dart';
import '../state/view_cache.dart';
import 'error_text.dart';
import 'panel/format.dart';

/// Dokunulan dosyayı önbelleğe indirip açar (ADR-0045): fotoğraf ve video burada, diğerleri
/// cihazın varsayılan uygulamasında. Uygulama açılınca sayfa kapanır.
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

  @override
  void initState() {
    super.initState();
    if (_kind != OpenKind.blocked && _opener != null) unawaited(_load());
  }

  @override
  void dispose() {
    _handle?.cancel();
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
      if (!await cache.hit(f, e.size) && !await _download(cache, f)) return;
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
    setState(() => _ready = null);
    unawaited(_openExternal(f));
  }

  void _fail(String text, {bool retry = true}) {
    if (!mounted) return;
    setState(() {
      _error = text;
      _canRetry = retry;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = _l10n;
    final f = _ready;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.entry.name, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: l10n.filesDownload,
            icon: const Icon(Icons.download_outlined),
            onPressed: widget.onDownload,
          ),
        ],
      ),
      body: SafeArea(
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
            : f == null
            ? _progress(l10n)
            : _kind == OpenKind.image
            ? _ImageView(f, _cannotShow)
            : _MediaView(f, _cannotShow),
      ),
    );
  }

  Widget _progress(RcLocalizations l10n) {
    final size = widget.entry.size;
    return _Message(
      '${l10n.viewerLoading}\n'
      '${l10n.usedOfTotal(formatBytes(_got), formatBytes(size))}',
      action: Column(
        children: [
          SizedBox(
            width: 240,
            child: LinearProgressIndicator(
              value: _got == 0 || size == 0 ? null : (_got / size).clamp(0, 1),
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

class _ImageView extends StatelessWidget {
  const _ImageView(this.file, this.onFailed);
  final File file;
  final VoidCallback onFailed;

  @override
  Widget build(BuildContext context) => InteractiveViewer(
    maxScale: 8,
    child: Center(
      child: Image.file(
        file,
        errorBuilder: (_, _, _) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onFailed());
          return const SizedBox.shrink();
        },
      ),
    ),
  );
}

/// Önbellekteki videoyu oynatır.
class _MediaView extends StatefulWidget {
  const _MediaView(this.file, this.onFailed);
  final File file;
  final VoidCallback onFailed;

  @override
  State<_MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends State<_MediaView> {
  VideoPlayerController? _player;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final p = _player = VideoPlayerController.file(widget.file);
      await p.initialize();
      if (!mounted) return;
      p.addListener(_changed);
      setState(() => _ready = true);
      await p.play();
    } on Exception {
      widget.onFailed();
    }
  }

  void _changed() {
    if (_player!.value.hasError) return widget.onFailed();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _player?.removeListener(_changed);
    unawaited(_player?.dispose() ?? Future.value());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _player;
    if (!_ready || p == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final v = p.value;
    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: v.aspectRatio,
              child: VideoPlayer(p),
            ),
          ),
        ),
        MediaControls(
          position: v.position,
          duration: v.duration,
          playing: v.isPlaying,
          onToggle: () => v.isPlaying ? p.pause() : p.play(),
          onSeek: p.seekTo,
        ),
      ],
    );
  }
}

/// Oynat/duraklat, konum ve süre.
class MediaControls extends StatefulWidget {
  const MediaControls({
    super.key,
    required this.position,
    required this.duration,
    required this.playing,
    required this.onToggle,
    required this.onSeek,
  });
  final Duration position;
  final Duration duration;
  final bool playing;
  final VoidCallback onToggle;
  final void Function(Duration) onSeek;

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
    final max = widget.duration.inMilliseconds.toDouble();
    final at = (_drag ?? widget.position.inMilliseconds.toDouble()).clamp(
      0.0,
      max,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: widget.playing ? l10n.viewerPause : l10n.viewerPlay,
            icon: Icon(widget.playing ? Icons.pause : Icons.play_arrow),
            onPressed: widget.onToggle,
          ),
          Text(time(Duration(milliseconds: at.round()))),
          Expanded(
            child: Slider(
              value: at,
              max: max <= 0 ? 1 : max,
              semanticFormatterCallback: (v) =>
                  time(Duration(milliseconds: v.round())),
              onChanged: max <= 0 ? null : (v) => setState(() => _drag = v),
              onChangeEnd: (v) {
                setState(() => _drag = null);
                widget.onSeek(Duration(milliseconds: v.round()));
              },
            ),
          ),
          Text(time(widget.duration)),
        ],
      ),
    );
  }
}
