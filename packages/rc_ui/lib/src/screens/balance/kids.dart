import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/balance.dart';
import '../../widgets/admin_mode.dart';
import '../../widgets/settings_group.dart';
import 'balance_text.dart';

/// Yaş aralığına göre önerilen süre ve saatler (ADR-0073); başlangıç içindir, ebeveyn değiştirir.
class KidPreset {
  const KidPreset(this.school, this.free, this.from, this.to, this.freeTo);

  /// Okul günü ve hafta sonu, dakika.
  final int school, free;

  /// Kullanım saatleri; [freeTo]: cuma ve cumartesi bitişi.
  final String from, to, freeTo;

  static const byAge = {
    '2-4': KidPreset(30, 60, '09:00', '18:30', '18:30'),
    '5-7': KidPreset(60, 90, '08:00', '19:30', '20:00'),
    '8-12': KidPreset(90, 120, '08:00', '20:30', '21:30'),
    '13-17': KidPreset(120, 180, '08:00', '21:30', '22:30'),
  };

  List<BalanceWindow> get windows => [
    if (to == freeTo)
      BalanceWindow(days: const [1, 2, 3, 4, 5, 6, 7], from: from, to: to)
    else ...[
      BalanceWindow(days: const [1, 2, 3, 4, 7], from: from, to: to),
      BalanceWindow(days: const [5, 6], from: from, to: freeTo),
    ],
  ];

  Future<BalanceList> apply(BalanceApi api, String sid) async {
    await api.save(
      sid,
      minutes: school,
      action: BalanceAction.dim,
      offDays: const [],
      dayMinutes: [for (var d = 1; d <= 7; d++) d < 6 ? school : free],
    );
    return api.hours(sid, windows, BalanceAction.dim);
  }

  String describe(RcLocalizations l10n) => [
    l10n.balancePresetSchool(balanceTime(l10n, Duration(minutes: school))),
    l10n.balancePresetFree(balanceTime(l10n, Duration(minutes: free))),
    for (final w in windows) balanceWindowText(l10n, w),
  ].join('\n');
}

String kidAgeText(RcLocalizations l10n, String age) =>
    age.isEmpty ? l10n.balanceKidNoAge : l10n.balanceKidAgeValue(age);

/// Çocuğun adı ve yaş aralığı; vazgeçilirse null.
Future<({String name, String age})?> showKidDialog(
  BuildContext context, [
  BalanceAccount? kid,
]) => showDialog(context: context, builder: (_) => _KidDialog(kid));

class _KidDialog extends StatefulWidget {
  const _KidDialog(this.kid);
  final BalanceAccount? kid;

  @override
  State<_KidDialog> createState() => _KidDialogState();
}

class _KidDialogState extends State<_KidDialog> {
  late final _name = TextEditingController(text: widget.kid?.name);
  late String _age = widget.kid?.age ?? '';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final name = _name.text.trim();
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.kid == null ? l10n.balanceKidAdd : l10n.balanceKidEdit,
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 40,
              decoration: InputDecoration(labelText: l10n.balanceKidName),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Text(l10n.balanceKidAge),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in KidPreset.byAge.keys)
                  ChoiceChip(
                    label: Text(a),
                    selected: _age == a,
                    onSelected: (on) => setState(() => _age = on ? a : ''),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.back),
        ),
        FilledButton(
          onPressed: name.isEmpty
              ? null
              : () => Navigator.of(context).pop((name: name, age: _age)),
          child: Text(l10n.balanceSave),
        ),
      ],
    );
  }
}

/// Çocuklardan biri; [none] verilirse "çocuk yok" seçeneği boş metin döner.
Future<String?> showKidPicker(
  BuildContext context,
  List<BalanceAccount> kids, {
  required String title,
  String? none,
}) => showDialog(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: [
      for (final k in kids)
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(k.sid),
          child: Text(k.name),
        ),
      if (none != null)
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(''),
          child: Text(none),
        ),
    ],
  ),
);

/// Çocuk ekleme satırı (5.6.4).
class KidAddGroup extends ConsumerStatefulWidget {
  const KidAddGroup({super.key, required this.deviceId});
  final String? deviceId;

  @override
  ConsumerState<KidAddGroup> createState() => _KidAddGroupState();
}

class _KidAddGroupState extends ConsumerState<KidAddGroup> {
  bool _busy = false;

  Future<void> _add() async {
    final v = await showKidDialog(context);
    if (v == null || !mounted) return;
    setState(() => _busy = true);
    final n = ref.read(balanceProvider(widget.deviceId).notifier);
    await saveSetting(
      context,
      () => withAdminMode(
        context,
        widget.deviceId,
        () => n.change((api) => api.kid(null, v.name, v.age)),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return SettingsGroup(
      title: l10n.balanceKids,
      children: [
        ActionRow(
          title: l10n.balanceKidAdd,
          subtitle: l10n.balanceKidsHint,
          label: l10n.balanceKidAddShort,
          onPressed: _busy ? null : _add,
        ),
      ],
    );
  }
}
