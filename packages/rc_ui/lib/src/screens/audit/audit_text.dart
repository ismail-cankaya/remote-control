import 'package:rc_core/rc_core.dart';

import '../../l10n/rc_localizations.dart';
import '../../support/call_text.dart';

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
  'power.shutdown' => l10n.auditShutdown,
  'power.restart' => l10n.auditRestart,
  'power.cancel' => l10n.auditPowerCancel,
  'power.sleep' => l10n.auditSleep,
  'power.hibernate' => l10n.auditHibernate,
  'power.logoff' => l10n.auditLogoff,
  'power.lock' => l10n.auditLock,
  'process.kill' => l10n.auditKill,
  'app.launch' => l10n.auditLaunch,
  'window.close' => l10n.auditWindowClose,
  'clipboard.get' => l10n.auditClipRead,
  'clipboard.set' => l10n.auditClipWrite,
  'fs.mkdir' => l10n.auditMkdir,
  'fs.rename' => l10n.auditRename,
  'fs.delete' => l10n.auditDelete,
  'screen.start' => l10n.auditScreen,
  'screen.record' => l10n.auditScreenRecord,
  'message.send' => l10n.auditMessage,
  'support.request' => l10n.auditCallRequest,
  'support.accept' => l10n.auditCallAccept,
  'support.add' => l10n.auditCallAdd,
  'support.close' => l10n.auditCallClose,
  'support.end' => l10n.auditCallEnd,
  'gamepad.start' => l10n.auditPad,
  'clipboard.image' => l10n.auditClipRead,
  'clipboard.setImage' => l10n.auditClipWrite,
  'balance.save' => l10n.auditBalanceSave,
  'balance.remove' => l10n.auditBalanceRemove,
  'balance.skip' => l10n.auditBalanceSkip,
  'balance.align' => l10n.auditBalanceAlign,
  'balance.hours' => l10n.auditBalanceHours,
  'balance.exempt' => l10n.auditBalanceExempt,
  'balance.ask' => l10n.auditBalanceAsk,
  'balance.answer' => l10n.auditBalanceAnswer,
  'balance.reached' => l10n.auditBalanceReached,
  'balance.clock' => l10n.auditBalanceClock,
  'balance.share' => l10n.auditBalanceShare,
  'balance.password' => l10n.auditBalancePassword,
  'balance.unlock' => l10n.auditBalanceUnlock,
  'balance.holidays' => l10n.auditBalanceHolidays,
  'balance.kidSave' => l10n.auditBalanceKidSave,
  'balance.kidRemove' => l10n.auditBalanceKidRemove,
  'balance.profile' => l10n.auditBalanceProfile,
  'balance.childOnly' => l10n.auditBalanceChildOnly,
  'balance.childOn' => l10n.auditBalanceChildOn,
  'balance.childOff' => l10n.auditBalanceChildOff,
  'balance.off' => l10n.auditBalanceOff,
  'balance.newAccount' => l10n.auditBalanceNewAccount,
  'balance.gate' || 'balance.gateApp' => l10n.auditBalanceGate,
  'balance.appAnswer' => l10n.auditBalanceAppAnswer,
  'balance.category' => l10n.auditBalanceCategory,
  'balance.homework' => l10n.auditBalanceHomework,
  'balance.taskSave' => l10n.auditBalanceTaskSave,
  'balance.taskRemove' => l10n.auditBalanceTaskRemove,
  'balance.taskAnswer' => l10n.auditBalanceTaskAnswer,
  'balance.breaks' => l10n.auditBalanceBreaks,
  'balance.quick' => l10n.auditBalanceQuick,
  'balance.quickKey' => l10n.auditBalanceQuickKey,
  'balance.shadeClosed' => l10n.auditBalanceShadeClosed,
  _ => action,
};

String? auditDetailText(RcLocalizations l10n, AuditEntry e) =>
    switch (e.detail) {
      null => null,
      final d when e.action == 'support.end' => callEndText(
        l10n,
        SupportEnd.parse(d),
      ),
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
      'account' => l10n.auditByAccount,
      'parent' => l10n.auditByParent,
      'blank_password' => l10n.auditWhyBlank,
      'account_required' => l10n.auditWhyAccount,
      'not_admin' => l10n.auditWhyNotAdmin,
      'limited' => l10n.auditWhyLimited,
      final d
          when e.action == 'support.accept' || e.action == 'support.close' =>
        d.split(',').map((s) => mediumName(l10n, s)).join(', '),
      final d when e.action == 'admin.settings.set' =>
        d.split(',').map((s) => _settingName(l10n, s)).join(', '),
      final d => d,
    };

String _settingName(RcLocalizations l10n, String s) => switch (s) {
  'elevationMethod' => l10n.elevationMethodSection,
  'elevationIdleMinutes' => l10n.elevationIdle,
  'allowHiddenIndicator' => l10n.allowHiddenIndicator,
  'allowSas' => l10n.allowSas,
  'allowClipboard' => l10n.allowClipboard,
  'allowAudio' => l10n.allowAudio,
  'allowBluetooth' => l10n.allowBluetooth,
  'strictMode' => l10n.strictMode,
  _ => s,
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
