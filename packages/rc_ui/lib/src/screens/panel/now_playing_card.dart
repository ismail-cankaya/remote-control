import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/last_value.dart';
import '../../state/now_playing.dart';
import '../../state/panel_providers.dart';
import 'panel_common.dart';

/// Gösterilecek medya; bilgisayar bildirmiyorsa ya da hiçbir şey çalmıyorsa null.
NowPlaying? watchNowPlaying(WidgetRef ref, String deviceId, Capabilities? c) {
  if (c?.of(Cap.mediaNowPlaying) != CapabilityState.available) return null;
  final m = ref.watch(nowPlayingProvider(deviceId));
  // Okunamıyorsa eski parça değil, bugünkü düğmeler görünür.
  if (m.hasError) return null;
  final v = watchLast(ref, nowPlayingProvider(deviceId));
  return v != null && v.active ? v : null;
}

/// `61 sn` → `1:01`, bir saatten uzunsa `1:01:01`.
String formatTrackTime(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final s = two(d.inSeconds % 60);
  return d.inHours > 0
      ? '${d.inHours}:${two(d.inMinutes % 60)}:$s'
      : '${d.inMinutes}:$s';
}

/// Çalan parça: kapak, ad, sanatçı, düğmeler ve sarma (ADR-0059).
class NowPlayingCard extends ConsumerStatefulWidget {
  const NowPlayingCard({
    super.key,
    required this.deviceId,
    required this.media,
  });
  final String deviceId;
  final NowPlaying media;

  @override
  ConsumerState<NowPlayingCard> createState() => _NowPlayingCardState();
}

class _NowPlayingCardState extends ConsumerState<NowPlayingCard> {
  /// Oynatıcılar yeni konumu birkaç saniye geç, duraklatılmışken ise ancak yeniden oynatılınca
  /// bildirir; o sırada çubuk geri sıçramaz.
  static const _seekHold = 4;

  late Duration _position = widget.media.position;
  double? _drag;
  int _hold = 0;

  /// Sarmadan önce bildirilen konum: aynısı geldikçe oynatıcı henüz bildirmemiştir.
  Duration? _beforeSeek;
  Timer? _tick;
  Timer? _reload;

  NowPlaying get _media => widget.media;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_media.status != MediaStatus.playing || !mounted) return;
      setState(
        () => _position = _clamp(_position + const Duration(seconds: 1)),
      );
    });
  }

  @override
  void didUpdateWidget(NowPlayingCard old) {
    super.didUpdateWidget(old);
    if (identical(old.media, _media)) return;
    if (!old.media.sameTrack(_media)) {
      _hold = 0;
      _drag = null;
    }
    // Sarma sürüklerken kapandıysa bırakma olayı gelmez.
    if (!_media.controls.seek || _media.duration == Duration.zero) _drag = null;
    final late = (_media.position - _position).abs();
    if (_hold > 0 && late > const Duration(seconds: 3)) {
      final unreported =
          _media.status != MediaStatus.playing &&
          _media.position == _beforeSeek;
      if (!unreported) _hold--;
      return;
    }
    _hold = 0;
    _position = _media.position;
  }

  @override
  void dispose() {
    _tick?.cancel();
    _reload?.cancel();
    super.dispose();
  }

  Duration _clamp(Duration d) =>
      _media.duration > Duration.zero && d > _media.duration
      ? _media.duration
      : d;

  Future<void> _act(MediaAction a, {Duration? position}) async {
    final session = ref
        .read(agentSessionProvider(widget.deviceId))
        .requireValue;
    final ok = await runAction(
      context,
      () => session.controlMedia(a, position: position),
    );
    if (!mounted) return;
    if (!ok) {
      if (a == MediaAction.seek) {
        setState(() {
          _hold = 0;
          _position = _media.position;
        });
      }
      return;
    }
    // Oynatıcı yeni durumu hemen bildirmez; bir sonraki yoklamayı da beklemeyelim.
    _reload?.cancel();
    _reload = Timer(const Duration(milliseconds: 400), () {
      if (mounted) ref.invalidate(nowPlayingProvider(widget.deviceId));
    });
  }

  void _seek(double ms) {
    final to = Duration(milliseconds: ms.round());
    setState(() {
      _drag = null;
      _position = to;
      _hold = _seekHold;
      _beforeSeek = _media.position;
    });
    _act(MediaAction.seek, position: to);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final theme = Theme.of(context);
    final c = _media.controls;
    final playing = _media.status == MediaStatus.playing;
    final total = _media.duration.inMilliseconds.toDouble();
    final at = (_drag ?? _position.inMilliseconds.toDouble()).clamp(0.0, total);
    final sub = [
      _media.artist,
      _media.album,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Art(deviceId: widget.deviceId, art: _media.art),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _media.title.isEmpty ? l10n.mediaUntitled : _media.title,
                      style: theme.textTheme.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (sub.isNotEmpty)
                      Text(
                        sub,
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (total > 0) ...[
            Slider(
              value: at,
              max: total,
              semanticFormatterCallback: (v) =>
                  formatTrackTime(Duration(milliseconds: v.round())),
              onChanged: c.seek ? (v) => setState(() => _drag = v) : null,
              onChangeEnd: c.seek ? _seek : null,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatTrackTime(Duration(milliseconds: at.round())),
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  formatTrackTime(_media.duration),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: l10n.mediaPrevious,
                icon: const Icon(Icons.skip_previous),
                onPressed: c.previous ? () => _act(MediaAction.previous) : null,
              ),
              IconButton(
                tooltip: playing ? l10n.mediaPause : l10n.mediaPlay,
                iconSize: 32,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: playing
                    ? (c.pause ? () => _act(MediaAction.pause) : null)
                    : (c.play ? () => _act(MediaAction.play) : null),
              ),
              IconButton(
                tooltip: l10n.mediaNext,
                icon: const Icon(Icons.skip_next),
                onPressed: c.next ? () => _act(MediaAction.next) : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Art extends ConsumerWidget {
  const _Art({required this.deviceId, required this.art});
  final String deviceId;
  final String? art;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final id = art;
    final bytes = id == null
        ? null
        : ref.watch(mediaArtProvider((deviceId: deviceId, art: id))).value;
    final icon = Icon(Icons.music_note, color: scheme.onSurfaceVariant);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 56,
        height: 56,
        color: scheme.surfaceContainerHighest,
        child: bytes == null
            ? icon
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                cacheWidth: 168,
                gaplessPlayback: true,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => icon,
              ),
      ),
    );
  }
}
