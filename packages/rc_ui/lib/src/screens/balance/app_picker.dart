import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/apps_providers.dart';
import '../../state/balance.dart';
import '../error_text.dart';
import '../panel/processes_tab.dart' show foldForSearch;

/// Bilgisayarda yüklü bir uygulama seçtirir; vazgeçilirse null.
Future<BalanceApp?> pickBalanceApp(
  BuildContext context,
  WidgetRef ref,
  String? deviceId,
) {
  final n = ref.read(balanceProvider(deviceId).notifier);
  return showDialog<BalanceApp>(
    context: context,
    builder: (_) => _AppPicker(load: n.apps),
  );
}

/// Yüklü uygulamalardan biri; bilgisayar listeyi hazırlarken yeniden sorulur.
class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.load});
  final Future<AppList> Function() load;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  List<AppInfo> _apps = const [];
  bool _loading = true;
  Object? _error;
  String _query = '';
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await widget.load();
      if (!mounted) return;
      setState(() {
        _apps = [...l.apps]..sort((a, b) => compareTurkish(a.name, b.name));
        _loading = !l.ready;
      });
      if (!l.ready) _retry = Timer(kAppScanInterval, _load);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final q = foldForSearch(_query.trim());
    final shown = [
      for (final a in _apps)
        if (q.isEmpty || foldForSearch(a.name).contains(q)) a,
    ];
    return AlertDialog(
      title: Text(l10n.balancePickApp),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: InputDecoration(
                labelText: l10n.balanceSearchApp,
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            if (_loading) const LinearProgressIndicator(),
            Expanded(
              child: shown.isEmpty && !_loading
                  ? Center(
                      child: Text(
                        _error == null
                            ? l10n.balanceNoApps
                            : describeActionError(l10n, _error!),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, i) => ListTile(
                        title: Text(shown[i].name),
                        onTap: () => Navigator.of(
                          context,
                        ).pop(BalanceApp(id: shown[i].id, name: shown[i].name)),
                      ),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
      ],
    );
  }
}
