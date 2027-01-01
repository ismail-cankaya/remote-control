import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/rc_localizations.dart';
import '../nav/nav_state.dart';
import '../screens/add_device_screen.dart';
import '../screens/error_text.dart';
import '../screens/this_device/admin_gateway.dart';
import '../screens/this_device/this_device_screen.dart';
import '../state/app_prefs.dart';
import '../state/providers.dart';
import '../theme/rc_colors.dart';
import '../widgets/motion.dart';
import 'guide_page.dart';

/// Telefonun "uzaktan kontrole aç" anahtarı; bilgisayarda yoktur.
abstract class RemoteControlSwitch {
  Future<bool> isOn();
  Future<void> turnOn();
}

final remoteControlSwitchProvider = Provider<RemoteControlSwitch?>((_) => null);

/// Rehberden ya da Yardım'dan istenen iş; sayfalar kapandıktan sonra [FirstOpen] yapar.
class GuideRequest extends Notifier<GuideEnd?> {
  @override
  GuideEnd? build() => null;
  void ask(GuideEnd e) => state = e;
  void clear() => state = null;
}

final guideRequestProvider = NotifierProvider<GuideRequest, GuideEnd?>(
  GuideRequest.new,
);

/// Rehberi yeniden açar.
Future<void> openGuide(BuildContext context) {
  final container = ProviderScope.containerOf(context, listen: false);
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (context) => GuidePage(
        onEnd: (e) {
          Navigator.of(context).pop();
          if (e != GuideEnd.later) {
            container.read(guideRequestProvider.notifier).ask(e);
          }
        },
      ),
    ),
  );
}

/// Uygulamanın kabuğunu sarar: ilk açılışta önce rehberi gösterir (ADR-0118). Kaydı olan, cihazı
/// olan ya da başka cihazın yönettiği kurulumda rehber kendiliğinden çıkmaz.
class FirstOpen extends ConsumerStatefulWidget {
  const FirstOpen({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<FirstOpen> createState() => _FirstOpenState();
}

class _FirstOpenState extends ConsumerState<FirstOpen> {
  /// null: henüz belli değil.
  bool? _show;
  ProviderSubscription<Object?>? _request;
  final _subs = <ProviderSubscription<Object?>>[];
  Timer? _limit;

  @override
  void initState() {
    super.initState();
    // `ref.listen` değil: istek, üstte tam sayfa varken gelir (bkz. PhoneShell).
    final container = ProviderScope.containerOf(context, listen: false);
    _request = container.listen<GuideEnd?>(guideRequestProvider, (_, e) {
      if (e == null) return;
      // Dinleyicinin içinde başka sağlayıcı değiştirilmez.
      scheduleMicrotask(() {
        if (!mounted) return;
        container.read(guideRequestProvider.notifier).clear();
        Navigator.of(context).popUntil((r) => r.isFirst);
        unawaited(_run(e));
      });
    });
    if (container.read(appPrefsProvider).guideSeen) {
      _show = false;
      return;
    }
    _subs
      ..add(container.listen(pairedAgentsProvider, (_, _) => _decide()))
      ..add(container.listen(pairedClientsProvider, (_, _) => _decide()));
    // Servis yanıt vermezse yalnız kendi cihazlarına bakılır.
    _limit = Timer(const Duration(seconds: 2), () => _decide(last: true));
    WidgetsBinding.instance.addPostFrameCallback((_) => _decide());
  }

  void _stopLooking() {
    _limit?.cancel();
    for (final s in _subs) {
      s.close();
    }
    _subs.clear();
  }

  void _decide({bool last = false}) {
    if (!mounted || _show != null) return;
    final agents = ref.read(pairedAgentsProvider);
    final clients = ref.read(pairedClientsProvider);
    final used =
        (agents.value?.isNotEmpty ?? false) ||
        (clients.value?.isNotEmpty ?? false);
    final known =
        agents.hasValue && (clients.hasValue || clients.hasError || last);
    if (!used && !known && !last) return;
    // Cihaz kayıtları okunamadıysa da rehber çıkmaz: belki güncellenmiş bir kurulumdur.
    final show = !used && known;
    _stopLooking();
    if (used) _seen();
    setState(() => _show = show);
  }

  void _seen() => ref
      .read(appPrefsProvider.notifier)
      .changeQuietly((p) => p.copyWith(guideSeen: true));

  void _end(GuideEnd e) {
    _seen();
    setState(() => _show = false);
    // Kabuk bir kez çizilsin; eşleşme onayını o sorar.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run(e));
    });
  }

  Future<void> _run(GuideEnd e) async {
    final nav = ref.read(navProvider.notifier);
    switch (e) {
      case GuideEnd.later:
        break;
      case GuideEnd.addDevice:
        nav.closeDevice();
        await openAddDevice(context);
      case GuideEnd.showCode:
        nav.openSettings(SettingsSection.thisDevice);
        if (await _turnOn() && mounted) await startPairing(context, ref);
    }
  }

  /// Telefon kodu yalnız uzaktan kontrol açıkken verir: kapalıysa sorup açar.
  Future<bool> _turnOn() async {
    final remote = ref.read(remoteControlSwitchProvider);
    if (remote == null) return true;
    final l = RcLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (await remote.isOn()) return true;
      if (!mounted) return false;
      final ok = await showRcDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(l.guideEnableTitle),
          content: Text(l.guideEnableBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(l.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: Text(l.guideEnableAction),
            ),
          ],
        ),
      );
      if (ok != true) return false;
      await remote.turnOn();
      return true;
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(describeError(l, e))));
      return false;
    }
  }

  @override
  void dispose() {
    _request?.close();
    _stopLooking();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch (_show) {
    null => ColoredBox(color: RcColors.of(context).ground),
    true => GuidePage(firstOpen: true, onEnd: _end),
    false => widget.child,
  };
}
