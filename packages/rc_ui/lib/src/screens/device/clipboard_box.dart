import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../state/agent_session.dart';
import '../../state/local_clipboard.dart';
import '../../state/panel_providers.dart';
import '../../theme/rc_colors.dart';
import '../../widgets/rc_box.dart';
import '../error_text.dart';
import '../panel/format.dart';
import '../panel/panel_common.dart';

/// Pano hatası: iki cihazın panosuna ve izne özgü nedenler, yoksa [describeActionError].
String describeClipboardError(RcLocalizations l10n, Object e) => switch (e) {
  LocalClipboardException(reason: 'busy') => l10n.clipboardLocalBusy,
  LocalClipboardException(reason: 'too_large') ||
  RcRemoteException(reason: 'too_large') => l10n.clipboardTooLarge,
  LocalClipboardException() => l10n.clipboardLocalFailed,
  RcRemoteException(reason: 'clipboard_not_allowed') => l10n.clipboardRemoteOff,
  _ => describeActionError(l10n, e),
};

/// Ajan pano metotlarını tanıyor mu (Faz 11 öncesi ajanda kutu ve düğme görünmez).
bool hasClipboard(Capabilities? caps) =>
    caps != null &&
    (caps.of(Cap.clipboardRead) != CapabilityState.unsupported ||
        caps.of(Cap.clipboardWrite) != CapabilityState.unsupported);

/// Süren pano aktarımı var mı; aynı anda tek aktarım yapılır.
class ClipboardBusy extends Notifier<bool> {
  @override
  bool build() => false;

  /// Aktarım sürüyorsa false döner.
  bool begin() {
    if (state) return false;
    return state = true;
  }

  void end() => state = false;
}

final clipboardBusyProvider = NotifierProvider<ClipboardBusy, bool>(
  ClipboardBusy.new,
);

/// Bir cihazla pano aktarımı (ADR-0038). Panolar yalnız burada, kullanıcı düğmeye basınca
/// okunur. İletiler metni göstermez.
class ClipboardActions {
  const ClipboardActions(this.context, this.ref, this.deviceId);
  final BuildContext context;
  final WidgetRef ref;
  final String deviceId;

  /// Bu cihazın panosu → karşı cihaz.
  Future<void> send() => _run((s, local, l10n, name) async {
    final text = await _read(
      local.read,
      question: l10n.clipboardSensitiveSend(name),
      empty: l10n.clipboardLocalEmpty,
      l10n: l10n,
    );
    if (text == null) return null;
    await s.setClipboard(text.text!, sensitive: text.sensitive);
    return l10n.clipboardSent(_length(text), name);
  });

  /// Karşı cihazın panosu → bu cihaz.
  Future<void> receive() => _run((s, local, l10n, name) async {
    final text = await _read(
      s.clipboard,
      question: l10n.clipboardSensitiveReceive(name),
      empty: l10n.clipboardRemoteEmpty(name),
      l10n: l10n,
    );
    if (text == null) return null;
    final notified = await local.write(text.text!, sensitive: text.sensitive);
    return notified ? null : l10n.clipboardReceived(_length(text));
  });

  int _length(ClipboardContent c) => c.text!.characters.length;

  /// Panoyu okur; hassassa önce sorar. Kullanıcı vazgeçerse null.
  Future<ClipboardContent?> _read(
    Future<ClipboardContent> Function({bool allowSensitive}) read, {
    required String question,
    required String empty,
    required RcLocalizations l10n,
  }) async {
    var c = await read();
    if (c.needsConsent) {
      if (!context.mounted) return null;
      final ok = await confirmDialog(
        context,
        title: l10n.clipboardSensitiveTitle,
        body: question,
        confirmLabel: l10n.clipboardTransfer,
        cancelLabel: l10n.back,
      );
      if (!ok) return null;
      c = await read(allowSensitive: true);
    }
    final text = normalizeClipboardText(c.text ?? '');
    if (text.isEmpty) throw _Message(empty);
    if (!clipboardTextFits(text)) throw _Message(l10n.clipboardTooLarge);
    return ClipboardContent(text: text, sensitive: c.sensitive);
  }

  Future<void> _run(
    Future<String?> Function(
      AgentSession s,
      LocalClipboard local,
      RcLocalizations l10n,
      String name,
    )
    transfer,
  ) async {
    // Sayfa aktarım sürerken kapanabilir: gerekenler baştan alınır.
    final busy = ref.read(clipboardBusyProvider.notifier);
    final local = ref.read(localClipboardProvider);
    final session = ref.read(agentSessionProvider(deviceId)).value;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = RcLocalizations.of(context);
    if (!busy.begin()) return;
    String? message;
    try {
      message = session == null
          ? l10n.errClosed
          : await transfer(session, local, l10n, session.info.deviceName);
    } on _Message catch (m) {
      message = m.text;
    } catch (e) {
      message = describeClipboardError(l10n, e);
    } finally {
      busy.end();
    }
    if (message == null || messenger == null || !messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Message implements Exception {
  const _Message(this.text);
  final String text;
}

/// Genel bakıştaki **Pano** kutusu: Gönder ve Al. Android hedefinde Al yerine nedeni yazar.
class ClipboardBox extends ConsumerWidget {
  const ClipboardBox({
    super.key,
    required this.deviceId,
    required this.caps,
    this.showIcon = true,
  });

  /// PC'deki canlı kutularda simge yoktur.
  final bool showIcon;
  final String deviceId;
  final Capabilities caps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = RcLocalizations.of(context);
    final read = caps.of(Cap.clipboardRead);
    final write = caps.of(Cap.clipboardWrite);
    const available = CapabilityState.available;
    if (read != available && write != available) {
      final state = write == CapabilityState.unsupported ? read : write;
      return RcBox(
        icon: Icons.content_paste,
        title: l10n.clipboardTitle,
        disabledReason: state == CapabilityState.noPermission
            ? l10n.clipboardRemoteOff
            : capabilityReason(l10n, state),
      );
    }
    final c = RcColors.of(context);
    final name =
        ref.watch(agentSessionProvider(deviceId)).value?.info.deviceName ?? '';
    final busy = ref.watch(clipboardBusyProvider);
    final act = ClipboardActions(context, ref, deviceId);
    Widget button(
      IconData icon,
      String label,
      String semantics,
      VoidCallback run,
    ) => FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: c.raised,
        foregroundColor: c.ink,
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      onPressed: busy ? null : run,
      icon: Icon(icon, size: 18),
      label: Text(label, semanticsLabel: semantics),
    );
    return RcBox(
      icon: showIcon ? Icons.content_paste : null,
      title: l10n.clipboardTitle,
      subtitle: read == CapabilityState.unsupported
          ? l10n.clipboardHintSendOnly
          : l10n.clipboardHint,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (write == available)
              button(
                Icons.upload,
                l10n.clipboardSend,
                l10n.clipboardSendTo(name),
                act.send,
              ),
            if (read == available)
              button(
                Icons.download,
                l10n.clipboardReceive,
                l10n.clipboardReceiveFrom(name),
                act.receive,
              ),
          ],
        ),
      ),
    );
  }
}
