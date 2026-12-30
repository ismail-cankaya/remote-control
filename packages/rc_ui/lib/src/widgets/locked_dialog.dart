import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import 'motion.dart';

/// Bu bilgisayarda kilitli bir ayara dokunuldu: izin istenir ya da ebeveyn parolasıyla açılır
/// (ADR-0107). Yönetici Modu açıldıysa true.
Future<bool> showLockedDialog(
  BuildContext context,
  String manager,
  ElevationApi elevation,
  LocalLockApi lock,
) async =>
    await showRcDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LockedDialog(manager, elevation, lock),
    ) ??
    false;

class _LockedDialog extends StatefulWidget {
  const _LockedDialog(this.manager, this.elevation, this.lock);
  final String manager;
  final ElevationApi elevation;
  final LocalLockApi lock;

  @override
  State<_LockedDialog> createState() => _LockedDialogState();
}

class _LockedDialogState extends State<_LockedDialog> {
  final _ctl = TextEditingController();
  StreamSubscription<void>? _changes;
  bool _byCode = false;
  bool _hasCode = false;
  bool _asked = false;
  bool _busy = false;
  String? _note;
  String? _error;

  @override
  void initState() {
    super.initState();
    _changes = widget.lock.changes.listen(
      (_) => unawaited(_refresh()),
      onError: (Object _) {},
    );
    unawaited(_refresh());
  }

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    _ctl.clear(); // parola bellekte kalmasın
    _ctl.dispose();
    super.dispose();
  }

  /// Yanıt geldi mi: izin verildiyse Yönetici Modu açılır, kilit kalktıysa pencere kapanır.
  Future<void> _refresh() async {
    final DeviceLock l;
    try {
      l = await widget.lock.get();
    } catch (_) {
      return; // sonraki olayda yeniden bakılır
    }
    if (!mounted) return;
    if (!l.effective) return Navigator.of(context).pop(false);
    if (l.permit > Duration.zero && !_busy) return _run(widget.elevation.begin);
    setState(() {
      _hasCode = l.recovery;
      if (_asked && !l.asking) {
        _note = RcLocalizations.of(context).lockRefused;
      }
      _asked = l.asking;
    });
  }

  Future<void> _run(Future<void> Function() op, {bool result = true}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = RcLocalizations.of(context);
    try {
      await op();
      if (mounted) Navigator.of(context).pop(result);
    } catch (e) {
      if (!mounted) return;
      _ctl.clear();
      setState(() {
        _busy = false;
        _error = describeElevationError(l10n, e);
      });
    }
  }

  void _submit() {
    final text = _ctl.text;
    if (text.isEmpty) return;
    if (!_byCode) {
      unawaited(_run(() => widget.elevation.begin(password: text)));
      return;
    }
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    unawaited(
      _run(() async {
        await widget.lock.recover(text);
        messenger?.showSnackBar(SnackBar(content: Text(l10n.lockRemoved)));
      }, result: false),
    );
  }

  Future<void> _ask() async {
    final l10n = RcLocalizations.of(context);
    setState(() => _asked = true);
    try {
      await widget.lock.ask();
      if (mounted) setState(() => _note = null);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _asked = false;
        _note = e is RcRemoteException && e.reason == 'too_soon'
            ? l10n.lockTooSoon
            : describeElevationError(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final note = _asked ? l10n.lockRequested : _note;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.lockLockedTitle(widget.manager)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonal(
            onPressed: _asked || _busy ? null : _ask,
            child: Text(l10n.lockRequest),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(note, textAlign: TextAlign.center),
            ),
          const SizedBox(height: 20),
          Text(_byCode ? l10n.lockByCode : l10n.lockByPassword),
          const SizedBox(height: 8),
          TextField(
            controller: _ctl,
            obscureText: !_byCode,
            enableSuggestions: false,
            autocorrect: false,
            keyboardType: _byCode ? TextInputType.number : null,
            decoration: InputDecoration(
              labelText: _byCode
                  ? l10n.lockCodeLabel
                  : l10n.elevationParentLabel,
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_hasCode)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _byCode = !_byCode;
                      _ctl.clear();
                      _error = null;
                    }),
              child: Text(_byCode ? l10n.lockByPassword : l10n.lockByCode),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_byCode ? l10n.lockRemove : l10n.elevationConfirm),
        ),
      ],
    );
  }
}
