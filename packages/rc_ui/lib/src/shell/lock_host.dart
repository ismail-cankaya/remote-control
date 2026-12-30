import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import '../screens/settings/lock_page.dart' show lockFunctionName;
import '../state/device_lock.dart';
import '../widgets/motion.dart';

/// Kabuğun kökünde durur: bu bilgisayarı kilitleme isteği hangi sayfada olunursa olunsun sorulur.
class LockHost extends ConsumerStatefulWidget {
  const LockHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<LockHost> createState() => _LockHostState();
}

class _LockHostState extends ConsumerState<LockHost> {
  ModalRoute<Object?>? _dialog;
  String? _shown; // penceresi açık ya da açılacak isteğin kimliği

  @override
  void initState() {
    super.initState();
    ref.listenManual(deviceLockProvider(null), (_, next) {
      if (next.isLoading) return;
      final l = next.value;
      final id = l?.state == LockPhase.pending
          ? '${l!.manager}|${l.lockedSids.join(',')}|${l.functions?.map((f) => f.name).join(',')}|${l.until}'
          : null;
      if (id == _shown) return;
      _close(); // geri alındı, süresi doldu, yanıtlandı ya da yerine yenisi geldi
      _shown = id;
      if (id == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _shown == id) _ask(l!);
      });
    }, fireImmediately: true);
  }

  void _close() {
    final r = _dialog;
    _dialog = null;
    // Üstünde başka pencere olabilir: yalnız bu pencere kapanır.
    if (r != null && r.isActive) r.navigator?.removeRoute(r);
  }

  void _ask(DeviceLock l) => unawaited(
    showRcDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) {
        _dialog = ModalRoute.of(c);
        return PopScope(
          canPop: false, // yanıtsız kapanmasın; Reddet açıkça seçilir
          child: _LockRequest(l),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) => widget.child;
}

class _LockRequest extends ConsumerStatefulWidget {
  const _LockRequest(this.lock);
  final DeviceLock lock;

  @override
  ConsumerState<_LockRequest> createState() => _LockRequestState();
}

class _LockRequestState extends ConsumerState<_LockRequest> {
  final _account = TextEditingController();
  final _windows = TextEditingController();
  final _password = TextEditingController();
  late final bool _phone = widget.lock.phone; // ebeveyn parolası yok
  late bool _first = !_phone && !widget.lock.parentPassword;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_account, _windows, _password]) {
      c.clear(); // parola bellekte kalmasın
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _answer(bool approve) async {
    if (_busy) return;
    final l10n = RcLocalizations.of(context);
    final password = _password.text;
    if (approve &&
        !_phone &&
        (password.isEmpty ||
            _first &&
                (_account.text.trim().isEmpty || _windows.text.isEmpty))) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final n = ref.read(deviceLockProvider(null).notifier);
    try {
      if (approve && _first) {
        await n.setParentPassword(
          password,
          account: _account.text.trim(),
          windowsPassword: _windows.text,
        );
        _first = false; // ikinci adım başarısız olursa parola yeniden konmasın
      }
      await n.answer(approve, password: approve && !_phone ? password : null);
      // Pencereyi kilidin yeni durumu kapatır.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is RcRemoteException && e.code == 'invalid_params'
            ? l10n.lockPasswordShort
            : describeElevationError(l10n, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final l = widget.lock;
    Widget field(
      TextEditingController c,
      String label, {
      bool secret = true,
      bool last = false,
      bool first = false,
    }) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextField(
        controller: c,
        obscureText: secret,
        autofocus: first,
        enableSuggestions: false,
        autocorrect: false,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        decoration: InputDecoration(
          labelText: label,
          errorText: last ? _error : null,
          errorMaxLines: 3,
        ),
        onSubmitted: last ? (_) => _answer(true) : null,
      ),
    );
    return AlertDialog(
      scrollable: true,
      title: Text(
        _phone
            ? l10n.lockAskTitlePhone(l.manager)
            : l10n.lockAskTitle(l.manager),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _phone ? l10n.lockAskBodyPhone : l10n.lockAskBody(l.lockedNames),
          ),
          if (l.functions case final f? when f.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              f.contains(LockFunction.app)
                  ? l10n.lockAskApp
                  : l10n.lockAskFunctions(
                      [for (final x in f) lockFunctionName(l10n, x)].join(', '),
                    ),
            ),
          ],
          if (_phone && _error != null) ...[
            const SizedBox(height: 12),
            Text(_error!),
          ],
          for (final a in l.accounts)
            if (a.locked && a.own) ...[
              const SizedBox(height: 12),
              Text(l10n.lockAskOwn(a.name)),
            ],
          if (_first) ...[
            const SizedBox(height: 12),
            Text(l10n.lockFirstPassword),
            field(
              _account,
              l10n.elevationAccountLabel,
              secret: false,
              first: true,
            ),
            field(_windows, l10n.elevationPasswordLabel),
          ],
          if (!_phone)
            field(
              _password,
              _first ? l10n.lockNewPassword : l10n.elevationParentLabel,
              last: true,
              first: !_first,
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => _answer(false),
          child: Text(l10n.reject),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _answer(true),
          child: Text(l10n.approve),
        ),
      ],
    );
  }
}
