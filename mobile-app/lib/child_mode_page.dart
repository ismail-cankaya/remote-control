import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';
import 'notification_settings.dart' show notificationAppsProvider;

/// Telefonun çocuk modunun ayarları (5.9.0, ADR-0090).
class ChildModeSettings {
  const ChildModeSettings({
    required this.apps,
    required this.minutes,
    required this.biometric,
    required this.password,
    required this.finger,
    required this.access,
  });

  /// İzinli paketler.
  final Set<String> apps;

  /// 0: süre yok.
  final int minutes;

  /// Parmak iziyle de çıkılır.
  final bool biometric;

  /// Parola konmuş.
  final bool password;

  /// Telefonda kayıtlı parmak izi var.
  final bool finger;

  /// Erişilebilirlik hizmeti açık.
  final bool access;
}

/// Android `ChildModeChannel`.
class ChildModeControl {
  const ChildModeControl();
  static const _m = MethodChannel('rc/childMode');

  Future<ChildModeSettings> get() async {
    final m = (await _m.invokeMapMethod<String, Object?>('get'))!;
    return ChildModeSettings(
      apps: {...(m['apps']! as List<Object?>).cast<String>()},
      minutes: m['minutes']! as int,
      biometric: m['biometric']! as bool,
      password: m['password']! as bool,
      finger: m['finger']! as bool,
      access: m['access']! as bool,
    );
  }

  Future<void> set({
    required Set<String> apps,
    required int minutes,
    required bool biometric,
  }) => _m.invokeMethod<void>('set', {
    'apps': [...apps],
    'minutes': minutes,
    'biometric': biometric,
  });

  Future<void> setPassword(String p) =>
      _m.invokeMethod<void>('password', {'password': p});

  /// null: başladı; yoksa eksik olan (`access`, `password`, `apps`).
  Future<String?> start() => _m.invokeMethod<String>('start');
}

final childModeControlProvider = Provider((_) => const ChildModeControl());

final childModeProvider = FutureProvider.autoDispose<ChildModeSettings>((ref) {
  // İzin ekranından dönünce yenilenir.
  final sub = ref
      .watch(agentControlProvider)
      .permissionsChanged
      .listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return ref.watch(childModeControlProvider).get();
}, retry: (_, _) => null);

/// "Bu cihaz" sayfasındaki giriş.
class ChildModeRow extends StatelessWidget {
  const ChildModeRow({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    return NavRow(
      icon: Icons.child_care,
      title: l10n.phoneChildTitle,
      subtitle: l10n.phoneChildHint,
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const ChildModePage())),
    );
  }
}

class ChildModePage extends ConsumerWidget {
  const ChildModePage({super.key});

  Future<void> _save(
    BuildContext context,
    ChildModeSettings s, {
    int? minutes,
    bool? biometric,
  }) async {
    final container = ProviderScope.containerOf(context);
    await saveSetting(
      context,
      () => container
          .read(childModeControlProvider)
          .set(
            apps: s.apps,
            minutes: minutes ?? s.minutes,
            biometric: biometric ?? s.biometric,
          ),
    );
    container.invalidate(childModeProvider);
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final l10n = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? missing;
    try {
      missing = await ref.read(childModeControlProvider).start();
    } on PlatformException {
      missing = '';
    }
    if (missing == null) return; // Android'in ekranı öne geldi
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (missing) {
          'access' => l10n.phoneChildNeedAccess,
          'password' => l10n.phoneChildNeedPassword,
          'apps' => l10n.phoneChildNeedApps,
          _ => l10n.errUnexpected,
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final s = ref.watch(childModeProvider).value;
    return Scaffold(
      body: PageFrame(
        title: l10n.phoneChildTitle,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: () => Navigator.of(context).pop(),
        ),
        child: s == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 20),
                    child: Text(l10n.phoneChildIntro),
                  ),
                  if (!s.access)
                    SettingsGroup(
                      children: [
                        SettingRow(
                          leading: const IconTileBox(
                            Icons.warning_amber,
                            active: false,
                          ),
                          title: l10n.phoneChildNeedAccess,
                          subtitle: l10n.phoneChildAccessWhy,
                          end: SoftButton(
                            label: l10n.permissionGrant,
                            onPressed: () => ref
                                .read(agentControlProvider)
                                .openPermission('accessibility'),
                          ),
                        ),
                      ],
                    ),
                  SettingsGroup(
                    children: [
                      NavRow(
                        title: l10n.phoneChildApps,
                        subtitle: l10n.phoneChildAppsCount(s.apps.length),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ChildAppsPage(),
                          ),
                        ),
                      ),
                      ChoiceRow<int>(
                        title: l10n.phoneChildTime,
                        subtitle: l10n.phoneChildTimeHint,
                        options: {
                          0: l10n.phoneChildNoLimit,
                          for (final m in {15, 30, 45, 60, 90, 120, s.minutes})
                            if (m > 0) m: l10n.elevationIdleMinutes(m),
                        },
                        value: s.minutes,
                        onChanged: (m) => _save(context, s, minutes: m),
                      ),
                      NavRow(
                        title: l10n.phoneChildPassword,
                        subtitle: s.password
                            ? l10n.phoneChildPasswordSet
                            : l10n.phoneChildPasswordNone,
                        onTap: () async {
                          await showDialog<void>(
                            context: context,
                            builder: (_) => const _PasswordDialog(),
                          );
                          ref.invalidate(childModeProvider);
                        },
                      ),
                      if (s.finger)
                        SwitchRow(
                          title: l10n.phoneChildFinger,
                          subtitle: l10n.phoneChildFingerHint,
                          value: s.biometric,
                          onChanged: (v) => _save(context, s, biometric: v),
                        ),
                    ],
                  ),
                  FilledButton.icon(
                    onPressed: () => _start(context, ref),
                    icon: const Icon(Icons.child_care),
                    label: Text(l10n.phoneChildStart),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
                    child: Text(
                      l10n.phoneChildLimits,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// İzinli uygulamaların seçimi.
class ChildAppsPage extends ConsumerStatefulWidget {
  const ChildAppsPage({super.key});
  @override
  ConsumerState<ChildAppsPage> createState() => _ChildAppsPageState();
}

class _ChildAppsPageState extends ConsumerState<ChildAppsPage> {
  var _query = '';

  Future<void> _set(ChildModeSettings s, String package, bool on) async {
    final container = ProviderScope.containerOf(context);
    await saveSetting(
      context,
      () => container
          .read(childModeControlProvider)
          .set(
            apps: on ? {...s.apps, package} : ({...s.apps}..remove(package)),
            minutes: s.minutes,
            biometric: s.biometric,
          ),
    );
    container.invalidate(childModeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final p = pagePadding(context);
    final state = ref.watch(childModeProvider);
    final s = state.value;
    final q = foldForSearch(_query.trim());
    final apps = ref.watch(notificationAppsProvider).value;
    final shown = [
      for (final a in apps ?? const <NotificationApp>[])
        // Ayarlar açılırsa modun kendisi kapatılabilir.
        if (a.package != 'com.android.settings' &&
            foldForSearch(a.label).contains(q))
          a,
    ];
    return Scaffold(
      body: PageFrame(
        title: l10n.phoneChildApps,
        leading: SquareButton(
          icon: Icons.arrow_back,
          tooltip: l10n.goBack,
          onPressed: () => Navigator.of(context).pop(),
        ),
        child: apps == null || s == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(p, 0, p, 12),
                    child: TextField(
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: l10n.searchApps,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: EdgeInsets.fromLTRB(p, 0, p, 24),
                      itemCount: shown.length,
                      itemBuilder: (_, i) => SwitchRow(
                        key: ValueKey(shown[i].package),
                        title: shown[i].label,
                        value: s.apps.contains(shown[i].package),
                        // Önceki kayıt okunmadan yenisi onu ezmesin.
                        onChanged: state.isLoading
                            ? null
                            : (v) => _set(s, shown[i].package, v),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _PasswordDialog extends ConsumerStatefulWidget {
  const _PasswordDialog();
  @override
  ConsumerState<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends ConsumerState<_PasswordDialog> {
  final _a = TextEditingController(), _b = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = RcLocalizations.of(context);
    if (!RegExp(r'^[0-9]{4,12}$').hasMatch(_a.text)) {
      return setState(() => _error = l10n.phoneChildPasswordRule);
    }
    if (_a.text != _b.text) {
      return setState(() => _error = l10n.phoneChildPasswordMismatch);
    }
    final nav = Navigator.of(context);
    try {
      await ref.read(childModeControlProvider).setPassword(_a.text);
      nav.pop();
    } on PlatformException {
      if (mounted) setState(() => _error = l10n.errUnexpected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    Widget field(TextEditingController c, String label) => TextField(
      controller: c,
      obscureText: true,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(12),
      ],
      decoration: InputDecoration(labelText: label),
    );
    return AlertDialog(
      title: Text(l10n.phoneChildPassword),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.phoneChildPasswordRule),
            field(_a, l10n.phoneChildPassword),
            field(_b, l10n.phoneChildPasswordAgain),
            if (_error case final e?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    e,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.save)),
      ],
    );
  }
}
