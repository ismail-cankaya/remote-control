import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screen/elevation_dialog.dart';
import '../state/device_lock.dart';
import '../support/pc_call_page.dart';
import '../support/support_call.dart';
import '../theme/rc_colors.dart';
import '../widgets/function_gate.dart';
import 'lock_host.dart';

/// Uygulamanın tamamı kilitliyken bütün sayfaların üstünde yalnız kilit ekranı kalır (ADR-0110).
/// Sayfalar altta yaşar, kilit açılınca kaldığı yerden sürer.
class AppLock extends ConsumerWidget {
  const AppLock({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closed = ref.watch(
      lockedFunctionsProvider.select((f) => f.contains(LockFunction.app)),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: closed,
          child: TickerMode(
            enabled: !closed,
            child: ExcludeFocus(excluding: closed, child: child),
          ),
        ),
        // Kendi gezgini: pencereleri alttaki sayfalarda değil burada açılır.
        if (closed)
          HeroControllerScope.none(
            child: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) => const LockHost(child: LockScreen()),
              ),
            ),
          ),
      ],
    );
  }
}

/// Kilitli uygulamanın tek sayfası. Süren görüşme burada görünür, yoksa kapatılamazdı.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _busy = false;
  String? _note;

  Future<void> _ask() async {
    if (_busy) return;
    final l10n = RcLocalizations.of(context);
    setState(() {
      _busy = true;
      _note = null;
    });
    String? note;
    try {
      await ref.read(deviceLockProvider(null).notifier).ask();
    } catch (e) {
      note = e is RcRemoteException && e.reason == 'too_soon'
          ? l10n.lockTooSoon
          : describeElevationError(l10n, e);
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _note = note;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(pcSupportCallProvider) != null) return const PcCallPage();
    final l10n = RcLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    ref.listen(deviceLockProvider(null), (was, now) {
      if (was?.value?.asking == true && now.value?.asking == false) {
        setState(() => _note = l10n.lockRefused);
      }
    });
    final l = ref.watch(deviceLockProvider(null)).value;
    if (l == null) return const Scaffold();
    final asking = l.asking || _busy;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.lock_outline, size: 52),
                  const SizedBox(height: 16),
                  Text(
                    l10n.lockScreenTitle,
                    textAlign: TextAlign.center,
                    style: text.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.phone
                        ? l10n.lockScreenPhone(l.manager)
                        : l10n.lockScreenPc(l.manager),
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(
                      color: RcColors.of(context).muted,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: asking ? null : _ask,
                    child: Text(l10n.lockRequest),
                  ),
                  if (asking ? l10n.lockRequested : _note case final note?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(note, textAlign: TextAlign.center),
                      ),
                    ),
                  // Telefonda ebeveyn parolası yoktur; kod alınmadıysa yalnız izin açar.
                  if (!l.phone || l.recovery) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => unawaited(
                        openLocalLock(context, l.manager, byCode: l.phone),
                      ),
                      child: Text(
                        l.phone ? l10n.lockByCode : l10n.lockByPassword,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
