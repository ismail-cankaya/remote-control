import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../state/open_any_address.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../theme.dart' show kBoxRadius;
import 'error_text.dart';

/// Gönderildi iletisinin ekranda kalma süresi.
const kSentVisible = Duration(milliseconds: 1500);

/// Android'in metin seçme ve paylaşma menüsündeki "Bilgisayara gönder" (ADR-0043 §9): başka
/// uygulamanın üstünde açılır, metni seçilen PC'nin panosuna yazar ve [onClose] ile kapanır.
/// Ana uygulamadan ayrı bir Flutter motorunda çalışabilir; bu yüzden eşleşme deposunu yalnız
/// okur. Metni göstermez.
class SendTextSheet extends ConsumerStatefulWidget {
  const SendTextSheet({super.key, required this.text, required this.onClose});
  final String text;
  final VoidCallback onClose;

  @override
  ConsumerState<SendTextSheet> createState() => _SendTextSheetState();
}

class _SendTextSheetState extends ConsumerState<SendTextSheet> {
  late final _text = normalizeClipboardText(widget.text);
  List<PairedAgent>? _pcs;
  PairedAgent? _to;
  Object? _error;
  var _sent = false;
  Timer? _closing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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
    } catch (_) {
      // depo okunamadı: eşleşme yokmuş gibi uygulamaya yönlendirilir
    }
    if (!mounted) return;
    setState(() => _pcs = pcs);
    if (pcs.length == 1 && _refusal == null) unawaited(_send(pcs.single));
  }

  /// Metin hiç gönderilemiyorsa nedeni.
  _Refusal? get _refusal => _text.trim().isEmpty
      ? _Refusal.empty
      : clipboardTextFits(_text)
      ? null
      : _Refusal.tooLarge;

  Future<void> _send(PairedAgent to) async {
    setState(() {
      _to = to;
      _error = null;
    });
    try {
      final (session, _) = await openAnyAddress(
        ref.read(agentGatewayProvider),
        to,
      );
      try {
        // Bağlanırken kapatıldıysa gönderilmez.
        if (!mounted) return;
        await session.setClipboard(_text);
      } finally {
        await session.close();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
      return;
    }
    if (!mounted) return;
    setState(() => _sent = true);
    _closing = Timer(kSentVisible, widget.onClose);
  }

  String _errorText(RcLocalizations l10n, Object e) => switch (e) {
    RcRemoteException(reason: 'clipboard_not_allowed') =>
      l10n.clipboardRemoteOff,
    RcRemoteException(code: RcErrorCode.unknownMethod) => l10n.sendTextOldAgent,
    _ => describeActionError(l10n, e),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final c = RcColors.of(context);
    final pcs = _pcs;
    final to = _to;
    Widget line(String s, {Color? color}) => Semantics(
      liveRegion: true,
      child: Text(s, style: TextStyle(color: color)),
    );
    final close = TextButton(onPressed: widget.onClose, child: Text(l10n.back));
    final List<Widget> body;
    if (pcs == null) {
      body = [const LinearProgressIndicator()];
    } else if (pcs.isEmpty) {
      body = [line(l10n.sendTextNoPc), close];
    } else if (_refusal case final r?) {
      body = [
        line(r == _Refusal.empty ? l10n.sendTextEmpty : l10n.sendTextTooLarge),
        close,
      ];
    } else if (to == null) {
      body = [
        line(l10n.sendTextPick),
        for (final a in pcs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.computer),
            title: Text(a.displayName),
            onTap: () => _send(a),
          ),
        close,
      ];
    } else if (_error case final e?) {
      body = [
        line(_errorText(l10n, e), color: c.danger),
        Wrap(
          spacing: 8,
          children: [
            FilledButton(onPressed: () => _send(to), child: Text(l10n.retry)),
            if (pcs.length > 1)
              TextButton(
                onPressed: () => setState(() {
                  _to = null;
                  _error = null;
                }),
                child: Text(l10n.sendTextOther),
              ),
            close,
          ],
        ),
      ];
    } else if (_sent) {
      body = [line(l10n.sendTextSent(to.displayName))];
    } else {
      body = [
        line(l10n.sendTextSending(to.displayName)),
        const LinearProgressIndicator(),
        close,
      ];
    }
    return SendSheetFrame(onClose: widget.onClose, children: body);
  }
}

enum _Refusal { empty, tooLarge }

/// "Bilgisayara gönder" penceresinin çerçevesi: altta duran kutu; dışına dokununca kapanır.
class SendSheetFrame extends StatelessWidget {
  const SendSheetFrame({
    super.key,
    required this.onClose,
    required this.children,
  });
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = RcColors.of(context);
    return Scaffold(
      backgroundColor: c.surface.withValues(alpha: 0),
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: ExcludeSemantics(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.scrim
                      .withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Material(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(kBoxRadius),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 12,
                        children: [
                          Text(
                            RcLocalizations.of(context).sendTextTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          ...children,
                        ],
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
