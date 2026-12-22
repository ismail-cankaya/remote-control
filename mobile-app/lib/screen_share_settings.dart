import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

import 'agent_channel_gateway.dart';

/// Ayarlar → Bu telefona erişim'de ekran paylaşımı ayarları (ADR-0030 §1, ADR-0031): "açık tut" ve "onayı
/// otomatik ver". İkincisi erişilebilirlik izni ister; izin kapalıyken devre dışıdır.
/// Kaydedilemeyen değer geri döner ve nedeni gösterilir.
class ScreenShareSettingsGroup extends ConsumerStatefulWidget {
  const ScreenShareSettingsGroup({required this.accessibility, super.key});

  /// Erişilebilirlik hizmeti açık mı.
  final bool accessibility;

  @override
  ConsumerState<ScreenShareSettingsGroup> createState() =>
      _ScreenShareSettingsGroupState();
}

class _ScreenShareSettingsGroupState
    extends ConsumerState<ScreenShareSettingsGroup> {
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
      final l10n = RcLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.screenSettingSaveFailed(describeActionError(l10n, e)),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = RcLocalizations.of(context);
    final s = _s;
    return SettingsGroup(
      title: l10n.screenShareSection,
      children: [
        SwitchRow(
          title: l10n.keepSharing,
          subtitle: l10n.keepSharingHint,
          value: s?.keepSharing ?? false,
          onChanged: s == null ? null : (v) => _save(keepSharing: v),
        ),
        SwitchRow(
          title: l10n.autoConsent,
          subtitle: widget.accessibility
              ? l10n.autoConsentHint
              : l10n.autoConsentNeedsAccessibility,
          value: s?.autoConsent ?? false,
          onChanged: s == null || !widget.accessibility
              ? null
              : (v) => _save(autoConsent: v),
        ),
      ],
    );
  }
}
