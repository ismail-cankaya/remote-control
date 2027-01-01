import 'package:rc_core/rc_core.dart';

import '../l10n/rc_localizations.dart';
import '../screens/error_text.dart';
import 'support_call.dart';

/// Ortamın yönetici tarafındaki adı.
String mediumName(RcLocalizations l10n, String wire) => switch (wire) {
  'pcMic' => l10n.callReceive,
  'adminMic' => l10n.callSend,
  'pcCam' => l10n.callVideoReceive,
  'adminCam' => l10n.callVideoSend,
  _ => wire,
};

String mediaNames(RcLocalizations l10n, Iterable<SupportMedium> media) =>
    media.map((m) => mediumName(l10n, m.name)).join(', ');

/// Kabulü beklenen, kabul edilmeyen ve açılamayan ortamlar; yoksa boş.
List<String> callNotes(RcLocalizations l10n, SupportCall c) => [
  if (c.adding.isNotEmpty)
    switch (c.addingIn) {
      final n? => l10n.callAddingSoon(n, mediaNames(l10n, c.adding)),
      null => l10n.callAdding(mediaNames(l10n, c.adding)),
    },
  if (c.declined.isNotEmpty) l10n.callDeclined(mediaNames(l10n, c.declined)),
  if (c.failed.isNotEmpty) l10n.callFailed(mediaNames(l10n, c.failed)),
];

String callStateText(RcLocalizations l10n, SupportCall c) => switch (c.state) {
  SupportState.opening when c.startsIn != null => l10n.callStarting(
    c.startsIn!,
  ),
  SupportState.asking => l10n.callAsking,
  SupportState.opening => l10n.callOpening,
  SupportState.connecting => l10n.callConnecting,
  SupportState.active => l10n.callActive,
};

String callEndText(RcLocalizations l10n, SupportEnd e) => switch (e) {
  SupportEnd.rejected => l10n.callEndRejected,
  SupportEnd.timeout => l10n.callEndTimeout,
  SupportEnd.locked => l10n.callEndLocked,
  SupportEnd.userEnded => l10n.callEndUser,
  SupportEnd.adminEnded => l10n.callEndAdmin,
  SupportEnd.indicatorFailed => l10n.callEndIndicator,
  SupportEnd.indicatorLost => l10n.callEndIndicatorLost,
  SupportEnd.noApp => l10n.callEndNoApp,
  SupportEnd.appClosed => l10n.callEndAppClosed,
  SupportEnd.mediaFailed => l10n.callEndMedia,
  SupportEnd.connectFailed => l10n.callEndConnect,
  SupportEnd.connection => l10n.callEndConnection,
  SupportEnd.adminRequired => l10n.callEndAdminMode,
  SupportEnd.stopped || SupportEnd.error => l10n.callEndOther,
};

/// Görüşme isteğinin hatası.
String describeCallError(RcLocalizations l10n, Object e) => switch (e) {
  SupportPermitException(:final permit) => switch (permit) {
    SupportPermit.cameraDenied => l10n.callCameraDenied,
    SupportPermit.cameraBusy => l10n.callCameraBusy,
    _ => l10n.callMicDenied,
  },
  RcRemoteException(reason: 'cooldown', retryAfter: final int n) =>
    l10n.callCooldown(n),
  _ => describeActionError(l10n, e),
};

/// Görüşmenin süresi: `4:05`, `1:02:03`.
String callClock(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  final s = two(d.inSeconds % 60);
  return d.inHours > 0
      ? '${d.inHours}:${two(d.inMinutes % 60)}:$s'
      : '${d.inMinutes}:$s';
}
