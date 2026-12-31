import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import '../widgets/motion.dart';

/// Onay hatasının kullanıcı metni.
String describeElevationError(RcLocalizations l10n, Object e) => switch (e) {
  RcRemoteException(reason: 'bad_password', remainingAttempts: final int n) =>
    l10n.elevationBadPassword(n),
  RcRemoteException(reason: 'locked_out', retryAfter: final int s) =>
    l10n.elevationLockedOut(s ~/ 60, s % 60),
  RcRemoteException(reason: 'rejected') => l10n.elevationRejected,
  RcRemoteException(reason: 'timeout') => l10n.elevationTimeout,
  RcRemoteException(reason: 'no_phone') => l10n.balanceParentNoPhone,
  RcRemoteException(reason: 'no_session') => l10n.elevationNoSession,
  RcRemoteException(reason: 'account_required') =>
    l10n.elevationAccountRequired,
  RcRemoteException(reason: 'not_admin') => l10n.elevationNotAdmin,
  RcRemoteException(reason: 'blank_password') => l10n.elevationBlank,
  RcRemoteException(reason: 'locked') => l10n.lockNeedsParent,
  _ => describeActionError(l10n, e),
};

/// [account] yalnız yönetici hesabı istenirken doludur.
typedef ElevateFn = Future<void> Function(String? password, String? account);

/// Yönetici onayı penceresi. [accountRequired]: süre sınırı olan bilgisayar; hesap adı da
/// sorulur. [parentPassword]: hesap yerine ebeveyn parolası da geçer. [notice]
/// kimin sınırı olduğunu ve önerilen yönetici adını verir. [lockedBy]: ayarları kilitleyen cihaz,
/// yalnız ebeveyn parolası geçer. [title]: onaylanacak iş. [hint] parolanın altındaki nottur. Onaylanırsa true; vazgeçilir ya da reddedilirse false
/// (ikinci değer: son hata metni, bant için).
Future<(bool, String?)> showElevationDialog(
  BuildContext context, {
  required ElevationMethod method,
  bool accountRequired = false,
  bool parentPassword = false,
  LimitNotice? notice,
  String? lockedBy,
  String? title,
  String? hint,
  required ElevateFn elevate,
  void Function(ModalRoute<Object?> route)? onRoute,
}) async {
  final r = await showRcDialog<(bool, String?)>(
    context: context,
    barrierDismissible: false,
    builder: (c) {
      if (ModalRoute.of(c) case final r?) onRoute?.call(r);
      return method == ElevationMethod.prompt && !accountRequired
          ? _PromptDialog(elevate: elevate, title: title)
          : _PasswordDialog(
              elevate: elevate,
              account: accountRequired,
              parent: accountRequired && parentPassword,
              notice: accountRequired && lockedBy == null ? notice : null,
              lockedBy: lockedBy,
              title: title,
              hint: hint,
            );
    },
  );
  return r ?? (false, null);
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.elevate,
    required this.account,
    required this.parent,
    this.notice,
    this.lockedBy,
    this.title,
    this.hint,
  });
  final ElevateFn elevate;
  final bool account;

  /// Hesap yerine ebeveyn parolası da geçer.
  final bool parent;
  final LimitNotice? notice;
  final String? lockedBy;
  final String? title;
  final String? hint;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _ctl = TextEditingController();
  late final _account = TextEditingController(
    text: widget.notice?.admins.firstOrNull,
  );
  String? _error;
  bool _busy = false;
  late bool _parent = widget.parent;
  bool get _byAccount => widget.account && !_parent;

  @override
  void dispose() {
    _ctl.clear(); // parola bellekte kalmasın
    _ctl.dispose();
    _account.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final account = _byAccount ? _account.text.trim() : null;
    if (_busy || _ctl.text.isEmpty || account == '') return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final l10n = RcLocalizations.of(context);
    try {
      await widget.elevate(_ctl.text, account);
      if (mounted) Navigator.of(context).pop((true, null));
    } catch (e) {
      if (!mounted) return;
      _ctl.clear();
      setState(() {
        _busy = false;
        _error = describeElevationError(l10n, e);
      });
    }
  }

  /// Kimin sınırı olduğu ve kimin onaylayacağı.
  Widget _why(RcLocalizations l10n, LimitNotice n) {
    final names = n.limited.join(', ');
    final how = _parent ? l10n.elevationByParent : l10n.elevationByAdmin;
    return Text(
      n.limited.isEmpty
          ? how
          : n.userLimited
          ? '${l10n.elevationLimitSelf(n.user)} $how'
          : n.user.isEmpty
          ? '${l10n.elevationLimitOf(names)} $how'
          : '${l10n.elevationLimitOther(n.user, names)} $how',
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final admins = widget.notice?.admins ?? const <String>[];
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.title ??
            (widget.account ? l10n.elevationNeeded : l10n.elevationTitle),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.lockedBy case final by?)
            Text(l10n.lockElevationBody(by))
          else if (widget.notice case final n?)
            _why(l10n, n)
          else
            Text(
              _parent
                  ? l10n.elevationParentBody
                  : widget.account
                  ? l10n.elevationAccountBody
                  : l10n.elevationPasswordBody,
            ),
          const SizedBox(height: 12),
          if (_byAccount) ...[
            TextField(
              key: const Key('elevationAccount'),
              controller: _account,
              autofocus: admins.isEmpty,
              enableSuggestions: false,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.elevationAccountLabel,
              ),
            ),
            // Birden çok yönetici varsa öbürleri tek dokunuşla yazılır.
            if (admins.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final a in admins.take(4))
                      ActionChip(
                        label: Text(a),
                        onPressed: _busy ? null : () => _account.text = a,
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('elevationPassword'),
            controller: _ctl,
            obscureText: true,
            autofocus: !_byAccount || admins.isNotEmpty,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: _parent
                  ? l10n.elevationParentLabel
                  : l10n.elevationPasswordLabel,
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (widget.hint case final h?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(h, style: Theme.of(context).textTheme.bodySmall),
            ),
          if (widget.parent && widget.lockedBy == null)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _parent = !_parent;
                      _ctl.clear();
                      _error = null;
                    }),
              child: Text(
                _parent ? l10n.elevationUseAccount : l10n.elevationUseParent,
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).pop((false, _error)),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(l10n.elevationConfirm),
        ),
      ],
    );
  }
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({required this.elevate, this.title});
  final ElevateFn elevate;
  final String? title;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  static const total = 60;
  int _left = total;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_left > 0) setState(() => _left--);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    final l10n = RcLocalizations.of(context);
    try {
      await widget.elevate(null, null);
      if (mounted) Navigator.of(context).pop((true, null));
    } catch (e) {
      if (mounted) {
        Navigator.of(context).pop((false, describeElevationError(l10n, e)));
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title ?? l10n.elevationTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.elevationPromptBody),
          const SizedBox(height: 16),
          LinearProgressIndicator(value: _left / total),
          const SizedBox(height: 8),
          Text(l10n.elevationWaiting(_left)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop((false, null)),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
