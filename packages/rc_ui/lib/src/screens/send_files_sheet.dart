import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/file_share.dart';
import '../state/network_info.dart';
import '../state/open_any_address.dart';
import '../state/photo_backup.dart' show BackupStatus;
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import 'error_text.dart';
import 'send_text_sheet.dart';

/// Paylaş menüsünden gelen dosyaları seçilen bilgisayarın İndirilenler klasörüne gönderir
/// (ADR-0052). Bilgisayara dokunulmadan hiçbir şey gitmez. Gönderimi Android servisi yapar:
/// pencere kapansa da sürer.
class SendFilesSheet extends ConsumerStatefulWidget {
  const SendFilesSheet({
    super.key,
    required this.names,
    required this.share,
    required this.onClose,
  });
  final List<String> names;
  final FileShare share;
  final VoidCallback onClose;

  @override
  ConsumerState<SendFilesSheet> createState() => _SendFilesSheetState();
}

class _SendFilesSheetState extends ConsumerState<SendFilesSheet> {
  List<PairedAgent>? _pcs;
  PairedAgent? _to;
  Object? _error;

  /// Son gönderilen bilgisayar; listenin başındadır.
  String? _last;

  /// Ölçülü ağda onay bekleniyor.
  var _askData = false;
  BackupStatus? _status;
  StreamSubscription<BackupStatus>? _sub;
  Timer? _closing;

  @override
  void initState() {
    super.initState();
    _sub = widget.share.progress.listen((s) {
      setState(() => _status = s);
      if (s.finished && s.error == null && s.failed == 0) {
        _closing = Timer(kSentVisible, widget.onClose);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _closing?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    var pcs = const <PairedAgent>[];
    try {
      pcs = [
        for (final a in await ref.read(pairedAgentStoreProvider).load())
          if (a.platform != 'android') a,
      ];
      final last = await widget.share.last();
      final i = pcs.indexWhere((a) => a.deviceId == last);
      if (i > 0) pcs = [pcs[i], ...pcs.take(i), ...pcs.skip(i + 1)];
      _last = i < 0 ? null : last;
    } catch (_) {
      // depo okunamadı: eşleşme yokmuş gibi uygulamaya yönlendirilir
    }
    if (mounted) setState(() => _pcs = pcs);
  }

  Future<void> _send(PairedAgent to, {bool dataOk = false}) async {
    setState(() {
      _to = to;
      _error = null;
      _status = null;
      _askData = false;
    });
    try {
      if (!dataOk && await ref.read(mobileDataAskProvider)()) {
        if (mounted) setState(() => _askData = true);
        return;
      }
      final (session, _) = await openAnyAddress(
        ref.read(agentGatewayProvider),
        to,
      );
      final List<FsRoot> roots;
      try {
        roots = (await session.fsRoots()).roots;
      } finally {
        await session.close();
      }
      // Bağlanırken kapatıldıysa gönderilmez.
      if (!mounted) return;
      FsRoot? of(FsRootKind k) => roots.where((r) => r.kind == k).firstOrNull;
      final folder =
          of(FsRootKind.downloads) ??
          of(FsRootKind.documents) ??
          of(FsRootKind.desktop);
      if (folder == null) {
        setState(() => _error = const _NoFolder());
        return;
      }
      await widget.share.send(to, folder.path);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String? _failure(RcLocalizations l10n) {
    if (_error case final e?) {
      return e is _NoFolder
          ? l10n.sendFilesNoFolder
          : describeActionError(l10n, e);
    }
    final s = _status;
    if (s == null || !s.finished) return null;
    return switch (s.error) {
      null when s.failed > 0 => l10n.sendFilesPartly(s.done, s.failed),
      null => null,
      'cancelled' => l10n.sendFilesCancelled,
      'unpaired' => l10n.backupUnpaired,
      'forbidden' || 'folder' => l10n.sendFilesNoFolder,
      'no_space' => l10n.backupNoSpace,
      _ => l10n.sendFilesNoConnection,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final pcs = _pcs;
    final to = _to;
    final s = _status;
    Widget line(String s, {Color? color}) => Semantics(
      liveRegion: true,
      child: Text(s, style: TextStyle(color: color)),
    );
    final close = TextButton(onPressed: widget.onClose, child: Text(l10n.back));
    final what = Text(
      widget.names.length == 1
          ? widget.names.single
          : '${l10n.sendFilesCount(widget.names.length)}: ${widget.names.join(', ')}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.muted),
    );
    final List<Widget> body;
    if (widget.names.isEmpty) {
      body = [line(l10n.sendFilesNone), close];
    } else if (pcs == null) {
      body = [const LinearProgressIndicator()];
    } else if (pcs.isEmpty) {
      body = [line(l10n.sendTextNoPc), close];
    } else if (to == null) {
      body = [
        what,
        line(l10n.sendFilesPick),
        for (final a in pcs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.computer),
            title: Text(a.displayName),
            subtitle: a.deviceId == _last && pcs.length > 1
                ? Text(l10n.sendFilesLast)
                : null,
            onTap: () => _send(a),
          ),
        close,
      ];
    } else if (_askData) {
      body = [
        what,
        line(l10n.mobileDataBody),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(
              onPressed: () => _send(to, dataOk: true),
              child: Text(l10n.mobileDataUse),
            ),
            close,
          ],
        ),
      ];
    } else if (_failure(l10n) case final e?) {
      body = [
        what,
        line(e, color: c.danger),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(onPressed: () => _send(to), child: Text(l10n.retry)),
            if (pcs.length > 1)
              TextButton(
                onPressed: () => setState(() {
                  _to = null;
                  _error = null;
                  _status = null;
                }),
                child: Text(l10n.sendTextOther),
              ),
            close,
          ],
        ),
      ];
    } else if (s != null && s.finished) {
      body = [line(l10n.sendFilesDone(to.displayName))];
    } else {
      body = [
        what,
        line(l10n.sendTextSending(to.displayName)),
        if (s != null && s.total > 1)
          Text(l10n.sendFilesProgress(s.done + s.failed, s.total)),
        LinearProgressIndicator(
          value: s == null || s.total == 0
              ? null
              : (s.done + s.failed + s.fraction) / s.total,
        ),
        if (s == null)
          close
        else
          TextButton(
            onPressed: widget.onClose,
            child: Text(l10n.sendFilesBackground),
          ),
      ];
    }
    return SendSheetFrame(onClose: widget.onClose, children: body);
  }
}

class _NoFolder implements Exception {
  const _NoFolder();
}
