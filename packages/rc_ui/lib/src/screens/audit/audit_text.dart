import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';

String auditResultText(RcLocalizations l10n, AuditResult r) => switch (r) {
  AuditResult.allowed => l10n.auditAllowed,
  AuditResult.denied => l10n.auditDenied,
  AuditResult.failed => l10n.auditFailed,
};

/// İşlemin Türkçe adı; bu sürümün tanımadığı işlem metot adıyla görünür.
String auditActionText(RcLocalizations l10n, String action) => switch (action) {
  'elevation.begin' => l10n.auditElevationBegin,
  'elevation.end' => l10n.auditElevationEnd,
  'admin.settings.set' => l10n.auditSettings,
  'admin.pairing.start' => l10n.auditPairing,
  'admin.devices.revoke' => l10n.auditRevoke,
  'admin.automations.save' => l10n.auditAutomationSave,
  'admin.automations.remove' => l10n.auditAutomationRemove,
  'audit.list' => l10n.auditRead,
  'audit.verify' => l10n.auditVerified,
  _ => action,
};

String? auditDetailText(RcLocalizations l10n, AuditEntry e) =>
    switch (e.detail) {
      null => null,
      'admin_required' => l10n.auditWhyAdmin,
      'bad_password' => l10n.auditWhyPassword,
      'locked_out' => l10n.auditWhyLocked,
      'rejected' => l10n.elevationRejected,
      'timeout' => l10n.elevationTimeout,
      'no_session' => l10n.elevationNoSession,
      'password' => l10n.elevationMethodPassword,
      'prompt' => l10n.elevationMethodPrompt,
      'idle' => l10n.auditWhyIdle,
      'ended' => l10n.auditWhyEnded,
      'disconnected' => l10n.auditWhyDisconnected,
      'revoked' => l10n.auditWhyRevoked,
      'user_changed' => l10n.auditWhyUserChanged,
      final d => d,
    };

String auditProblemText(RcLocalizations l10n, AuditProblem p) =>
    switch (p.kind) {
      AuditProblemKind.changed => l10n.auditProblemChanged(p.from),
      AuditProblemKind.missing when p.from == p.to =>
        l10n.auditProblemMissingOne(p.from),
      AuditProblemKind.missing => l10n.auditProblemMissing(p.from, p.to),
      AuditProblemKind.rewritten => l10n.auditProblemRewritten,
      AuditProblemKind.unknown => l10n.auditProblemUnknown,
    };
