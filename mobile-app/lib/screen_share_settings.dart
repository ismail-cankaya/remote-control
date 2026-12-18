import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';

/// "Bu cihaz"da ekran paylaşımı ayarları (ADR-0030 §1, ADR-0031): "açık tut" ve "onayı
/// otomatik ver". İkincisi erişilebilirlik izni ister; izin kapalıyken devre dışıdır.
/// Kaydedilemeyen değer geri döner ve nedeni gösterilir.
class ScreenShareSettingsCard extends ConsumerStatefulWidget {
  const ScreenShareSettingsCard({required this.accessibility, super.key});

  /// Erişilebilirlik hizmeti açık mı.
  final bool accessibility;

  @override
  ConsumerState<ScreenShareSettingsCard> createState() =>
      _ScreenShareSettingsCardState();
}

class _ScreenShareSettingsCardState
    extends ConsumerState<ScreenShareSettingsCard> {
  ScreenShareSettings? _s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Kanal yoksa (Android dışı test ortamı) anahtarlar devre dışı kalır.
  Future<void> _load() async {
    try {
      final s = await ref.read(agentControlProvider).screenSettings();
      if (mounted) setState(() => _s = s);
    } catch (_) {}
  }

  Future<void> _save({bool? keepSharing, bool? autoConsent}) async {
    final before = _s;
    if (before == null) return;
    setState(
      () => _s = ScreenShareSettings(
        keepSharing: keepSharing ?? before.keepSharing,
        autoConsent: autoConsent ?? before.autoConsent,
      ),
    );
    try {
      final s = await ref
          .read(agentControlProvider)
          .setScreenSettings(
            keepSharing: keepSharing,
            autoConsent: autoConsent,
          );
      if (mounted) setState(() => _s = s);
    } catch (e) {
      if (!mounted) return;
      setState(() => _s = before);
      final msg = e is RcRemoteException ? e.message : '$e';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            RcLocalizations.of(context).screenSettingSaveFailed(msg),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = _s;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: const Icon(Icons.screen_share),
            title: Text(l10n.screenShareSection),
          ),
          SwitchListTile(
            title: Text(l10n.keepSharing),
            subtitle: Text(l10n.keepSharingHint),
            value: s?.keepSharing ?? false,
            onChanged: s == null ? null : (v) => _save(keepSharing: v),
          ),
          SwitchListTile(
            title: Text(l10n.autoConsent),
            subtitle: widget.accessibility
                ? Text(l10n.autoConsentHint)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.autoConsentHint),
                      Text(
                        l10n.autoConsentNeedsAccessibility,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ),
            value: s?.autoConsent ?? false,
            onChanged: s == null || !widget.accessibility
                ? null
                : (v) => _save(autoConsent: v),
          ),
        ],
      ),
    );
  }
}
