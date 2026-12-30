import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import '../screens/this_device/admin_gateway.dart';
import '../state/device_lock.dart';
import 'motion.dart';

/// [op] bu telefonun ayar kilidine takılırsa izin penceresini açar ve izin verilince ya da kilit
/// kalkınca yeniden dener (ADR-0108). Bilgisayarda kilidi Yönetici Modu uygular.
Future<T> withPhoneLock<T>(
  BuildContext context,
  Future<T> Function() op,
) async {
  final nav = Navigator.maybeOf(context, rootNavigator: true);
  final gw = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(adminGatewayProvider).value;
  try {
    return await op();
  } on RcRemoteException catch (e) {
    if (e.reason != 'locked' ||
        gw is! LockGateway ||
        gw is ElevationGateway ||
        nav == null ||
        !nav.mounted) {
      rethrow;
    }
    final lock = (gw as LockGateway).lock;
    final l = await lock.get();
    if (l.effective && l.permit > Duration.zero) rethrow; // izin buna yetmiyor
    if (!nav.mounted ||
        l.effective &&
            !await showLockedDialog(nav.context, l.manager, null, lock)) {
      rethrow;
    }
  }
  return op();
}

/// Bu cihazda kilitli bir ayara dokunuldu: izin istenir ya da ebeveyn parolasıyla açılır
/// (ADR-0107). [byCode]: pencere kurtarma koduyla başlar. [elevation] telefonda null'dır, ebeveyn parolası sorulmaz. Ayar açıldıysa true.
Future<bool> showLockedDialog(
  BuildContext context,
  String manager,
  ElevationApi? elevation,
  LocalLockApi lock, {
  bool byCode = false,
}) async =>
    await showRcDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _LockedDialog(manager, elevation, lock, byCode),
    ) ??
    false;

class _LockedDialog extends StatefulWidget {
  const _LockedDialog(this.manager, this.elevation, this.lock, this.byCode);
  final String manager;
  final ElevationApi? elevation;
  final LocalLockApi lock;
  final bool byCode;

  @override
  State<_LockedDialog> createState() => _LockedDialogState();
}

class _LockedDialogState extends State<_LockedDialog> {
  final _ctl = TextEditingController();
  StreamSubscription<void>? _changes;
  late bool _byCode = widget.byCode;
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
    if (_busy) return; // sonucu süren işlem verir
    if (!l.effective) {
      return Navigator.of(context).pop(widget.elevation == null);
    }
    if (l.permit > Duration.zero) {
      return _run(() async => widget.elevation?.begin());
    }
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
      unawaited(_run(() async => widget.elevation?.begin(password: text)));
      return;
    }
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    unawaited(
      _run(() async {
        await widget.lock.recover(text);
        messenger?.showSnackBar(SnackBar(content: Text(l10n.lockRemoved)));
      }, result: widget.elevation == null),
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
    // Telefonda yazılacak tek şey kurtarma kodudur.
    final typing = _byCode || widget.elevation != null;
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
          if (typing) const SizedBox(height: 20),
          if (typing) Text(_byCode ? l10n.lockByCode : l10n.lockByPassword),
          if (typing) const SizedBox(height: 8),
          if (typing)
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
          if (_hasCode && (widget.elevation != null || !_byCode))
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
        if (typing)
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_byCode ? l10n.lockRemove : l10n.elevationConfirm),
          ),
      ],
    );
  }
}
