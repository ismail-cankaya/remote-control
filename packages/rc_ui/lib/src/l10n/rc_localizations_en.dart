// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'rc_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class RcLocalizationsEn extends RcLocalizations {
  RcLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Remote Control';

  @override
  String get devicesTitle => 'Devices';

  @override
  String get devicesEmpty => 'No paired devices yet';

  @override
  String get discoveredSection => 'Found on the network';

  @override
  String get addDevice => 'Add device';

  @override
  String get hostLabel => 'IP address';

  @override
  String get portLabel => 'Port';

  @override
  String get codeLabel => 'Pairing code';

  @override
  String get codeHint =>
      'The 6-digit code shown on the PC under \"Settings → This device\"';

  @override
  String get connect => 'Connect';

  @override
  String get scanQr => 'Scan QR code';

  @override
  String get hostRequired => 'Address is required';

  @override
  String get portInvalid => 'Port must be between 1 and 65535';

  @override
  String get codeInvalid => 'The code must have 6 digits';

  @override
  String get sasTitle => 'Verification code';

  @override
  String get sasBody =>
      'Approve if the code matches the one on the PC. If not, cancel, someone may be interfering.';

  @override
  String get sasMatch => 'Codes match';

  @override
  String get cancel => 'Cancel';

  @override
  String get waitingForPc => 'Waiting for approval on the PC…';

  @override
  String get deviceName => 'Device name';

  @override
  String get osVersion => 'Operating system';

  @override
  String get appVersion => 'App version';

  @override
  String get address => 'Address';

  @override
  String get retry => 'Try again';

  @override
  String get removeDevice => 'Remove device';

  @override
  String get errUnreachable =>
      'Couldn\'t reach the device. Check that it\'s on and on the same network or VPN.';

  @override
  String get errIdentityChanged =>
      'Not connected because the device\'s identity changed. Remove the device and pair it again.';

  @override
  String get errRevoked =>
      'Pairing with this device was revoked. Remove the device and pair it again.';

  @override
  String get errCommitment =>
      'The security check failed, someone may be interfering. Pair again on a network you trust.';

  @override
  String get errRejected =>
      'Pairing was declined or the code expired. Create a new code on the device and try again.';

  @override
  String get errBusy =>
      'The device is busy with another pairing. Wait a moment and try again.';

  @override
  String get errTimeout =>
      'The device didn\'t respond in time. Check your connection and try again.';

  @override
  String get errClosed => 'The connection was lost. Try reconnecting.';

  @override
  String get errInvalidQr =>
      'Invalid QR code. Scan the code on the device\'s pairing screen.';

  @override
  String get errUnexpected =>
      'Something went wrong. Try again, and restart the app if it keeps happening.';

  @override
  String errWrongCode(int remaining) {
    return 'Wrong code. Attempts left: $remaining';
  }

  @override
  String get thisDeviceTitle => 'This device';

  @override
  String get pairNewDevice => 'Pair a new device';

  @override
  String get pairingInstructions =>
      'Tap \"Add device\" on the phone and scan the QR code. You can also enter the IP address and the code below by hand.';

  @override
  String get stopPairing => 'Stop pairing';

  @override
  String get sasApproveTitle => 'Is it the same as the code on the phone?';

  @override
  String get approve => 'Approve';

  @override
  String get reject => 'Decline';

  @override
  String get revokeAccess => 'Revoke';

  @override
  String get back => 'Cancel';

  @override
  String get serviceUnavailable =>
      'Couldn\'t connect to the background service. Restart the PC, and reinstall the app if that doesn\'t help.';

  @override
  String get serviceRetry => 'Try again';

  @override
  String get pairingFailed => 'Pairing couldn\'t be completed';

  @override
  String get noPairedClients => 'No paired controllers';

  @override
  String get pairingExpired => 'The code has expired';

  @override
  String pairingCodeValid(String time) {
    return 'Code valid for $time';
  }

  @override
  String sasApproveBody(String clientName) {
    return '$clientName wants to connect. Approve if the codes match, decline if they don\'t.';
  }

  @override
  String revokeConfirm(String name) {
    return 'Revoke access for $name? You\'ll need to pair it again to reconnect.';
  }

  @override
  String pairingCompleted(String name) {
    return '$name is paired';
  }

  @override
  String lastSeen(String time) {
    return 'Last seen: $time';
  }

  @override
  String get panelProcessesTab => 'Processes';

  @override
  String get powerSection => 'Power';

  @override
  String get actionShutdown => 'Shut down';

  @override
  String get actionRestart => 'Restart';

  @override
  String get actionSleep => 'Sleep';

  @override
  String get actionHibernate => 'Hibernate';

  @override
  String get actionLogoff => 'Sign out';

  @override
  String get actionLock => 'Lock';

  @override
  String get capNoSession => 'No one is signed in';

  @override
  String get capUnsupported => 'Not available on this computer';

  @override
  String get confirmShutdownTitle => 'Shut down the computer?';

  @override
  String get confirmRestartTitle => 'Restart the computer?';

  @override
  String get delayNow => 'Now';

  @override
  String get delay30s => 'In 30 sec';

  @override
  String get delay1m => 'In 1 min';

  @override
  String get delay5m => 'In 5 min';

  @override
  String get forceCloseApps => 'Force open apps to close';

  @override
  String get forceCloseAppsHint =>
      'Unsaved work will be lost. If you leave this off, an open app may stop the shutdown.';

  @override
  String get confirmSleepTitle => 'Put the computer to sleep?';

  @override
  String get confirmHibernateTitle => 'Hibernate the computer?';

  @override
  String get cannotWakeWarning =>
      'You can\'t wake the computer from the phone. You\'ll have to go to it to turn it on.';

  @override
  String get confirmLogoffTitle => 'Sign out?';

  @override
  String pendingShutdown(String time) {
    return 'The computer will shut down at $time';
  }

  @override
  String pendingRestart(String time) {
    return 'The computer will restart at $time';
  }

  @override
  String get cancelShutdown => 'Cancel it';

  @override
  String get shutdownScheduled => 'Shutdown scheduled';

  @override
  String get restartScheduled => 'Restart scheduled';

  @override
  String get shutdownCancelled => 'Shutdown cancelled';

  @override
  String get nothingToCancel => 'There is no shutdown to cancel';

  @override
  String get sleepStarted => 'The computer is going to sleep';

  @override
  String get hibernateStarted => 'The computer is hibernating';

  @override
  String get logoffStarted => 'Signing out';

  @override
  String get lockedDone => 'Computer locked';

  @override
  String get audioSection => 'Sound';

  @override
  String get muteAudio => 'Mute';

  @override
  String get unmuteAudio => 'Unmute';

  @override
  String get mediaPrevious => 'Previous';

  @override
  String get mediaPlayPause => 'Play/Pause';

  @override
  String get mediaNext => 'Next';

  @override
  String get mediaStop => 'Stop';

  @override
  String get systemSection => 'System';

  @override
  String get cpuLabel => 'Processor';

  @override
  String get memoryLabel => 'Memory';

  @override
  String get uptimeLabel => 'Uptime';

  @override
  String get batteryLabel => 'Battery';

  @override
  String get activeWindowLabel => 'Active window';

  @override
  String cpuCores(int cores) {
    return '$cores cores';
  }

  @override
  String usedOfTotal(String used, String total) {
    return '$used / $total';
  }

  @override
  String freeOfTotal(String free, String total) {
    return '$free free / $total';
  }

  @override
  String networkRates(String rx, String tx) {
    return '↓ $rx/s · ↑ $tx/s';
  }

  @override
  String batteryCharging(int percent) {
    return '$percent% · charging';
  }

  @override
  String batteryLevel(int percent) {
    return '$percent%';
  }

  @override
  String uptimeDays(int days, int hours) {
    return '$days d $hours h';
  }

  @override
  String uptimeHours(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String uptimeMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String reconnectingAttempt(int n) {
    return 'Reconnecting… Attempt $n';
  }

  @override
  String get screenReconnecting => 'Connection lost, reconnecting…';

  @override
  String get screenInterrupted => 'The stream was interrupted';

  @override
  String get screenRestart => 'Restart';

  @override
  String get retryNow => 'Try now';

  @override
  String get reconnect => 'Reconnect';

  @override
  String removeDeviceConfirm(String name) {
    return 'Remove $name? You\'ll need to pair it again to use it.';
  }

  @override
  String get removeAction => 'Remove';

  @override
  String get errPairingFailed =>
      'Pairing didn\'t finish. Try again, and update both apps if it keeps happening.';

  @override
  String get errNotPaired =>
      'The device no longer knows this controller. Remove the device and pair it again.';

  @override
  String get errVersion =>
      'The versions on the two devices don\'t match. Update both.';

  @override
  String get errBadRequest =>
      'The device didn\'t understand the request. Update both apps.';

  @override
  String get errPermission =>
      'The device didn\'t allow this. Give the permission on the device and try again.';

  @override
  String get errNotFound =>
      'Not found on the device, it may have been deleted or moved. Refresh the list.';

  @override
  String get errConflict =>
      'An item with the same name exists or something else is running. Wait a moment and try again.';

  @override
  String get errUnavailable =>
      'The device can\'t do this right now. Try again in a moment.';

  @override
  String get errNoSession =>
      'No one is signed in on the PC. Sign in on the PC first.';

  @override
  String get errInternal =>
      'Something went wrong on the device. Try again, and restart the app there if it keeps happening.';

  @override
  String get errProtocol =>
      'Couldn\'t understand the device\'s answer. Update both apps.';

  @override
  String get clientNameHint => 'Devices you connect to show you by this name.';

  @override
  String get save => 'Save';

  @override
  String get refresh => 'Refresh';

  @override
  String get searchProcesses => 'Search processes';

  @override
  String get sortByCpu => 'Processor';

  @override
  String get sortByMemory => 'Memory';

  @override
  String get noMatchingProcess => 'No matching process';

  @override
  String processDetail(int pid, String cpu, String memory) {
    return 'PID $pid · $cpu% · $memory';
  }

  @override
  String get killProcess => 'End';

  @override
  String confirmKillTitle(String name) {
    return 'End $name?';
  }

  @override
  String get confirmKillBody => 'Unsaved work may be lost.';

  @override
  String get processKilled => 'Process ended';

  @override
  String get panelFilesTab => 'Files';

  @override
  String get filesRoots => 'This computer';

  @override
  String get filesUp => 'Parent folder';

  @override
  String get filesSort => 'Sort';

  @override
  String get filesSortName => 'By name';

  @override
  String get filesSortSize => 'By size';

  @override
  String get filesSortDate => 'By date';

  @override
  String get filesNewFolder => 'New folder';

  @override
  String get filesCreate => 'Create';

  @override
  String get filesRename => 'Rename';

  @override
  String get filesSave => 'Save';

  @override
  String get filesDelete => 'Delete';

  @override
  String get filesSearch => 'Search';

  @override
  String filesSearchIn(String folder) {
    return 'Search in $folder';
  }

  @override
  String get filesSearchHint => 'Type the file name or part of it.';

  @override
  String get filesSearching => 'Searching… Takes up to 20 seconds.';

  @override
  String get filesSearchNone => 'No matching file or folder';

  @override
  String get filesSearchNoneSoFar =>
      'The search ran out of time and found nothing. Search inside a folder.';

  @override
  String get filesSearchMore =>
      'Too many results. Type a longer part of the name or search inside a folder.';

  @override
  String get filesOpenFolder => 'Open its folder';

  @override
  String get filesDownloadFolder => 'Download folder';

  @override
  String get transferListing => 'Listing files';

  @override
  String transferFolderFiles(int done, int total) {
    return '$done / $total files';
  }

  @override
  String transferFolderSkipped(int count) {
    return '$count items skipped';
  }

  @override
  String transferFolderListCut(String folder) {
    return '“$folder” has too many items. Nothing was downloaded.';
  }

  @override
  String transferFolderTooBig(String max) {
    return 'The folder has more than $max files. Download its subfolders one by one.';
  }

  @override
  String get filesDownload => 'Download';

  @override
  String get filesName => 'Name';

  @override
  String get filesNameEmpty => 'The name can\'t be empty';

  @override
  String get filesNameInvalid =>
      'The name can\'t contain these characters: \\ / : * ? \" < > |';

  @override
  String get filesNameTrailing =>
      'The name can\'t end with a period or a space';

  @override
  String filesConfirmDeleteOne(String name) {
    return 'Delete “$name”?';
  }

  @override
  String filesConfirmDeleteMany(int count) {
    return 'Delete $count items?';
  }

  @override
  String get filesDeleteToBin => 'Items are moved to the PC\'s Recycle Bin.';

  @override
  String get filesPermanentTitle => 'Will be deleted permanently';

  @override
  String get filesPermanentBody =>
      'The Recycle Bin can\'t be used because no one is signed in on the PC. Items are deleted for good and you can\'t get them back.';

  @override
  String get filesPermanentAction => 'Delete permanently';

  @override
  String get filesDeleted => 'Deleted';

  @override
  String get filesDeleteFailedTitle => 'Some items couldn\'t be deleted';

  @override
  String get filesOk => 'OK';

  @override
  String filesSelected(int count) {
    return '$count selected';
  }

  @override
  String get filesDeleteSelected => 'Delete selected';

  @override
  String get filesClearSelection => 'Clear selection';

  @override
  String get filesTruncated =>
      'The folder has too many items. Showing the first 10,000.';

  @override
  String get filesEmpty => 'The folder is empty';

  @override
  String get filesFolderCreated => 'Folder created';

  @override
  String get filesRenamed => 'Renamed';

  @override
  String filesDriveSpace(String free, String total) {
    return '$free free / $total';
  }

  @override
  String get filesErrPermission => 'You don\'t have access to this folder';

  @override
  String get filesErrNotFound => 'Folder not found';

  @override
  String get filesCodePermission => 'Access denied';

  @override
  String get filesCodeNotFound => 'Not found';

  @override
  String get filesCodeUnavailable => 'Not possible right now';

  @override
  String get filesCodeOther => 'Couldn\'t delete';

  @override
  String get filesUpload => 'Upload';

  @override
  String get transfersTitle => 'Transfers';

  @override
  String get transfersEmpty => 'No transfers';

  @override
  String get transfersClear => 'Clear finished';

  @override
  String get transferQueued => 'Waiting';

  @override
  String get transferRunning => 'In progress';

  @override
  String get transferPaused => 'Paused';

  @override
  String get transferDone => 'Completed';

  @override
  String get transferFailed => 'Error';

  @override
  String get transferResume => 'Resume';

  @override
  String get transferRetry => 'Try again';

  @override
  String get transferRemove => 'Remove';

  @override
  String get transferOverwrite => 'Overwrite';

  @override
  String get transferSkip => 'Skip';

  @override
  String get transferConflict => 'A file with this name exists on the PC';

  @override
  String get transferRestarted =>
      'Downloaded again from the start because the file changed on the PC';

  @override
  String transferSavedTo(String path) {
    return 'Saved: $path';
  }

  @override
  String transferAdded(String name) {
    return '$name was added to transfers';
  }

  @override
  String transferAddedMany(int count) {
    return '$count files were added to transfers';
  }

  @override
  String transferProgress(String done, String total) {
    return '$done / $total';
  }

  @override
  String get confirmKillShellBody =>
      'The desktop and taskbar will close, and you may have to go to the PC to bring them back. Unsaved work may be lost.';

  @override
  String get permissionsTitle => 'Permissions';

  @override
  String permissionsEntrySubtitle(int granted, int total) {
    return '$granted/$total granted';
  }

  @override
  String get permissionGranted => 'Granted';

  @override
  String get permissionGrant => 'Grant';

  @override
  String get permAccessibility => 'Accessibility service';

  @override
  String get permAccessibilityHint =>
      'Needed for Back, Home, recent apps and locking. It doesn\'t read your screen.';

  @override
  String get permAllFiles => 'Access to all files';

  @override
  String get permAllFilesHint =>
      'Needed to open the phone\'s files from the computer.';

  @override
  String get permNotificationPolicy => 'Do Not Disturb access';

  @override
  String get permNotificationPolicyHint =>
      'Needed to silence the phone from the computer.';

  @override
  String get permBatteryOptimization => 'Unrestricted battery use';

  @override
  String get permBatteryOptimizationHint =>
      'Needed so the connection stays on when the screen is off.';

  @override
  String get permNotifications => 'Notifications';

  @override
  String get permNotificationsHint =>
      'Shows a Stop button in a notification while remote control is on.';

  @override
  String get agentSwitchTitle => 'Allow remote control of this phone';

  @override
  String agentRunning(int connections) {
    String _temp0 = intl.Intl.pluralLogic(
      connections,
      locale: localeName,
      other: 'On · $connections connected devices',
      one: 'On · 1 connected device',
    );
    return '$_temp0';
  }

  @override
  String get agentStopped => 'Off';

  @override
  String get capNoPermission => 'Not permitted on the phone';

  @override
  String get modelLabel => 'Model';

  @override
  String get batteryHealthGood => 'Good';

  @override
  String get batteryHealthOverheat => 'Overheated';

  @override
  String get batteryHealthDead => 'Faulty';

  @override
  String get batteryHealthOverVoltage => 'Over-voltage';

  @override
  String get batteryHealthCold => 'Cold';

  @override
  String get batteryHealthUnknown => 'Unknown';

  @override
  String get androidSection => 'Phone';

  @override
  String get androidNoAccessibility =>
      'Accessibility permission isn\'t granted on the phone';

  @override
  String get androidNoNotificationPolicy =>
      'Do Not Disturb access isn\'t granted on the phone';

  @override
  String get gaBack => 'Back';

  @override
  String get gaHome => 'Home';

  @override
  String get gaRecents => 'Recent apps';

  @override
  String get gaNotifications => 'Notifications';

  @override
  String get gaQuickSettings => 'Quick settings';

  @override
  String get gaPowerDialog => 'Power menu';

  @override
  String get gaLockScreen => 'Lock screen';

  @override
  String get streamMedia => 'Media';

  @override
  String get streamRing => 'Ringtone';

  @override
  String get streamNotification => 'Notification';

  @override
  String get streamAlarm => 'Alarm';

  @override
  String get streamCall => 'Call';

  @override
  String get ringerNormal => 'Normal';

  @override
  String get ringerVibrate => 'Vibrate';

  @override
  String get ringerSilent => 'Silent';

  @override
  String get ringerLabel => 'Ringer mode';

  @override
  String get filesNoBinBody =>
      'This device has no recycle bin. Items are deleted for good and you can\'t get them back.';

  @override
  String get filesPermanentNoBinBody =>
      'Items are deleted for good and you can\'t get them back.';

  @override
  String get panelScreenTab => 'Screen';

  @override
  String screenMonitorLabel(int n, int width, int height) {
    return 'Monitor $n · $width×$height';
  }

  @override
  String get screenPrimary => 'primary';

  @override
  String get screenMonitor => 'Monitor';

  @override
  String get screenQuality => 'Quality';

  @override
  String get screenQualityLow => 'Low';

  @override
  String get screenQualityMedium => 'Medium';

  @override
  String get screenQualityHigh => 'High';

  @override
  String get screenStart => 'Start streaming';

  @override
  String get screenStop => 'Stop';

  @override
  String get screenConnecting => 'Connecting…';

  @override
  String screenStats(int fps, int ms) {
    return '$fps fps · $ms ms';
  }

  @override
  String get screenModeDirect => 'Direct';

  @override
  String get screenModeTouchpad => 'Touchpad';

  @override
  String get screenKeyboard => 'Keyboard';

  @override
  String get screenTabHint =>
      'See the PC\'s screen and use its mouse and keyboard from here.';

  @override
  String get screenSecureDesktop =>
      'The PC is showing the lock screen or an admin prompt. Admin approval is needed to see it.';

  @override
  String get screenElevationNeeded => 'Approval needed for admin control';

  @override
  String get screenElevatedWindow =>
      'The window in front runs as administrator. Approval is needed to control it.';

  @override
  String get screenElevate => 'Approve';

  @override
  String get adminMode => 'Admin Mode';

  @override
  String get adminModeHint => 'Needed for protected actions and admin windows';

  @override
  String get adminModeLocalHint =>
      'Needed to change these settings and pairings';

  @override
  String adminModeMinutesLeft(int n) {
    return 'On. Closes after $n min of inactivity';
  }

  @override
  String adminModeSecondsLeft(int n) {
    return 'On. Closes after $n sec of inactivity';
  }

  @override
  String get adminModeEndedStream => 'Admin Mode closed. The stream continues';

  @override
  String get auditTitle => 'Audit log';

  @override
  String get auditRefresh => 'Refresh and verify';

  @override
  String get auditOlder => 'Show older';

  @override
  String get auditEmpty => 'No entries';

  @override
  String get auditEnd => 'Entries are kept for 180 days';

  @override
  String get auditDevice => 'Device';

  @override
  String get auditAllDevices => 'All devices';

  @override
  String get auditResult => 'Result';

  @override
  String get auditAllResults => 'All results';

  @override
  String get auditAllDates => 'All dates';

  @override
  String get auditClearDates => 'Clear date filter';

  @override
  String get auditAllowed => 'Allowed';

  @override
  String get auditDenied => 'Denied';

  @override
  String get auditFailed => 'Failed';

  @override
  String get auditIntact => 'The log hasn\'t been altered';

  @override
  String auditIntactHint(int n) {
    return '$n entries verified';
  }

  @override
  String get auditTampered => 'The log may have been altered';

  @override
  String get auditAccept => 'I reset the log on purpose';

  @override
  String auditProblemChanged(int id) {
    return 'The content of entry $id was changed.';
  }

  @override
  String auditProblemMissingOne(int id) {
    return 'Entry $id was deleted.';
  }

  @override
  String auditProblemMissing(int from, int to) {
    return 'Entries from $from to $to were deleted.';
  }

  @override
  String get auditProblemRewritten =>
      'The last entry this device saw before is missing from the log or differs.';

  @override
  String get auditProblemUnknown => 'There is an unknown inconsistency.';

  @override
  String get auditElevationBegin => 'Open Admin Mode';

  @override
  String get auditElevationEnd => 'Admin Mode closed';

  @override
  String get auditSettings => 'Change device setting';

  @override
  String get auditPairing => 'Pair new device';

  @override
  String get auditRevoke => 'Remove pairing';

  @override
  String get auditAutomationSave => 'Save automation';

  @override
  String get auditAutomationRemove => 'Delete automation';

  @override
  String get auditRead => 'Read audit log';

  @override
  String get auditVerified => 'Verify audit log';

  @override
  String get auditShutdown => 'Shut down computer';

  @override
  String get auditRestart => 'Restart';

  @override
  String get auditPowerCancel => 'Cancel shutdown';

  @override
  String get auditSleep => 'Sleep';

  @override
  String get auditHibernate => 'Hibernate';

  @override
  String get auditLogoff => 'Sign out';

  @override
  String get auditLock => 'Lock screen';

  @override
  String get auditKill => 'End process';

  @override
  String get auditLaunch => 'Launch app';

  @override
  String get auditWindowClose => 'Close window';

  @override
  String get auditClipRead => 'Read clipboard';

  @override
  String get auditClipWrite => 'Write to clipboard';

  @override
  String get auditMkdir => 'Create folder';

  @override
  String get auditRename => 'Rename';

  @override
  String get auditDelete => 'Delete file';

  @override
  String get auditScreen => 'Start screen stream';

  @override
  String get auditPad => 'Turn on gamepad';

  @override
  String get auditWhyAdmin => 'Admin Mode was off';

  @override
  String get auditWhyPassword => 'Wrong password';

  @override
  String get auditWhyLocked => 'Too many wrong attempts';

  @override
  String get auditWhyIdle => 'Time ran out';

  @override
  String get auditWhyEnded => 'Closed by the user';

  @override
  String get auditWhyDisconnected => 'Connection lost';

  @override
  String get auditWhyRevoked => 'Pairing removed';

  @override
  String get auditWhyUserChanged => 'The Windows user changed';

  @override
  String get strictMode => 'Strict mode';

  @override
  String get strictModeHint => 'Every remote action needs Admin Mode.';

  @override
  String get strictModeRemote =>
      'Strict mode is on for this computer. Turn on Admin Mode to continue.';

  @override
  String get strictModeOnPc => 'Can only be changed on the computer';

  @override
  String get settingOn => 'On';

  @override
  String get settingOff => 'Off';

  @override
  String get adminModeOpen => 'Open Admin Mode';

  @override
  String get screenStopAdmin => 'Ended because Admin Mode closed';

  @override
  String get remotePcSettings => 'Computer settings';

  @override
  String get remotePcSettingsHint => 'Admin Mode is needed to change these.';

  @override
  String get thisDeviceMark => 'This device';

  @override
  String get revokeSelfBody =>
      'This device will no longer be able to manage the computer, and the computer will be removed from the list.';

  @override
  String get elevationIdle => 'Admin Mode duration';

  @override
  String get elevationIdleHint => 'Turns off after this long if you do nothing';

  @override
  String elevationIdleMinutes(int n) {
    return '$n min';
  }

  @override
  String get errAdminRequired => 'Open Admin Mode for this.';

  @override
  String get elevationTitle => 'Admin Mode';

  @override
  String get elevationPasswordBody =>
      'Enter the Windows password of the person signed in on the PC. The password isn\'t saved.';

  @override
  String get elevationPasswordLabel => 'Windows password';

  @override
  String get elevationConfirm => 'Confirm';

  @override
  String elevationBadPassword(int remaining) {
    return 'Wrong password. Attempts left: $remaining';
  }

  @override
  String elevationLockedOut(int minutes, int seconds) {
    return 'Too many wrong attempts. Try again in $minutes min $seconds s.';
  }

  @override
  String get elevationPromptBody =>
      'The person at the PC has to answer \"Yes\".';

  @override
  String elevationWaiting(int seconds) {
    return 'Waiting for approval on the PC… $seconds sec';
  }

  @override
  String get elevationRejected => 'Declined on the PC';

  @override
  String get elevationTimeout => 'No answer on the PC';

  @override
  String get elevationNoSession => 'No one is signed in on the PC';

  @override
  String get screenErrBusy => 'Another screen stream is in progress';

  @override
  String get screenErrUnsupported =>
      'Screen streaming isn\'t available on this computer';

  @override
  String get screenErrEncoder => 'The PC couldn\'t open its video encoder';

  @override
  String get screenStopClient => 'The stream was stopped';

  @override
  String get screenStopConnection => 'Connection lost';

  @override
  String get screenStopIce => 'The video connection was lost';

  @override
  String get screenStopSession => 'The session changed on the PC';

  @override
  String get screenStopHelper => 'The screen helper on the PC closed';

  @override
  String get screenStopPaused =>
      'The stream stopped because the app went to the background';

  @override
  String get screenStopError => 'The stream stopped because of an error';

  @override
  String get elevationMethodSection => 'Admin control approval';

  @override
  String get elevationMethodHint =>
      'Asked before admin windows are controlled remotely.';

  @override
  String get elevationMethodPassword => 'Windows password';

  @override
  String get elevationMethodPasswordHint =>
      'The person connecting enters this PC\'s Windows password';

  @override
  String get elevationMethodPrompt => 'Approval on the PC';

  @override
  String get elevationMethodPromptHint =>
      'The person at the PC approves within 60 seconds';

  @override
  String settingSaveFailed(String error) {
    return 'Couldn\'t save the setting: $error';
  }

  @override
  String get screenCaptureFailed =>
      'Couldn\'t capture the keyboard. System shortcuts work on this PC.';

  @override
  String get screenCaptureStart => 'Capture keyboard';

  @override
  String get screenCaptureStop => 'Release keyboard';

  @override
  String get screenCaptureHint => 'Press right Ctrl to release';

  @override
  String get screenLockPc => 'Lock the remote PC';

  @override
  String get screenSendSas => 'Send Ctrl+Alt+Del';

  @override
  String get errSasNotAllowed =>
      'This is turned off on the other PC. Turn it on there in Settings → Access to this PC.';

  @override
  String get errSasUnsupported =>
      'The version on the other PC doesn\'t support this. Update that PC.';

  @override
  String get allowSas => 'Remote Ctrl+Alt+Del';

  @override
  String get allowSasHint =>
      'Can be sent from another PC. This changes a Windows setting and turning it off restores it.';

  @override
  String get screenSelf => 'This PC can\'t control its own screen.';

  @override
  String get screenFullscreen => 'Full screen';

  @override
  String get screenExitFullscreen => 'Exit full screen';

  @override
  String get screenZoom => 'Zoom';

  @override
  String get screenZoomHide => 'Hide zoom buttons';

  @override
  String get screenZoomIn => 'Zoom in';

  @override
  String get screenZoomOut => 'Zoom out';

  @override
  String get screenZoomFit => 'Fit';

  @override
  String get screenZoomFill => 'Fill';

  @override
  String get screenZoomFollow => 'Follow mouse';

  @override
  String get screenZoomFixed => 'Fixed area';

  @override
  String get screenZoomSelect => 'Select area';

  @override
  String get screenZoomSelectHint => 'Draw a box around the area to enlarge';

  @override
  String get screenZoomFixedNow => 'Switched to fixed area';

  @override
  String screenCursorAway(int screen) {
    return 'The mouse is on screen $screen';
  }

  @override
  String get screenCursorGo => 'Switch to it';

  @override
  String get screenZoomMap => 'Visible area';

  @override
  String get screenKeysHide => 'Hide shortcut keys';

  @override
  String get screenKeysShow => 'Show shortcut keys';

  @override
  String get screenMenu => 'Menu';

  @override
  String get screenAdminConnect => 'Connect as administrator';

  @override
  String get screenAdminConnectHint =>
      'The \"screen is being viewed\" message on the PC turns off. You\'ll be asked to approve when connecting.';

  @override
  String get screenErrIndicatorNotAllowed =>
      'The PC doesn\'t allow hiding this message. Allow it on the PC in Settings → Access to this PC.';

  @override
  String get screenIndicatorHidden => 'The indicator on the PC was turned off';

  @override
  String get allowHiddenIndicator =>
      'Hide the indicator for administrator connections';

  @override
  String get allowHiddenIndicatorHint =>
      'The \"screen is being viewed\" message can be hidden. Every connection is logged.';

  @override
  String get screenShareSection => 'Screen sharing';

  @override
  String get keepSharing => 'Keep screen sharing ready';

  @override
  String get keepSharingHint =>
      'You approve once and aren\'t asked next time. The screen recording icon stays on.';

  @override
  String get autoConsent => 'Approve screen recording automatically';

  @override
  String get autoConsentHint =>
      'When the PC asks for the screen, it\'s approved automatically. The accessibility permission is needed.';

  @override
  String get autoConsentNeedsAccessibility => 'Accessibility permission is off';

  @override
  String screenSettingSaveFailed(String error) {
    return 'Couldn\'t save the setting: $error';
  }

  @override
  String get screenConsentPending => 'Waiting for approval on the phone';

  @override
  String get screenConsentAuto => 'Trying automatic approval…';

  @override
  String get screenErrConsentDenied =>
      'Screen recording was declined on the phone.';

  @override
  String get screenErrConsentTimeout =>
      'Not approved on the phone within 60 seconds.';

  @override
  String get screenStopProjectionRevoked =>
      'Screen sharing was stopped on the phone.';

  @override
  String get androidBack => 'Back';

  @override
  String get androidHome => 'Home';

  @override
  String get androidRecents => 'Recent apps';

  @override
  String get androidNotifications => 'Notifications';

  @override
  String get androidLock => 'Lock';

  @override
  String get sectionOverview => 'Overview';

  @override
  String get sectionKeys => 'Phone buttons';

  @override
  String get sectionAudio => 'Sound and media';

  @override
  String get presenceConnected => 'Connected';

  @override
  String get presenceOnNetwork => 'Visible on the network';

  @override
  String get presenceNotSeen => 'Not visible on the network';

  @override
  String get presenceUnknown => 'Status unknown';

  @override
  String get presenceWifiConnected => 'Connected over Wi-Fi';

  @override
  String get presenceWifi => 'Wi-Fi';

  @override
  String get presenceSearching => 'Searching…';

  @override
  String get presenceUnreachable => 'Unreachable';

  @override
  String get presenceBluetooth => 'Bluetooth';

  @override
  String get presenceBluetoothPaired => 'Not on Wi-Fi, paired over Bluetooth';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsLook => 'Appearance';

  @override
  String get settingsApp => 'App';

  @override
  String get settingsAppHint => 'Name, startup, files';

  @override
  String get settingsConnection => 'Connection';

  @override
  String get settingsConnectionHint => 'Reconnecting, network, address';

  @override
  String get settingsScreen => 'Screen and control';

  @override
  String get settingsScreenHint => 'Quality and control';

  @override
  String settingsDevicesHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paired devices',
      one: '1 paired device',
    );
    return '$_temp0';
  }

  @override
  String get settingsAccessPc => 'Access to this PC';

  @override
  String get settingsAccessPhone => 'Access to this phone';

  @override
  String get settingsAccessPcHint => 'Controllers and admin approval';

  @override
  String get settingsAccessPhoneHint =>
      'Controllers, permissions, screen sharing';

  @override
  String get settingsAbout => 'About';

  @override
  String settingsAboutHint(String version) {
    return 'Version $version';
  }

  @override
  String get goBack => 'Back';

  @override
  String get lookMode => 'Mode';

  @override
  String get lookSystem => 'System';

  @override
  String get lookLight => 'Light';

  @override
  String get lookDark => 'Dark';

  @override
  String get lookTheme => 'Theme';

  @override
  String get themeClassic => 'Classic';

  @override
  String get themeGraphite => 'Graphite';

  @override
  String get themeNight => 'Night';

  @override
  String get themeForest => 'Forest';

  @override
  String get themeAmber => 'Amber';

  @override
  String get menuTitle => 'Menu';

  @override
  String get menuClose => 'Close menu';

  @override
  String get menuPickDevice => 'Pick a device to see what you can do here.';

  @override
  String get lockTitle => 'Settings lock';

  @override
  String get lockOff => 'Off';

  @override
  String get lockWaiting => 'Waiting for approval';

  @override
  String lockOnFor(String names) {
    return 'Locked: $names';
  }

  @override
  String get lockBody =>
      'While the selected account is in use, remote control settings and paired devices can only be changed with the parent password.';

  @override
  String get lockAccounts => 'Which accounts?';

  @override
  String get lockAsk => 'Ask for approval';

  @override
  String lockWaitingBody(String device) {
    return 'Open Remote Control on $device and approve with the parent password. You won\'t be asked again for later changes.';
  }

  @override
  String get lockDenied => 'Not approved, nothing changed';

  @override
  String get lockOther => 'Another device manages this lock';

  @override
  String lockManagedBy(String device) {
    return '$device manages this lock';
  }

  @override
  String get lockManagedByBody =>
      'You can remove the lock from that device, or on the computer with the parent password.';

  @override
  String lockManagerGone(String device) {
    return '$device, which set the lock, is no longer paired. Ask for approval to manage the lock from this device.';
  }

  @override
  String get lockNoAccount => 'No account to lock';

  @override
  String get lockNoAccountBody =>
      'Every account on this computer is an administrator. Create a standard account, or hand over your own account from Digital Balance.';

  @override
  String get lockUnavailable => 'Can\'t reach the device';

  @override
  String get lockOwnHint =>
      'Locks when you hand it over, unlocks when you take it back';

  @override
  String get lockOwnSetup =>
      'Your own account appears here after you tap Hand over in Digital Balance for the first time.';

  @override
  String get lockAdminTitle => 'This account is an administrator';

  @override
  String get lockAdminBody =>
      'The person you hand the computer to can uninstall remote control from this account. For a lock that holds, create a standard account for them.';

  @override
  String get lockAdminSteps =>
      '1. Open Windows Settings → Accounts → Other users → Add account.\n2. Leave the account type as Standard User.\n3. Switch to that account when you hand over the computer.\n4. Select that account on this page.';

  @override
  String lockAskOwn(String account) {
    return '$account locks only while it is handed to someone.';
  }

  @override
  String lockAsking(String device) {
    return '$device is asking for permission';
  }

  @override
  String get lockAskingRow => 'Asking for permission';

  @override
  String get lockPermit => 'Allow 10 min';

  @override
  String get lockPermitHint =>
      'Locked parts open, and lock again when time is up';

  @override
  String lockPermitLeft(String left) {
    return 'Allowed, $left';
  }

  @override
  String get lockPermitEnd => 'End';

  @override
  String get lockCode => 'Recovery code';

  @override
  String get lockCodeMissing =>
      'Opens the lock if the managing device is lost. You haven\'t got one yet.';

  @override
  String get lockCodeSaved => 'Opens the lock if the managing device is lost';

  @override
  String get lockCodeGet => 'Get code';

  @override
  String get lockCodeRenew => 'Renew';

  @override
  String get lockCodeRenewAsk => 'Get a new code?';

  @override
  String get lockCodeRenewBody => 'The old code will stop working.';

  @override
  String get lockCodeWrite => 'Write down the recovery code';

  @override
  String get lockCodeWriteBody =>
      'This code opens the lock if the managing device is lost. It won\'t be shown again.';

  @override
  String get lockCodeDone => 'I wrote it down';

  @override
  String get lockManagers => 'Lock managers';

  @override
  String get lockManagerSelf => 'This device';

  @override
  String get lockManagerAdd => 'Add backup manager';

  @override
  String get lockManagerAddHint =>
      'The device you pick can also give permission and remove the lock';

  @override
  String get lockManagerNone => 'There is no other paired device to add';

  @override
  String lockManagerRemove(String device) {
    return 'Stop $device from managing the lock?';
  }

  @override
  String lockLockedTitle(String device) {
    return '$device locked this section';
  }

  @override
  String get lockRequest => 'Ask for permission';

  @override
  String get lockRequested => 'Permission requested, waiting for an answer';

  @override
  String get lockRefused => 'Permission denied';

  @override
  String get lockTooSoon =>
      'Permission was just denied, ask again a little later';

  @override
  String get lockByPassword => 'Open with parent password';

  @override
  String get lockByCode => 'Remove the lock with the recovery code';

  @override
  String get lockCodeLabel => '12-digit code';

  @override
  String get lockRemoved => 'Lock removed';

  @override
  String get pcAlertLock => 'When permission is asked for the settings lock';

  @override
  String get pcAlertLockSubtitle =>
      'You\'re told if this phone manages the lock';

  @override
  String get auditLockPermit => 'Settings lock permission';

  @override
  String get lockOnPhone => 'Locked';

  @override
  String get lockBodyPhone =>
      'Remote control settings and pairings on this phone change only with your permission.';

  @override
  String lockWaitingPhone(String device) {
    return 'Open Remote Control on $device and approve. Later changes won\'t be asked.';
  }

  @override
  String get lockManagedByPhone =>
      'You can remove the lock from that device, or on the phone with the recovery code.';

  @override
  String get lockPhoneLimits => 'What can\'t the lock prevent?';

  @override
  String get lockPhoneLimitsBody =>
      'The person using the phone can uninstall the app, clear its data or start the phone in safe mode. Android doesn\'t allow blocking these.';

  @override
  String get lockPhoneLost =>
      'We\'ll tell you if the phone can\'t be reached for 24 hours.';

  @override
  String lockLocalPhone(String device) {
    return 'Locked by $device, permission is needed to change settings';
  }

  @override
  String get lockOpen => 'Open';

  @override
  String lockAskTitlePhone(String device) {
    return '$device wants to lock this phone\'s settings';
  }

  @override
  String get lockAskBodyPhone =>
      'If you approve, remote control settings and pairings change only with that device\'s permission.';

  @override
  String get pcAlertLockPhone =>
      'You\'re also told if the phone can\'t be reached for 24 hours';

  @override
  String get capLocked => 'Locked';

  @override
  String get lockFunctions => 'Lock along with the settings';

  @override
  String get lockFunctionsHint =>
      'What you choose won\'t open in Remote Control on the locked device. You can keep managing it.';

  @override
  String lockAskFunctions(String names) {
    return 'These are locked too: $names';
  }

  @override
  String get voiceFunctionLocked => 'This function is locked.';

  @override
  String get lockWholeApp => 'The whole app';

  @override
  String get lockWholeAppHint =>
      'Only a lock screen is shown when the app opens';

  @override
  String get lockWholeAppNote => 'You can keep managing it.';

  @override
  String get lockAskApp =>
      'The whole app is locked too, and only a lock screen is shown.';

  @override
  String get lockScreenTitle => 'App locked';

  @override
  String lockScreenPc(String device) {
    return 'Managed by $device. You can keep using the computer.';
  }

  @override
  String lockScreenPhone(String device) {
    return 'Managed by $device. You can keep using the phone.';
  }

  @override
  String get lockRemove => 'Remove lock';

  @override
  String get lockRemoveAsk => 'Remove the settings lock?';

  @override
  String lockLocalNote(String device, String names) {
    return '$device locked this account: $names';
  }

  @override
  String lockAskTitle(String device) {
    return '$device wants to lock this computer\'s settings';
  }

  @override
  String lockAskBody(String names) {
    return 'Account to lock: $names. In this account, remote control settings and paired devices can only be changed with the parent password.';
  }

  @override
  String get lockFirstPassword =>
      'Set a parent password first. Choose one that differs from your Windows administrator password.';

  @override
  String get lockNewPassword => 'New parent password';

  @override
  String get lockPasswordShort => 'The password must be 4 to 128 characters';

  @override
  String get lockNeedsParent =>
      'Settings are locked, the parent password is needed';

  @override
  String lockElevationBody(String device) {
    return '$device locked these settings. Enter the parent password to change them.';
  }

  @override
  String get auditLockRemove => 'Remove settings lock';

  @override
  String get auditWhyLockedSettings => 'Settings were locked';

  @override
  String get quickKeys => 'Quick keys';

  @override
  String get quickKeysEdit => 'Edit';

  @override
  String get quickKeysReset => 'Reset';

  @override
  String get quickKeysCount => 'How many keys?';

  @override
  String get quickKeysHome => 'On the home page';

  @override
  String get quickKeysOthers => 'Others';

  @override
  String get quickKeysOthersHint => 'Tap plus to replace the last key.';

  @override
  String quickKeyUp(String name) {
    return 'Move $name up';
  }

  @override
  String quickKeyDown(String name) {
    return 'Move $name down';
  }

  @override
  String quickKeyAdd(String name) {
    return 'Put $name on the home page';
  }

  @override
  String get overviewAll => 'All features';

  @override
  String get overviewDetails => 'System and device info';

  @override
  String get navBalance => 'Balance';

  @override
  String get filesPickDevice => 'Which device\'s files do you want to see?';

  @override
  String get filesUnsupported => 'Files can\'t be opened on this device.';

  @override
  String get balancePhone =>
      'The version on this phone has no Digital balance. Update the app there.';

  @override
  String get balanceOld =>
      'The version on this computer has no Digital balance. Update the app there.';

  @override
  String get thisDeviceHint => 'Pairing code and status';

  @override
  String get allDevices => 'All devices';

  @override
  String get otherDevices => 'Other devices';

  @override
  String get openScreen => 'Open screen';

  @override
  String get screenOne => 'Single screen';

  @override
  String screenMany(int n) {
    return '$n monitors';
  }

  @override
  String screenQualityOf(String quality) {
    return '$quality quality';
  }

  @override
  String get overviewFiles => 'Browse, download, upload';

  @override
  String get overviewKeys => 'Back, home, lock';

  @override
  String get overviewPower => 'Shut down, sleep, lock';

  @override
  String get overviewAudio => 'Volume and media';

  @override
  String get deviceSection => 'Device';

  @override
  String percentValue(int value) {
    return '$value%';
  }

  @override
  String get sideMenuShow => 'Show side menu, Ctrl+B';

  @override
  String get sideMenuHide => 'Hide side menu, Ctrl+B';

  @override
  String get showAll => 'All';

  @override
  String diskFree(String free) {
    return '$free free';
  }

  @override
  String get columnName => 'Name';

  @override
  String get columnPid => 'PID';

  @override
  String sortBy(String column) {
    return 'Sort by $column';
  }

  @override
  String killNamed(String name) {
    return '$name: End';
  }

  @override
  String get pairAction => 'Pair';

  @override
  String pairNamed(String name) {
    return '$name: Pair';
  }

  @override
  String openSectionOf(String name, String section) {
    return '$name: $section';
  }

  @override
  String get appGeneral => 'General';

  @override
  String get clientNameTitle => 'This controller\'s name';

  @override
  String get clientNameSubtitle =>
      'Devices you connect to show you by this name';

  @override
  String get startPageTitle => 'Start page';

  @override
  String get startPageDevices => 'Devices';

  @override
  String get startPageLast => 'Last device';

  @override
  String get appFiles => 'Files';

  @override
  String get downloadDirTitle => 'Download folder';

  @override
  String get downloadDirDefault => 'Downloads';

  @override
  String get downloadDirReset => 'Save to Downloads';

  @override
  String get downloadDirResetAction => 'Reset';

  @override
  String get fileSortTitle => 'Sorting';

  @override
  String get autoReconnectTitle => 'Reconnect automatically';

  @override
  String get discoveryTitle => 'Find devices on the network';

  @override
  String get discoverySubtitle => 'When off, only addresses you added are used';

  @override
  String get askMobileTitle => 'Ask on mobile data';

  @override
  String get askMobileSubtitle => 'Asks before transferring files';

  @override
  String get thisPcSection => 'This PC';

  @override
  String get thisPhoneSection => 'This phone';

  @override
  String get addressTitle => 'Address';

  @override
  String get portTitle => 'Port';

  @override
  String get noNetwork => 'No network connection';

  @override
  String get mobileDataTitle => 'Use mobile data?';

  @override
  String get mobileDataBody => 'The transfer may use your mobile data.';

  @override
  String get mobileDataUse => 'Use';

  @override
  String get giveUp => 'Cancel';

  @override
  String get transferOnMobile => 'Held on mobile data';

  @override
  String get screenOpening => 'When opening the screen';

  @override
  String get defaultQuality => 'Default quality';

  @override
  String get lastFrameTitle => 'Last image in the screen box';

  @override
  String get lastFrameHint =>
      'The last picture you saw appears faded. It\'s deleted when the app closes.';

  @override
  String lastFrameAt(String time) {
    return 'Last image · $time';
  }

  @override
  String get startFullscreenTitle => 'Start in full screen';

  @override
  String get showKeysTitle => 'Show shortcut keys';

  @override
  String get showKeysSubtitle =>
      'Shows keys such as Ctrl, Esc and F1 below the screen';

  @override
  String get showStatsTitle => 'Show stream info';

  @override
  String get showStatsSubtitle => 'Frame rate and latency';

  @override
  String get controlSection => 'Control';

  @override
  String get releaseKeyTitle => 'Keyboard release key';

  @override
  String get releaseKeySubtitle =>
      'Press it to use the keyboard on this PC again';

  @override
  String get releaseKeyValue => 'Right Ctrl';

  @override
  String get touchModeTitle => 'Touch mode';

  @override
  String get touchModeDirect => 'Direct';

  @override
  String get touchModeTouchpad => 'Touchpad';

  @override
  String get deviceSettings => 'Device settings';

  @override
  String get addressesTitle => 'Addresses';

  @override
  String addressCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count addresses',
      one: '1 address',
    );
    return '$_temp0';
  }

  @override
  String get addressLastUsed => 'Last used';

  @override
  String get addressLan => 'Local network';

  @override
  String get addressVpn => 'VPN';

  @override
  String get addressOther => 'Other address';

  @override
  String addressMenu(String address) {
    return 'Options for $address';
  }

  @override
  String get addressRename => 'Rename';

  @override
  String get addressCopy => 'Copy';

  @override
  String get addressCopied => 'Address copied';

  @override
  String get addressDelete => 'Delete';

  @override
  String get addressNameTitle => 'Address name';

  @override
  String get addressNameHint => 'For example Home or Tailscale';

  @override
  String get addressNew => 'New address';

  @override
  String get addressNewSubtitle => 'All addresses are tried together';

  @override
  String get addressAdd => 'Add';

  @override
  String get addressInvalid => 'Enter a valid IP address or name';

  @override
  String get addressPortHelp => '47800 if left empty';

  @override
  String get forThisDevice => 'For this device';

  @override
  String get displayNameTitle => 'Display name';

  @override
  String get displayNameHint => 'If left empty, the device\'s own name is used';

  @override
  String get deviceQualityTitle => 'Screen quality';

  @override
  String get deviceQualityDefault => 'Default';

  @override
  String get hiddenFilesTitle => 'Show hidden files';

  @override
  String get removeDeviceSubtitle => 'You\'ll need to pair it again to use it';

  @override
  String get pairedControllers => 'Paired controllers';

  @override
  String get newController => 'New controller';

  @override
  String revokeFor(String name) {
    return '$name: revoke access';
  }

  @override
  String get advancedPermissions => 'Advanced permissions';

  @override
  String get accessSettings => 'Access settings';

  @override
  String get accessSettingsPcHint =>
      'Controllers, admin approval, advanced permissions';

  @override
  String get serviceRunning => 'The background service is running';

  @override
  String pairedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paired controllers',
      one: '1 paired controller',
    );
    return '$_temp0';
  }

  @override
  String get remoteControlSection => 'Remote control';

  @override
  String get aboutVersion => 'Version';

  @override
  String get aboutApp => 'App';

  @override
  String get aboutService => 'Background service';

  @override
  String get aboutServiceRunning => 'Running';

  @override
  String get aboutServiceStopped => 'Not running';

  @override
  String get aboutHelp => 'Help';

  @override
  String get helpTopics => 'Help topics';

  @override
  String get logExport => 'Diagnostic log';

  @override
  String get logExportHint =>
      'The file stays on this PC and admin approval is needed';

  @override
  String get logExportAction => 'Export';

  @override
  String get logExportUnavailable => 'Available in the installed version';

  @override
  String logExportDone(String path) {
    return 'Log saved: $path';
  }

  @override
  String get logExportFailed =>
      'Couldn\'t save the log. Choose another folder on this PC.';

  @override
  String get showInFolder => 'Show in folder';

  @override
  String get aboutLegal => 'Legal';

  @override
  String get licenses => 'Open source licenses';

  @override
  String get helpPairing => 'Pairing';

  @override
  String get helpPairing1 =>
      'On the device you want to control, open Settings → This device and press \"Pair new device\".';

  @override
  String get helpPairing2 =>
      'On the other device choose \"Add device\" and scan the QR code or enter the 6-digit code.';

  @override
  String get helpPairing3 =>
      'Approve if the code is the same on both screens. If not, cancel, someone may be interfering.';

  @override
  String get helpConnection => 'Connection problems';

  @override
  String get helpConnection1 =>
      'The device must be on and on the same network or VPN. On the PC, the network profile in Windows Settings → Network & internet must be Private.';

  @override
  String get helpConnection2 =>
      'If the device isn\'t listed, add it by address. You\'ll find the address on that device in Settings → Connection, and the port is 47800.';

  @override
  String get helpConnection3 =>
      'Away from home use a VPN such as Tailscale and add the VPN address in Settings → Devices. Don\'t open ports on your router.';

  @override
  String get helpScreen => 'Screen and keyboard';

  @override
  String get helpScreen1 =>
      'Click the picture to use the keyboard on the other PC. Press Right Ctrl to get it back, or Ctrl+Alt+Shift+K if you don\'t have that key.';

  @override
  String get helpScreen2 =>
      'Win+L and Ctrl+Alt+Del always work on the PC in front of you. For the other PC use the buttons in the top bar.';

  @override
  String get helpScreen3 =>
      'If there\'s no picture on the lock screen or an admin window, use \"Connect as administrator\".';

  @override
  String get helpFiles => 'Files';

  @override
  String get helpFiles1 =>
      'You can transfer files both ways. See them all in Files → Transfers.';

  @override
  String get helpFiles2 =>
      'If the connection drops, the transfer continues later where it stopped. On mobile data you\'re asked first.';

  @override
  String get helpFiles3 =>
      'For files on a phone, give that phone the \"All files access\" permission.';

  @override
  String get helpPermissions => 'Phone permissions';

  @override
  String get helpPermissions1 =>
      'To control the phone, turn on remote control on it in Settings → Access to this phone.';

  @override
  String get helpPermissions2 =>
      'The permissions are in the same place. The accessibility permission is for the Back, Home and lock keys and doesn\'t read your screen.';

  @override
  String get helpPermissions3 =>
      'If the connection drops when the screen turns off, grant \"Unrestricted battery use\".';

  @override
  String get pickFolder => 'Choose a folder';

  @override
  String get screenAppsHide => 'Hide apps';

  @override
  String get overviewMessages => 'Chat with the person at the computer';

  @override
  String get sectionMessages => 'Messages';

  @override
  String get messagesHide => 'Hide messages';

  @override
  String get messagesFirst => 'Send a message first';

  @override
  String get messagesNotifyOffer =>
      'If a message arrives while the app is closed, you won\'t be notified.';

  @override
  String get messagesNotifyOn => 'Turn on notifications';

  @override
  String get messagesOlder => 'Older messages';

  @override
  String get messagesEmpty => 'No messages yet';

  @override
  String get messagesHint => 'Write a message';

  @override
  String get messagesSend => 'Send';

  @override
  String get messagesWaiting => 'Waiting to be sent';

  @override
  String get messagesFailed => 'Couldn\'t send';

  @override
  String get messagesSent => 'Sent';

  @override
  String get messagesRead => 'Read';

  @override
  String get messagesDiscard => 'Delete message';

  @override
  String get messagesNoDevice => 'No paired devices';

  @override
  String messagesUnread(int n) {
    return '$n unread';
  }

  @override
  String get auditMessage => 'Message sent';

  @override
  String get sectionCall => 'Call';

  @override
  String get overviewCall => 'Talk with the person at the computer';

  @override
  String get callHint => 'Starts when the person at the computer accepts.';

  @override
  String get callReceive => 'Receive audio';

  @override
  String get callReceiveHint =>
      'The computer\'s microphone turns on and you hear the other side';

  @override
  String get callSend => 'Send audio';

  @override
  String get callSendHint =>
      'Your microphone turns on and you\'re heard on the computer';

  @override
  String get callRequest => 'Request call';

  @override
  String get callAsking => 'Waiting for acceptance on the computer';

  @override
  String get callOpening => 'Accepted, opening the call';

  @override
  String get callConnecting => 'Connecting';

  @override
  String get callActive => 'Call in progress';

  @override
  String get callCancel => 'Cancel';

  @override
  String get callEnd => 'End call';

  @override
  String get callStopReceive => 'Turn off the computer\'s microphone';

  @override
  String get callStopSend => 'Turn off my microphone';

  @override
  String get callPcStopMic => 'Turn off microphone';

  @override
  String get callPcStopSound => 'Mute the other side';

  @override
  String callPcMicOn(String name) {
    return 'Your microphone is on and $name hears you';
  }

  @override
  String get callPcMicOff => 'Your microphone is off';

  @override
  String callPcSoundOn(String name) {
    return 'You are hearing $name';
  }

  @override
  String callPcTitle(String name) {
    return 'Call with $name';
  }

  @override
  String callOther(String name) {
    return 'Call with $name in progress';
  }

  @override
  String get callEndRejected => 'Not accepted on the computer';

  @override
  String get callEndTimeout => 'No answer on the computer';

  @override
  String get callEndLocked =>
      'The call couldn\'t start because the computer\'s screen is locked';

  @override
  String get callEndUser => 'The call was ended on the computer';

  @override
  String get callEndAdmin => 'Call ended';

  @override
  String get callEndIndicator =>
      'The call didn\'t start because the computer couldn\'t show the call notice';

  @override
  String get callEndIndicatorLost =>
      'The call ended because the call notice on the computer closed';

  @override
  String get callEndNoApp =>
      'Remote Control couldn\'t be opened on the computer';

  @override
  String get callEndAppClosed =>
      'The call ended because the app on the computer closed';

  @override
  String get callEndMedia =>
      'Couldn\'t turn on the microphone or camera. Check that it\'s plugged in and allowed.';

  @override
  String get callEndConnect =>
      'Couldn\'t connect. Check that both devices are on the same network.';

  @override
  String get callEndConnection =>
      'The call ended because the connection was lost';

  @override
  String get callEndAdminMode => 'The call ended because Admin Mode closed';

  @override
  String get callEndOther => 'Call ended';

  @override
  String get callMicDenied => 'Allow the microphone on the phone to send sound';

  @override
  String callCooldown(int n) {
    return 'You can ask again in $n seconds.';
  }

  @override
  String get auditCallRequest => 'Call requested';

  @override
  String get auditCallAccept => 'Call accepted on the computer';

  @override
  String get auditCallClose => 'Media turned off in the call';

  @override
  String get auditCallEnd => 'Call ended';

  @override
  String get callVideoReceiveHint =>
      'The computer\'s camera turns on and you see the other side';

  @override
  String get callVideoReceive => 'Receive video';

  @override
  String get callVideoSend => 'Send video';

  @override
  String get callVideoSendHint =>
      'Your camera turns on and you\'re seen on the computer';

  @override
  String get callStopSee => 'Turn off the computer\'s camera';

  @override
  String get callStopShow => 'Turn off my camera';

  @override
  String get callPcStopCam => 'Turn off camera';

  @override
  String get callPcStopVideo => 'Turn off the other side\'s video';

  @override
  String callPcCamOn(String name) {
    return 'Your camera is on and $name sees you';
  }

  @override
  String get callFlip => 'Front / rear camera';

  @override
  String get callPickCamera => 'Choose camera';

  @override
  String get callOwnVideo => 'Your own camera';

  @override
  String callOtherVideo(String name) {
    return '$name\'s camera';
  }

  @override
  String get callVideoWaiting => 'Waiting for video';

  @override
  String callDeclined(String media) {
    return 'Not accepted on the computer: $media';
  }

  @override
  String callAddingSoon(int n, String media) {
    return 'Turning on in $n seconds: $media';
  }

  @override
  String get auditCallAddDirect => 'Added to the call without asking';

  @override
  String callAdding(String media) {
    return 'Waiting for acceptance on the computer: $media';
  }

  @override
  String get callOpenPanel => 'Call options';

  @override
  String get callHidePanel => 'Hide call options';

  @override
  String get auditCallAdd => 'Request to add media to the call';

  @override
  String callFailed(String media) {
    return 'Couldn\'t turn on: $media. Check that it\'s connected and not used by another app.';
  }

  @override
  String get callCameraDenied => 'Allow the camera on the phone to send video';

  @override
  String get callCameraBusy =>
      'Your camera is sending video to a computer. Stop \"Use phone as camera\" first.';

  @override
  String get callCameraFailed => 'Couldn\'t switch the camera';

  @override
  String get cameraInCall =>
      'Your camera is in use by a call. End the call first.';

  @override
  String get sectionApps => 'Apps';

  @override
  String get searchApps => 'Search apps or windows';

  @override
  String get openWindowsHeader => 'Open';

  @override
  String get pinnedAppsHeader => 'Pinned';

  @override
  String get allAppsHeader => 'All apps';

  @override
  String get appsScanning => 'Scanning apps on the PC…';

  @override
  String get noApps => 'No apps found';

  @override
  String get noMatchingApp => 'No matching app or window';

  @override
  String get noOpenWindows => 'No open windows';

  @override
  String get windowActive => 'In front';

  @override
  String get windowMinimized => 'Minimized';

  @override
  String launchApp(String name) {
    return 'Open $name';
  }

  @override
  String appLaunching(String name) {
    return 'Opening $name';
  }

  @override
  String switchToWindow(String title) {
    return 'Switch to $title';
  }

  @override
  String windowActivated(String title) {
    return '$title brought to front';
  }

  @override
  String closeWindow(String title) {
    return 'Close $title';
  }

  @override
  String windowStillOpen(String title) {
    return '$title is still open, it may be waiting for an answer on the PC';
  }

  @override
  String pinApp(String name) {
    return 'Pin $name';
  }

  @override
  String unpinApp(String name) {
    return 'Unpin $name';
  }

  @override
  String pinLimit(int count) {
    return 'You can pin up to $count apps';
  }

  @override
  String get overviewApps => 'Open, switch windows, see processes';

  @override
  String overviewWindows(int count) {
    return '$count open';
  }

  @override
  String windowGone(String title) {
    return '$title is no longer open';
  }

  @override
  String appGone(String name) {
    return '$name is no longer on the PC, refreshing the list';
  }

  @override
  String get clipboardTitle => 'Clipboard';

  @override
  String clipboardAuto(String device) {
    return 'Sync clipboard: $device';
  }

  @override
  String get clipboardHintPhone =>
      'Text you copy on the computer comes to this phone. Text from the phone goes to the computer while the app is open.';

  @override
  String get clipboardHintPc =>
      'Text you copy on one device is copied to the other.';

  @override
  String get clipboardHintToPhone =>
      'Text you copy on this PC also goes to the phone.';

  @override
  String get clipboardAutoOff => 'Off for this device';

  @override
  String clipboardLastSent(String time, String device) {
    return 'Last: $time · sent to $device';
  }

  @override
  String clipboardLastReceived(String time, String device) {
    return 'Last: $time · received from $device';
  }

  @override
  String clipboardLastSensitive(String time) {
    return 'Last: $time · Private text wasn\'t sent';
  }

  @override
  String clipboardLastTooLarge(String time) {
    return 'Last: $time · Not sent because the text is too long';
  }

  @override
  String clipboardLastFailed(String time) {
    return 'Last: $time · Couldn\'t transfer';
  }

  @override
  String get startWithWindowsNeedsMirror =>
      'First turn on clipboard sync or notifications with a phone';

  @override
  String get padDriverMissingHint =>
      'Install the driver on the computer in Settings → Access to this PC. Restart the computer and check again.';

  @override
  String get padSetupGroup => 'Gamepad';

  @override
  String get padSetupTitle => 'Gamepad driver';

  @override
  String get padSetupHint => 'Needed to use the phone as a gamepad.';

  @override
  String get padSetupInstalled => 'Installed';

  @override
  String get padSetupRestart => 'Installed. Restart the computer to use it.';

  @override
  String get padSetupAction => 'Install';

  @override
  String get padSetupRetry => 'Try again';

  @override
  String get padSetupWaiting => 'Waiting for Windows admin approval…';

  @override
  String padSetupDownloading(int percent) {
    return 'Downloading: $percent%';
  }

  @override
  String get padSetupInstalling =>
      'Installing… The keyboard and mouse may disconnect briefly.';

  @override
  String get padSetupConfirmTitle => 'Install the gamepad driver?';

  @override
  String get padSetupConfirmBody =>
      'Two programs are downloaded from their official pages and installed:\n\n• usbip-win2 0.9.8.1, BSD-2-Clause\n• VIIPER 0.10.1, GPL-3.0\n\nSave your open files first. The keyboard, mouse and disks may disconnect briefly, and you\'ll need to restart the computer at the end.\n\nIn rare cases the driver can cause a blue screen. Create a restore point first.';

  @override
  String get padSetupCancelled =>
      'Admin approval wasn\'t given, so nothing was installed.';

  @override
  String get padSetupOffline =>
      'Couldn\'t download. Check your internet connection and try again.';

  @override
  String get padSetupUntrusted =>
      'The downloaded file didn\'t pass the security check, so it wasn\'t installed.';

  @override
  String get padSetupInstallerFailed =>
      'Couldn\'t install the driver. Restart the computer and try again.';

  @override
  String get padSetupBusy =>
      'Another driver installation is in progress. Try again when it finishes.';

  @override
  String get padSetupFailed => 'Couldn\'t install the driver.';

  @override
  String get sendTextTitle => 'Send to computer';

  @override
  String get sendTextPick => 'Which computer should the text go to?';

  @override
  String sendTextSending(String device) {
    return 'Sending to $device…';
  }

  @override
  String sendTextSent(String device) {
    return 'Copied to $device\'s clipboard';
  }

  @override
  String get sendTextNoPc => 'No paired computer. Pair your computer first.';

  @override
  String get sendTextEmpty => 'There is no text to send.';

  @override
  String get sendTextTooLarge => 'The text is too long.';

  @override
  String get sendTextOther => 'Another computer';

  @override
  String get sendTextOldAgent =>
      'The app on the computer is out of date. Update it and try again.';

  @override
  String get clipboardRemoteOff =>
      'Clipboard sharing is off on the other device';

  @override
  String get allowClipboard => 'Clipboard sharing';

  @override
  String get allowClipboardHint =>
      'Paired devices can get text you copy on this PC and send text here';

  @override
  String get allowClipboardPhoneHint =>
      'Paired devices can write text to this phone\'s clipboard';

  @override
  String get sectionNotifications => 'Notifications';

  @override
  String get overviewNotifications => 'Notifications on the phone';

  @override
  String get mirrorSwitch => 'Show notifications on this PC';

  @override
  String get mirrorSwitchHint => 'The phone\'s notifications appear here too';

  @override
  String get mirrorOffHint =>
      'While this is off, no notifications are taken from the phone.';

  @override
  String get noNotifications => 'No open notifications on the phone';

  @override
  String get notificationsNoPermission =>
      'Notification sharing is off on the phone. Turn it on there in Settings → Access to this phone.';

  @override
  String get notificationsUnsupported =>
      'The app on the phone doesn\'t support this. Update the app.';

  @override
  String dismissNotification(String title) {
    return 'Close: $title';
  }

  @override
  String get notificationNotClearable =>
      'This notification can\'t be closed remotely';

  @override
  String newNotifications(int count) {
    return '$count new notifications';
  }

  @override
  String newNotificationFrom(String device) {
    return 'New notification · $device';
  }

  @override
  String get notificationSettings => 'Notifications';

  @override
  String get hideNotificationContent => 'Hide content in alerts';

  @override
  String get hideNotificationContentHint =>
      'Windows alerts only show the app\'s name';

  @override
  String get startWithWindows => 'Start when Windows starts';

  @override
  String get startWithWindowsHint =>
      'Starts next to the clock without opening a window';

  @override
  String get allowNotifications => 'Notification sharing';

  @override
  String get allowNotificationsHint =>
      'Paired computers see this phone\'s notifications and can dismiss them. Messages and bank notifications are visible too.';

  @override
  String get notificationAccessNeeded =>
      'Android notification access is needed';

  @override
  String get notificationAccessNeededHint =>
      'Allow Remote Control on the screen that opens. If it says \"Restricted setting\", open App info and allow restricted settings from the three dots.';

  @override
  String get notificationAppsTitle => 'Apps whose notifications are sent';

  @override
  String get sectionGamepad => 'Gamepad';

  @override
  String get overviewGamepad => 'Use the phone as a gamepad';

  @override
  String get padOpen => 'Open gamepad';

  @override
  String get padDriverReady => 'The gamepad driver is ready';

  @override
  String get padDriverMissing =>
      'The gamepad driver isn\'t installed on the PC';

  @override
  String get padDriverError => 'The gamepad driver didn\'t work';

  @override
  String get padDriverErrorHint =>
      'Restart the PC and try again. If that doesn\'t help, remove the driver and install it again.';

  @override
  String get padDriverExposed =>
      'VIIPER is open to other devices on the network. Close VIIPER on the PC, it starts by itself when needed.';

  @override
  String get padDriverNoSession =>
      'No one is signed in on the PC. Sign in and try again.';

  @override
  String get padUnsupported =>
      'The version on this PC doesn\'t support the gamepad. Update the PC.';

  @override
  String padLimit(int max) {
    return 'Up to $max gamepads can connect to the PC. Close the one on another phone.';
  }

  @override
  String get padCheckAgain => 'Check again';

  @override
  String get padProfiles => 'Ready-made layouts';

  @override
  String get padMine => 'My layouts';

  @override
  String get padMineEmpty =>
      'Copy a ready-made layout and place the buttons as you like.';

  @override
  String get padCopy => 'Copy selected layout';

  @override
  String get padCopyTitle => 'New layout';

  @override
  String get padCopyHint => 'You can enter the game\'s name.';

  @override
  String get padEdit => 'Edit';

  @override
  String get padDelete => 'Delete';

  @override
  String padDeleteTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get padDeleteBody => 'The layout is deleted from this phone.';

  @override
  String padMore(String name) {
    return 'Options for $name';
  }

  @override
  String get padGeneral => 'General';

  @override
  String get padGeneralHint => 'All buttons';

  @override
  String get padRace => 'Racing';

  @override
  String get padRaceHint => 'Tilt the phone like a steering wheel';

  @override
  String get padShooter => 'Shooter';

  @override
  String get padShooterHint => 'Aim by turning the phone while holding LT';

  @override
  String get padFlight => 'Flight';

  @override
  String get padFlightHint =>
      'Tilt to steer, the throttle stays where you leave it';

  @override
  String get padFight => 'Fighting / classic';

  @override
  String get padFightHint => 'Large D-pad and six large buttons';

  @override
  String get padVibration => 'Vibration';

  @override
  String get padOnlineWarning =>
      'Some online games may treat a virtual gamepad as cheating and ban your account. If you\'re not sure, don\'t use it in online games.';

  @override
  String get padConnecting => 'Connecting…';

  @override
  String get padInterrupted => 'Connection lost, trying again…';

  @override
  String padPlayer(int n) {
    return 'Player $n';
  }

  @override
  String get padConnected => 'Connected';

  @override
  String get padStoppedPaused =>
      'The gamepad was turned off because the app went to the background.';

  @override
  String get padStoppedReplaced =>
      'Closed because the gamepad was opened again on this phone.';

  @override
  String get padStoppedIce =>
      'Couldn\'t connect to the PC. Are the phone and the PC on the same network?';

  @override
  String get padStoppedDriver => 'The gamepad driver stopped on the PC.';

  @override
  String get padStopped => 'The gamepad was turned off.';

  @override
  String get padMenu => 'Gamepad menu';

  @override
  String get padResume => 'Back to game';

  @override
  String get padClose => 'Turn off gamepad';

  @override
  String get padCenter => 'Center';

  @override
  String get padNoMotion =>
      'This phone has no motion sensor. Use the touch stick.';

  @override
  String get padStickLeft => 'Left stick';

  @override
  String get padStickRight => 'Right stick';

  @override
  String get padDpad => 'D-pad';

  @override
  String get padGas => 'Throttle';

  @override
  String get padBrake => 'Brake';

  @override
  String get padThrottle => 'Throttle lever';

  @override
  String get padGuide => 'Home button';

  @override
  String get padButtonL3 => 'L3, press the left stick';

  @override
  String get padButtonR3 => 'R3, press the right stick';

  @override
  String get padEditorPart => 'Selected part';

  @override
  String padHiddenPart(String name) {
    return '$name, hidden';
  }

  @override
  String get padSmaller => 'Smaller';

  @override
  String get padLarger => 'Larger';

  @override
  String get padLeft => 'Move left';

  @override
  String get padRight => 'Move right';

  @override
  String get padUp => 'Move up';

  @override
  String get padDown => 'Move down';

  @override
  String get padHide => 'Hide';

  @override
  String get padShow => 'Show';

  @override
  String get padUndo => 'Undo';

  @override
  String get padReset => 'Restore original';

  @override
  String get padSettings => 'Layout settings';

  @override
  String get padSaved => 'Layout saved.';

  @override
  String get padDiscardTitle => 'Changes weren\'t saved';

  @override
  String get padDiscardBody => 'Your changes will be lost if you leave.';

  @override
  String get padDiscard => 'Leave without saving';

  @override
  String get padOpacity => 'Transparency';

  @override
  String get padStickSens => 'Stick sensitivity';

  @override
  String get padTiltMax => 'Maximum tilt';

  @override
  String padDegrees(int n) {
    return '$n°';
  }

  @override
  String get padGyroSensX => 'Horizontal aim sensitivity';

  @override
  String get padGyroSensY => 'Vertical aim sensitivity';

  @override
  String get padGyroAlways => 'Aim always on';

  @override
  String get padGyroAlwaysHint =>
      'When off, aiming works only while you hold LT';

  @override
  String get padInvertY => 'Invert vertical axis';

  @override
  String get padDone => 'Done';

  @override
  String get btTitle => 'Control over Bluetooth';

  @override
  String get btAddEntry => 'Add with Bluetooth only';

  @override
  String get btAddEntryHint =>
      'Mouse, keyboard and gamepad work with nothing to install on the computer';

  @override
  String get btOnlySection => 'Computers paired only over Bluetooth';

  @override
  String get btOnlyHint => 'Bluetooth · mouse, keyboard and gamepad';

  @override
  String get btFallback => 'Use over Bluetooth';

  @override
  String get btFallbackHint =>
      'If the computer is nearby, the mouse, keyboard and gamepad work without Wi-Fi too.';

  @override
  String get useBluetooth => 'Use over Bluetooth';

  @override
  String get sectionInput => 'Mouse and keyboard';

  @override
  String get overviewInput => 'Touchpad and typing';

  @override
  String get inputBlocked =>
      'Windows didn\'t accept this. It doesn\'t work on the lock screen or on admin prompts.';

  @override
  String get inputNotWorking => 'Not working?';

  @override
  String get inputNetHint =>
      'Doesn\'t work on the lock screen or in admin windows. For those, connect the phone over Bluetooth.';

  @override
  String get btStarting => 'Preparing Bluetooth…';

  @override
  String get btUnsupported => 'This phone can\'t act as a Bluetooth keyboard';

  @override
  String get btUnsupportedHint =>
      'The phone\'s maker turned this feature off. You can control the computer over Wi-Fi.';

  @override
  String get btPermission => 'Bluetooth permission is needed';

  @override
  String get btPermissionHint =>
      'Allow “Nearby devices” to connect to the computer. Your location isn\'t requested.';

  @override
  String get btPermissionButton => 'Grant permission';

  @override
  String get btOff => 'Bluetooth is off';

  @override
  String get btOffHint => 'Turn on the phone\'s Bluetooth for this page.';

  @override
  String get btOffButton => 'Turn on Bluetooth';

  @override
  String get btFailed => 'Couldn\'t start the Bluetooth keyboard';

  @override
  String get btFailedHint =>
      'If another app uses the phone as a keyboard, close it and try again.';

  @override
  String btConnecting(String name) {
    return 'Connecting to $name…';
  }

  @override
  String btConnected(String name) {
    return 'Connected: $name';
  }

  @override
  String get btDisconnect => 'Disconnect';

  @override
  String btConnectLast(String name) {
    return 'Connect to $name';
  }

  @override
  String get btConnectFailed => 'Couldn\'t connect';

  @override
  String get btConnectFailedHint =>
      'The computer must be on and nearby with Bluetooth on. If it still fails, add it again with the steps below.';

  @override
  String get btRefused =>
      'The computer doesn\'t recognize the phone as a keyboard';

  @override
  String get btRefusedHint =>
      'The computer refused the connection. Delete the pairing on both sides and add it again with the steps below.';

  @override
  String get btLost => 'Connection lost';

  @override
  String get btLostHint =>
      'The computer may have moved away, gone to sleep or been shut down.';

  @override
  String btPending(String name) {
    return '$name connected';
  }

  @override
  String get btPendingHint => 'Send keys and mouse to this device?';

  @override
  String get btPendingYes => 'Yes, use it';

  @override
  String get btPendingNo => 'No, disconnect';

  @override
  String get btComputers => 'Paired computers';

  @override
  String get btOthers => 'Other paired devices';

  @override
  String get btShowOthers => 'Show other paired devices';

  @override
  String get btNoComputers =>
      'No computer is paired with the phone. Add one with the steps below.';

  @override
  String get btUnnamed => 'Unnamed device';

  @override
  String get btAdd => 'Add a computer';

  @override
  String get btAddOld => 'Keep this page open until pairing is done.';

  @override
  String get btAdd1 =>
      '1. If the computer was paired before, delete the pairing on both sides.';

  @override
  String get btAdd2 => '2. Make the phone visible and stay on this page.';

  @override
  String get btAdd3 =>
      '3. In Windows open Settings → Bluetooth & devices → Add device → Bluetooth and choose this phone.';

  @override
  String get btAdd4 =>
      '4. If the code is the same on both screens, confirm on both sides.';

  @override
  String get btDiscoverable => 'Make phone visible';

  @override
  String get btSettings => 'Bluetooth settings';

  @override
  String get btSafety =>
      'The app\'s permissions don\'t apply here. To remove access, delete the phone from Windows\' Bluetooth devices.';

  @override
  String get btMouse => 'Mouse';

  @override
  String get btKeyboard => 'Keyboard';

  @override
  String get btPad => 'Gamepad';

  @override
  String get btTouchpad => 'Touchpad';

  @override
  String get btTouchpadHint =>
      'Tap: left click\nTwo-finger tap: right click\nTwo-finger drag: scroll';

  @override
  String get btLeft => 'Left click';

  @override
  String get btRight => 'Right click';

  @override
  String get btTypeLabel => 'Tap to type';

  @override
  String get btTypeHint =>
      'What you type goes straight to the computer and isn\'t shown here.';

  @override
  String btMissing(String chars) {
    return 'Couldn\'t be typed with this keyboard layout: $chars';
  }

  @override
  String get btBackspace => 'Delete';

  @override
  String get btEnter => 'Enter';

  @override
  String get btLayout => 'The computer\'s keyboard layout';

  @override
  String get btLayoutHint =>
      'Match the layout in Windows, or you\'ll get the wrong letters.';

  @override
  String get btLayoutTr => 'Turkish Q';

  @override
  String get btLayoutUs => 'English (US)';

  @override
  String get btPadHint =>
      'If a game doesn\'t see this gamepad, turn on Steam Input in Steam. For vibration use the Wi-Fi gamepad.';

  @override
  String get btPadStopped => 'The Bluetooth connection was lost.';

  @override
  String get viewerBlocked =>
      'Program files can\'t be opened here. You can download them.';

  @override
  String get viewerLoading => 'Opening file…';

  @override
  String viewerStreaming(String progress) {
    return 'Downloading in the background, $progress';
  }

  @override
  String get viewerUnsaved => 'Playing without saving because storage is low';

  @override
  String get viewerNoApp => 'No app on this device can open the file.';

  @override
  String get viewerPlay => 'Play';

  @override
  String get viewerPause => 'Pause';

  @override
  String get sectionShortcuts => 'Shortcuts';

  @override
  String get overviewShortcuts => 'Apps, media and lock with one tap';

  @override
  String get shortcutMute => 'Mute/unmute';

  @override
  String get shortcutVolumeDown => 'Volume down';

  @override
  String get shortcutVolumeUp => 'Volume up';

  @override
  String get shortcutAdd => 'Add';

  @override
  String get shortcutEdit => 'Edit';

  @override
  String get shortcutDone => 'Done';

  @override
  String get shortcutReset => 'Restore the default layout';

  @override
  String get shortcutRemove => 'Remove';

  @override
  String get shortcutsEmpty => 'No shortcuts. Add some with Edit.';

  @override
  String get shortcutKindAction => 'Action';

  @override
  String get shortcutKindApp => 'App';

  @override
  String get shortcutKindKeys => 'Keys';

  @override
  String get shortcutKey => 'Key';

  @override
  String get shortcutName => 'Name';

  @override
  String get shortcutKeysNote =>
      'The keys go to the window in front on the computer. They don\'t work in admin windows.';

  @override
  String get shortcutPageAdd => 'Add page';

  @override
  String get shortcutPageRename => 'Rename page';

  @override
  String get shortcutPageRemove => 'Remove page';

  @override
  String shortcutPageRemoveTitle(String name) {
    return 'Remove the “$name” page and its buttons?';
  }

  @override
  String shortcutPageNumber(int n) {
    return 'Page $n';
  }

  @override
  String shortcutIcon(int n) {
    return 'Icon $n';
  }

  @override
  String get pcAudioTitle => 'Computer sound';

  @override
  String get pcAudioHint => 'Listen to the computer\'s sound on this phone';

  @override
  String get pcAudioConnecting =>
      'Connecting… If the computer asks for permission, approve it there';

  @override
  String get pcAudioPlaying => 'Playing on this phone';

  @override
  String get pcAudioReconnecting => 'Connection lost, trying again…';

  @override
  String get pcAudioDenied => 'Not allowed on the computer';

  @override
  String get pcAudioBusy =>
      'The computer\'s sound can be played on at most three devices';

  @override
  String get pcAudioNoSession => 'No one is signed in on the computer';

  @override
  String get pcAudioFailed => 'Couldn\'t get the computer\'s sound';

  @override
  String get allowAudio => 'Listen without asking';

  @override
  String get allowDirectCall => 'Calls without asking';

  @override
  String get allowDirectCallHint =>
      'A call requested with Admin Mode on starts by itself after 5 seconds. The call notice and the End button are shown at the top of the screen.';

  @override
  String get callStart => 'Start the call';

  @override
  String get callStartHint =>
      'Starts without asking. The computer shows a call notice.';

  @override
  String callStarting(int n) {
    return 'Starting in $n seconds';
  }

  @override
  String get auditCallDirect => 'Call started without asking';

  @override
  String get allowAudioHint =>
      'When off, you\'re asked if someone wants to listen to this PC';

  @override
  String get pcAudioDelay => 'Latency';

  @override
  String get pcAudioDelayHint =>
      'Choose Smooth if the sound breaks up, Low if you are watching video';

  @override
  String get pcAudioDelayLow => 'Low';

  @override
  String get pcAudioDelayBalanced => 'Balanced';

  @override
  String get pcAudioDelaySmooth => 'Smooth';

  @override
  String get pcAudioLow => 'Use less data';

  @override
  String get pcAudioLowHint =>
      'Lower sound quality, uses 170 MB an hour instead of 700';

  @override
  String get sectionPresentation => 'Presentation';

  @override
  String get overviewPresentation => 'Slide control, timer';

  @override
  String get presentationStart => 'Start from beginning';

  @override
  String get presentationStartHere => 'Start from here';

  @override
  String get presentationBlack => 'Black screen';

  @override
  String get presentationEnd => 'End';

  @override
  String get presentationPrevious => 'Previous';

  @override
  String get presentationNext => 'Next';

  @override
  String get timerStart => 'Start timer';

  @override
  String get timerPause => 'Pause timer';

  @override
  String get timerReset => 'Reset timer';

  @override
  String get timerPlan => 'Planned time';

  @override
  String get timerNoPlan => 'No time limit';

  @override
  String timerMinutes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String timerLeft(String time) {
    return '$time left';
  }

  @override
  String timerOver(String time) {
    return 'Over by $time';
  }

  @override
  String get pointerPad => 'Pointer: hold and drag';

  @override
  String get sectionPhotoBackup => 'Photo backup';

  @override
  String get overviewPhotoBackup => 'Copy photos to the computer';

  @override
  String get folderPickTitle => 'Choose a folder';

  @override
  String get folderPickThis => 'Choose this folder';

  @override
  String get folderEmpty => 'There are no folders in it';

  @override
  String get change => 'Change';

  @override
  String get backupPermission =>
      'Allow access to photos to back them up. Photos on the phone aren\'t changed or deleted.';

  @override
  String get backupAllow => 'Grant permission';

  @override
  String get backupNoAccess =>
      'Access to photos wasn\'t allowed. You can allow it in the phone\'s settings.';

  @override
  String get backupReadFailed => 'Couldn\'t read photos';

  @override
  String get backupAllDone => 'Everything is backed up';

  @override
  String backupMissing(int n) {
    return '$n files not backed up';
  }

  @override
  String backupTotal(int n) {
    return '$n photos on the phone';
  }

  @override
  String backupFolder(String path) {
    return 'Folder on the computer: $path';
  }

  @override
  String get backupStartAll => 'Back up the rest';

  @override
  String backupStartSelected(int n) {
    return 'Back up $n selected files';
  }

  @override
  String get backupStop => 'Stop';

  @override
  String backupRunning(int done, int total) {
    return '$done / $total backed up';
  }

  @override
  String backupDone(int n) {
    return '$n files backed up';
  }

  @override
  String backupPartly(int done, int failed) {
    return '$done files backed up, $failed failed';
  }

  @override
  String backupCancelled(int n) {
    return 'Stopped, $n files backed up';
  }

  @override
  String backupNoConnection(int n) {
    return 'Couldn\'t reach the computer. $n files are backed up, the rest will follow later.';
  }

  @override
  String get backupUnpaired => 'The computer removed the pairing. Pair again.';

  @override
  String get backupBadFolder =>
      'Can\'t write to this folder. Choose another one.';

  @override
  String photoBackedUp(String name) {
    return '$name, backed up';
  }

  @override
  String get autoBackupTitle => 'Back up automatically on home network';

  @override
  String get autoBackupSubtitle =>
      'New photos are copied to the computer on this Wi-Fi';

  @override
  String get autoBackupAllFolders => 'Other folders too';

  @override
  String get autoBackupAllFoldersSubtitle =>
      'Screenshots and downloaded photos are backed up too';

  @override
  String get autoBackupAccess =>
      'Allow access to all photos for automatic backup';

  @override
  String get autoBackupWifi => 'Connect to your home Wi-Fi first';

  @override
  String get autoBackupAway =>
      'The computer isn\'t on this network. Turn this on at home.';

  @override
  String autoBackupLast(String when, int n) {
    return 'Last backup $when: $n files';
  }

  @override
  String autoBackupUnfinished(String when) {
    return 'The backup from $when didn\'t finish, the rest will follow later';
  }

  @override
  String backupTotalVideos(int n) {
    return '$n photos and videos on the phone';
  }

  @override
  String get backupVideos => 'Back up videos too';

  @override
  String backupResume(int n) {
    return 'Resume $n unfinished files';
  }

  @override
  String get backupHistory => 'Backup history';

  @override
  String get backupHistoryEmpty =>
      'Nothing has been backed up to this computer yet';

  @override
  String get backupNoSpace =>
      'The computer is out of space. Free some up or choose another folder.';

  @override
  String get pcAlertsTitle => 'Alerts sent to the phone';

  @override
  String get pcAlertDisk => 'When the disk is full';

  @override
  String get pcAlertDiskSubtitle =>
      'When less than 10 GB or 10% of the disk is left';

  @override
  String get pcAlertBattery => 'When the battery is low';

  @override
  String get pcAlertBatterySubtitle =>
      'At 20% and 10% while a laptop isn\'t charging';

  @override
  String get pcAlertsOld => 'Update the app on the computer';

  @override
  String get pcAlertsNoPermission =>
      'Allow notifications in the phone\'s settings to see alerts';

  @override
  String get pcAlertJob => 'When a watched process ends';

  @override
  String get pcAlertJobSubtitle =>
      'When a process whose bell you tapped in Processes ends';

  @override
  String get processWatch => 'Tell me when it ends';

  @override
  String get processUnwatch => 'Stop telling me';

  @override
  String processWatched(String name) {
    return 'You\'ll be notified when $name ends';
  }

  @override
  String get allowReply => 'Reply and buttons from the computer';

  @override
  String get allowReplyHint =>
      'Messages can be answered in your name from the computer';

  @override
  String replyHint(String name) {
    return 'Reply to $name';
  }

  @override
  String get replySend => 'Send reply';

  @override
  String replySent(String name) {
    return 'Reply sent: $name';
  }

  @override
  String notificationActionDone(String name) {
    return 'Done on the phone: $name';
  }

  @override
  String get notificationChanged =>
      'Not sent, the notification changed or closed';

  @override
  String get notificationLocked => 'Unlock the phone for this button';

  @override
  String get replyNotAllowed =>
      'On the phone, turn on replies and buttons from the computer under Settings → Access';

  @override
  String get sendFilesPick =>
      'Which computer should it go to? It is placed in the Downloads folder.';

  @override
  String sendFilesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files',
      one: '1 file',
    );
    return '$_temp0';
  }

  @override
  String get sendFilesNone => 'There are no files to send.';

  @override
  String sendFilesDone(String device) {
    return 'Sent to the Downloads folder on $device';
  }

  @override
  String sendFilesPartly(int done, int failed) {
    return '$done files sent, $failed failed';
  }

  @override
  String get sendFilesCancelled => 'Sending was stopped';

  @override
  String get sendFilesNoConnection => 'Connection lost, the file wasn\'t sent';

  @override
  String get sendFilesNoFolder =>
      'Couldn\'t access the Downloads folder on the computer';

  @override
  String get sendFilesBackground => 'Continue in background';

  @override
  String sendFilesProgress(int done, int total) {
    return '$done / $total files';
  }

  @override
  String get sendFilesLast => 'Last sent';

  @override
  String get clipboardImagesToPhone =>
      'Images copied on the computer come to this phone too';

  @override
  String get clipboardImagesFromPc =>
      'Images copied on this computer are sent too';

  @override
  String clipboardLastImageTooLarge(String time) {
    return 'Last: $time · Not sent because the image is too large';
  }

  @override
  String get clipboardImagesBoth => 'Sync images too';

  @override
  String get findPhone => 'Find my phone';

  @override
  String get findPhoneHint => 'Rings loudly even when the phone is silent';

  @override
  String get findPhoneRinging =>
      'The phone is ringing. It stops when unlocked or after two minutes.';

  @override
  String get findPhoneStart => 'Ring';

  @override
  String get findPhoneStop => 'Silence';

  @override
  String get findPhoneOff =>
      'This is off on the phone. Turn it on there in Settings → Access to this phone.';

  @override
  String get findPhoneAllowHint =>
      'Paired computers can ring the phone even when it\'s silent';

  @override
  String get automations => 'Automations';

  @override
  String get automationNew => 'New rule';

  @override
  String get automationAdd => 'Add';

  @override
  String get automationHint =>
      'For example: lock this computer when the phone leaves home';

  @override
  String automationLeft(String name, int minutes) {
    return '$name hasn\'t been on the network for $minutes minutes';
  }

  @override
  String automationArrived(String name) {
    return '$name returns to the network';
  }

  @override
  String get automationNoDevice => 'Unpaired device';

  @override
  String get automationNotSeen =>
      'The device hasn\'t been seen on this network yet. The rule works after it connects once.';

  @override
  String get automationLock => 'Lock the computer';

  @override
  String get automationSleep => 'Put the computer to sleep';

  @override
  String get automationMute => 'Mute';

  @override
  String get automationUnmute => 'Unmute';

  @override
  String get automationRemove => 'Delete rule';

  @override
  String get automationRemoveConfirm => 'Delete this rule?';

  @override
  String get automationWhen => 'When';

  @override
  String get automationWhenLeft => 'When a device leaves the network';

  @override
  String get automationWhenArrived => 'When a device returns to the network';

  @override
  String get automationDevice => 'Device';

  @override
  String get automationWait => 'Away for how long';

  @override
  String automationMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '1 minute',
    );
    return '$_temp0';
  }

  @override
  String get automationDo => 'What to do';

  @override
  String get automationNetworkNote =>
      'Turning off the phone\'s Wi-Fi also counts as leaving the network.';

  @override
  String automationTime(String days, String time) {
    return '$days, at $time';
  }

  @override
  String automationBattery(int percent) {
    return 'When the battery drops to $percent%';
  }

  @override
  String get automationEveryDay => 'Every day';

  @override
  String get automationWeekdays => 'Weekdays';

  @override
  String get automationShutdown => 'Shut down the computer';

  @override
  String get automationWhenTime => 'At a set time';

  @override
  String get automationWhenBattery => 'When the computer\'s battery is low';

  @override
  String get automationLevel => 'Battery level';

  @override
  String automationClock(String time) {
    return 'Time: $time';
  }

  @override
  String get automationTimeNote =>
      'The rule doesn\'t run while the computer sleeps. You\'re told two minutes before a shutdown and can cancel it.';

  @override
  String get automationBatteryNote =>
      'The rule doesn\'t run while the computer is plugged in. You\'re told two minutes before a shutdown and can cancel it.';

  @override
  String get automationHistory => 'Rule history';

  @override
  String get automationHistoryEmpty => 'No rule has run yet.';

  @override
  String get automationHistoryError => 'Couldn\'t read the history.';

  @override
  String get automationNoSession => 'Couldn\'t be done: no user was signed in';

  @override
  String get automationFailed => 'Couldn\'t be done';

  @override
  String get pcAlertMessage => 'When a message arrives';

  @override
  String get pcAlertMessageSubtitle =>
      'You\'re notified even when the app is closed';

  @override
  String get pcAlertRule => 'When an automation runs';

  @override
  String get pcAlertRuleSubtitle =>
      'When one of the computer\'s rules does something';

  @override
  String get capNeedsNetwork => 'Wi-Fi required';

  @override
  String get presenceBluetoothConnected => 'Connected over Bluetooth';

  @override
  String get allowBluetooth => 'Connection over Bluetooth';

  @override
  String get allowBluetoothHint =>
      'The phone connects over Bluetooth when there\'s no Wi-Fi. Screen, files and sound need Wi-Fi.';

  @override
  String get btPairHint =>
      'You\'ll pair over Bluetooth. Open Add device on the computer and type the code you see.';

  @override
  String get btTunnelFailed =>
      'Couldn\'t connect over Bluetooth. Check that Remote Control is up to date and Bluetooth is on at the computer.';

  @override
  String get btPadOnly =>
      'While on Bluetooth, the gamepad works as the phone\'s Bluetooth gamepad.';

  @override
  String get errNeedsNetwork =>
      'This doesn\'t work over Bluetooth. Connect to Wi-Fi and try again.';

  @override
  String get linkTitle => 'Connection path';

  @override
  String get linkAuto => 'Automatic';

  @override
  String get linkAutoHint => 'Wi-Fi first, Bluetooth if unreachable';

  @override
  String get linkNetwork => 'Wi-Fi / network';

  @override
  String get linkNetworkHint => 'All features work';

  @override
  String get linkBluetooth => 'Bluetooth';

  @override
  String get linkBluetoothHint =>
      'Screen, files and computer sound are unavailable';

  @override
  String get linkInUse => 'In use';

  @override
  String get linkSessionOnly =>
      'The choice goes back to Automatic when you disconnect.';

  @override
  String get linkFellBack =>
      'The connection you chose didn\'t work, so it\'s back to Automatic.';

  @override
  String get linkChooseFailed =>
      'That connection didn\'t work, still using the previous one.';

  @override
  String get linkStopsStream =>
      'The screen stream stops when switching to Bluetooth.';

  @override
  String get linkSwitch => 'Switch';

  @override
  String get screenNoVideo =>
      'Connected, but there\'s no picture. Turn on the computer\'s screen and try again.';

  @override
  String get homeControlsTitle => 'Home screen shortcuts';

  @override
  String get homeControlsUse => 'Shortcuts control this computer';

  @override
  String get homeControlsSubtitle =>
      'Buttons you add to the home screen and quick settings work on this computer';

  @override
  String get mediaPlay => 'Play';

  @override
  String get mediaPause => 'Pause';

  @override
  String get mediaUntitled => 'Untitled media';

  @override
  String get callTitle => 'Incoming call';

  @override
  String callTitleFrom(String caller) {
    return 'Incoming call: $caller';
  }

  @override
  String callDetail(String app, String device) {
    return '$app · $device';
  }

  @override
  String get callUnknown => 'Unknown caller';

  @override
  String get callSilence => 'Silence';

  @override
  String callSilenceLabel(String caller) {
    return 'Silence the phone\'s ringer: $caller';
  }

  @override
  String get callSilenced => 'Ringer silenced';

  @override
  String get callSilenceFailed =>
      'The phone didn\'t allow the ringer to be silenced';

  @override
  String get callHide => 'Hide';

  @override
  String get callShow => 'Show incoming calls on this PC';

  @override
  String get callShowHint =>
      'When the phone rings you see the caller here and can silence it';

  @override
  String get callShowNeedsPhone =>
      'First turn on Settings → Access to this phone → Share incoming calls on the phone';

  @override
  String get callShare => 'Share incoming calls';

  @override
  String get callShareHint =>
      'Paired computers see the caller\'s name and can silence the ring';

  @override
  String get sectionCamera => 'Camera';

  @override
  String get cameraOverview => 'Use the phone as the computer\'s camera';

  @override
  String get cameraHowTitle => 'Start the camera on the phone';

  @override
  String get cameraHowSteps =>
      '1. Open Remote Control on the phone.\n2. In Settings → This device, tap Use phone as camera.\n3. Choose this computer and tap Start camera.';

  @override
  String get cameraPrivacy => 'You can start the camera only from the phone.';

  @override
  String get cameraReadyTitle => 'The phone\'s camera is ready';

  @override
  String get cameraShow => 'Open video';

  @override
  String get cameraPreview => 'Video from the phone\'s camera';

  @override
  String get cameraConnecting => 'Waiting for camera video…';

  @override
  String get cameraLive => 'Camera is on';

  @override
  String get cameraNoVideo =>
      'Connected, but no video is arriving. Turn the camera off on the phone and start it again.';

  @override
  String cameraStats(int fps, int ms) {
    return 'Camera is on · $fps fps · $ms ms';
  }

  @override
  String get cameraFacing => 'Camera';

  @override
  String get cameraFront => 'Front';

  @override
  String get cameraBack => 'Rear';

  @override
  String get cameraResolution => 'Resolution';

  @override
  String get cameraRotation => 'Rotate video';

  @override
  String get cameraRotate => 'Rotate';

  @override
  String get cameraClose => 'Turn off camera';

  @override
  String get cameraCloseHint =>
      'You\'ll have to start it on the phone to turn it on again.';

  @override
  String get cameraEndTimeout =>
      'The camera turned off after 5 minutes without use.';

  @override
  String get cameraEndInUse =>
      'The camera turned off because another app is using it.';

  @override
  String get cameraEndPermission =>
      'Camera permission isn\'t granted on the phone.';

  @override
  String get cameraEndConnection =>
      'The camera turned off because the connection was lost.';

  @override
  String get cameraEndError => 'The camera stopped. Start it again.';

  @override
  String get cameraPhoneTitle => 'Use phone as camera';

  @override
  String get cameraPhoneHint =>
      'Video opens on the computer you choose, no sound is sent';

  @override
  String get cameraTarget => 'Computer that will see it';

  @override
  String get cameraNoPc => 'No paired computer. Pair a computer first.';

  @override
  String get cameraAgentOff =>
      'First allow remote control of this phone in Access settings.';

  @override
  String get cameraUnsupported => 'This phone has no usable camera.';

  @override
  String get cameraStart => 'Start camera';

  @override
  String get cameraStop => 'Stop camera';

  @override
  String cameraWaiting(String name) {
    return 'Waiting for $name. Open this phone\'s Camera page on the computer.';
  }

  @override
  String cameraSeen(String name) {
    return '$name can see the camera';
  }

  @override
  String get cameraNeedsPermission =>
      'Camera access wasn\'t allowed. You can allow it in the phone\'s settings.';

  @override
  String get cameraOpenSettings => 'Open settings';

  @override
  String get cameraStartFailed =>
      'Couldn\'t start the camera. Reopen the app and try again.';

  @override
  String get cameraPowerHint =>
      'The phone gets warm and the battery drains fast, so plug it in.';

  @override
  String get cameraEverywhere => 'Use in all apps';

  @override
  String get cameraEverywhereHint =>
      'Appears in Zoom and Teams as Remote Control Kamera';

  @override
  String get cameraEverywhereOn =>
      'Choose Remote Control Kamera in your calling app';

  @override
  String get cameraEverywhereWindows11 => 'This needs Windows 11.';

  @override
  String get cameraEverywhereNotInstalled =>
      'This feature isn\'t installed. Reinstall Remote Control from the setup file.';

  @override
  String get cameraEverywhereDenied =>
      'Windows didn\'t allow it. Allow desktop apps in Settings → Privacy & security → Camera.';

  @override
  String get cameraEverywhereFailed =>
      'The camera couldn\'t be shared with other apps. Turn the switch off and on again.';

  @override
  String get pairingNeedsApproval => 'Adding a new device needs approval';

  @override
  String get elevationNeeded => 'Administrator approval needed';

  @override
  String elevationLimitOther(String user, String names) {
    return '$user has no limit, but $names has a time limit.';
  }

  @override
  String elevationLimitOf(String names) {
    return '$names has a time limit.';
  }

  @override
  String elevationLimitSelf(String user) {
    return '$user, the account in use on the computer, has a time limit.';
  }

  @override
  String get elevationByAdmin =>
      'Approved with a Windows administrator account. The password isn\'t saved.';

  @override
  String get elevationByParent =>
      'Approved with the parent password. The password isn\'t saved.';

  @override
  String get elevationAccountRequired =>
      'An account has a time limit. Enter the name and password of a Windows administrator account.';

  @override
  String get elevationNotAdmin =>
      'This account can\'t open it. Use a Windows administrator account without a time limit.';

  @override
  String get elevationAccountBody =>
      'There\'s a time limit, so enter the name and password of a Windows administrator account. The password isn\'t saved.';

  @override
  String get elevationAccountLabel => 'Administrator account name';

  @override
  String get managedDevice => 'Device you manage';

  @override
  String get managedPerson => 'Person';

  @override
  String get managedHere => 'The device you\'re using now';

  @override
  String get managedNow => 'Changes apply right away';

  @override
  String get managedChoose => 'Which device do you want to manage?';

  @override
  String get managedChooseHint =>
      'Changes apply only to the device you choose.';

  @override
  String get managedGuardYou => 'You manage the rules';

  @override
  String get managedGuardNo => 'No permission';

  @override
  String get managedThisPhone => 'This phone';

  @override
  String get managedPhoneNo => 'Set this phone\'s time from a paired device';

  @override
  String get sectionBalance => 'Digital balance';

  @override
  String get balanceAbsent => 'Not installed on this computer';

  @override
  String get balanceAbsentHow =>
      'Open Remote Control on the computer and press Install on the Digital balance page.';

  @override
  String get balanceAbsentLimits =>
      'Your earlier limits aren\'t working now, they come back once you install it.';

  @override
  String get balanceNotRunning => 'Not running, limits aren\'t applied';

  @override
  String get overviewBalance => 'Time spent on the computer and daily limit';

  @override
  String get balanceUnsupported =>
      'Digital balance isn\'t available on this computer.';

  @override
  String balanceMinutes(int m) {
    return '$m min';
  }

  @override
  String balanceHours(int h) {
    return '$h h';
  }

  @override
  String balanceHoursMinutes(int h, int m) {
    return '$h h $m min';
  }

  @override
  String get auditBalanceSave => 'Daily limit saved';

  @override
  String get auditBalanceRemove => 'Daily limit removed';

  @override
  String get auditBalanceSkip => 'Don\'t apply today';

  @override
  String get auditBalanceAlign => 'Counted day corrected';

  @override
  String get auditBalanceReached => 'Daily time is up';

  @override
  String get auditBalanceClock => 'The computer\'s clock changed';

  @override
  String get auditWhyAccount => 'Administrator account needed';

  @override
  String get auditWhyNotAdmin => 'Account not eligible';

  @override
  String get auditWhyLimited => 'Time limit set';

  @override
  String get auditByAccount => 'Windows administrator account';

  @override
  String get pcAlertClock => 'When the computer\'s clock changes';

  @override
  String get pcAlertClockSubtitle =>
      'If the clock is unexpectedly moved forward or back while there is a time limit';

  @override
  String get balanceAskSent => 'More time requested';

  @override
  String get balanceAskSentHint => 'The answer will appear on this computer.';

  @override
  String get balanceAskFailed => 'Couldn\'t ask for more time';

  @override
  String get pcAlertAsk => 'When more time is requested';

  @override
  String get pcAlertAskSubtitle =>
      'If someone with a time limit asks for more time from the computer';

  @override
  String get auditBalanceAsk => 'More time requested';

  @override
  String get auditBalanceAnswer => 'Request for more time answered';

  @override
  String get auditBalanceHours => 'Allowed hours changed';

  @override
  String get auditBalanceExempt =>
      'App that doesn\'t count toward the limit changed';

  @override
  String get screenAdminConnectOff =>
      'This is turned off on the computer, so the \"screen is being viewed\" message stays. Allow it on the computer in Settings → Access to this PC.';

  @override
  String get screenStartWithIndicator => 'Start with indicator';

  @override
  String get adminModeIsOn => 'Admin Mode is open';

  @override
  String get elevationParentBody =>
      'There\'s a time limit, so enter the parent password. The password isn\'t saved.';

  @override
  String get elevationParentLabel => 'Parent password';

  @override
  String get elevationUseAccount => 'Open with a Windows account';

  @override
  String get elevationUseParent => 'Open with the parent password';

  @override
  String get elevationBlank =>
      'This Windows account has no password. Set one in Windows or use the parent password.';

  @override
  String get pcAlertParent => 'When the parent password is reset';

  @override
  String get pcAlertParentSubtitle =>
      'You\'re also notified if the black screen is closed';

  @override
  String get auditBalanceShare => 'Shared account setting changed';

  @override
  String get auditBalancePassword => 'Parent password setting';

  @override
  String get auditBalancePower =>
      'Shut down with the password on the black screen';

  @override
  String get auditBalanceShutdownLock => 'Password before shutdown setting';

  @override
  String get auditBalanceUnlock => 'Password entered on the black screen';

  @override
  String get auditBalanceShadeClosed => 'Black screen closed';

  @override
  String get auditByParent => 'Parent password';

  @override
  String get auditWhyBlank => 'The Windows account has no password';

  @override
  String get balanceParentNoPhone =>
      'Pair a phone first. Otherwise you can\'t reset a password you forget.';

  @override
  String get balanceChildStarted => 'Computer handed over';

  @override
  String get balanceChildStartedHint =>
      'Time is running. Taking it back needs the password';

  @override
  String get balanceChildFailed => 'Couldn\'t hand it over';

  @override
  String get auditBalanceChildOnly => 'Change whose time is counted';

  @override
  String get auditBalanceChildOn => 'Computer handed over';

  @override
  String get auditBalanceChildOff => 'Computer taken back';

  @override
  String get auditBalanceHolidays => 'Change holidays';

  @override
  String get auditBalanceKidSave => 'Person saved';

  @override
  String get auditBalanceKidRemove => 'Person deleted';

  @override
  String get auditBalanceProfile => 'Person using the account changed';

  @override
  String get auditBalanceOff => 'The time limit service was off';

  @override
  String get auditBalanceNewAccount => 'New account without a limit';

  @override
  String get auditBalanceQuick => 'Quick action from the phone';

  @override
  String get auditBalanceQuickKey => 'Quick action approval changed';

  @override
  String get auditBalanceGate => 'Allowed and blocked apps changed';

  @override
  String get auditBalanceAppAnswer => 'App permission request answered';

  @override
  String get auditBalanceCategory => 'App category changed';

  @override
  String get auditBalanceHomework => 'Homework time changed';

  @override
  String get auditBalanceBreaks => 'Break setting changed';

  @override
  String get auditBalanceTaskSave => 'Task saved';

  @override
  String get auditBalanceTaskRemove => 'Task deleted';

  @override
  String get auditBalanceTaskAnswer => 'Task answered';

  @override
  String get allBalanceTitle => 'Today on all computers';

  @override
  String get allBalanceLoading => 'Connecting…';

  @override
  String get sectionNetworkGuard => 'Network Guard';

  @override
  String get overviewNetworkGuard => 'Sites closed on this device';

  @override
  String get networkGuardLocal => 'Choose which device will send the rules';

  @override
  String get networkGuardInstall => 'Not installed';

  @override
  String get networkGuardUpdate => 'A new version is available';

  @override
  String get networkGuardAlertOffer =>
      'Get a notification if Network Guard stops?';

  @override
  String get pcAlertGuard => 'When Network Guard stops';

  @override
  String get pcAlertGuardSubtitle =>
      'You\'re told if this phone is the manager';

  @override
  String get guardHubHint => 'Closes the sites you choose';

  @override
  String get guardHubIntro =>
      'Closes the sites you choose on this device or on paired devices. Install the add-on on the device where you want sites closed.';

  @override
  String get guardHubDevices => 'Devices that can be supervised';

  @override
  String get guardHubNoReach => 'Couldn\'t reach it, tap to try again';

  @override
  String get guardHubAbsent => 'Not installed';

  @override
  String get guardHubNoManager => 'Installed, no manager chosen';

  @override
  String get guardHubOther => 'Another device manages the rules';

  @override
  String get guardHubManaged => 'This device manages the rules';

  @override
  String get guardHubProblem => 'Rules can\'t be applied';

  @override
  String get guardHubStopped => 'Not running, all sites are open';

  @override
  String guardHubHow(String device) {
    return 'Open Remote Control on $device and install it from the Network Guard page.';
  }

  @override
  String get guardHubInstall => 'Install on this device';

  @override
  String get guardHubInstalled => 'Installed on this device';

  @override
  String get guardRemove => 'Remove Network Guard from this device';

  @override
  String get guardRemoveHint => 'Remote Control stays installed';

  @override
  String get guardRemoveTitle => 'Remove Network Guard?';

  @override
  String get guardRemoveBody =>
      'The rules on this device are deleted and all sites open. The manager phone is told.';

  @override
  String get guardRemoveYes => 'Remove';

  @override
  String get guardRemoveFailed => 'Couldn\'t remove Network Guard';

  @override
  String get callAnswer => 'Answer';

  @override
  String callAnswerLabel(String caller) {
    return 'Answer the call on the phone: $caller';
  }

  @override
  String get callDecline => 'Decline';

  @override
  String callDeclineLabel(String caller) {
    return 'Decline the call: $caller';
  }

  @override
  String get callActionFailed =>
      'The phone couldn\'t do this, try on the phone';

  @override
  String get callActionsAllow => 'Answer from the computer';

  @override
  String get callActionsAllowHint =>
      'Paired computers can answer or decline the call. You talk on the phone.';

  @override
  String get btBackground => 'Stay connected in the background';

  @override
  String get btBackgroundHint =>
      'Stays connected when you switch apps or the screen turns off';

  @override
  String get lookLanguage => 'Language';

  @override
  String get comboSpace => 'Space';

  @override
  String get quickApproveUnavailable => 'Fingerprint isn\'t available';

  @override
  String get rootDesktop => 'Desktop';

  @override
  String get rootDocuments => 'Documents';

  @override
  String get rootDownloads => 'Downloads';

  @override
  String get rootPictures => 'Pictures';

  @override
  String get rootInternal => 'Internal storage';

  @override
  String get rootSdCard => 'SD card';

  @override
  String get rootLocalDisk => 'Local Disk';

  @override
  String get rootRemovable => 'Removable Disk';

  @override
  String get updateGroup => 'Update';

  @override
  String get updateAuto => 'Check for new versions';

  @override
  String get updateAutoHint =>
      'Checks for a new version once a day. None of your information is sent.';

  @override
  String get updateCheckNow => 'Check now';

  @override
  String get updateChecking => 'Checking…';

  @override
  String get updateNone => 'The app is up to date.';

  @override
  String get updateNoRelease => 'No version has been published yet.';

  @override
  String updateNew(String version) {
    return 'New version available: $version';
  }

  @override
  String get updateInstall => 'Install';

  @override
  String get updateRetry => 'Try again';

  @override
  String get updateLater => 'Later';

  @override
  String get updateNotes => 'What\'s new';

  @override
  String get updateHintPc =>
      'The app closes while installing and opens again by itself.';

  @override
  String get updateHintPhone =>
      'After downloading, Android asks you to confirm the install.';

  @override
  String updateDownloading(int percent) {
    return 'Downloading: $percent%';
  }

  @override
  String get updatePreparing => 'Preparing…';

  @override
  String get updateStarted =>
      'Installing. The app closes and opens again by itself.';

  @override
  String get updateWaiting => 'Waiting for Android\'s installation prompt.';

  @override
  String get updatePermission =>
      'Allow this app to install apps in the setting that opens, then try again.';

  @override
  String get updateCancelled =>
      'Not approved, so the update wasn\'t installed.';

  @override
  String get updateOffline =>
      'Couldn\'t check for a new version. Check your internet connection.';

  @override
  String get updateUntrusted =>
      'The downloaded file didn\'t pass the security check, so it wasn\'t installed.';

  @override
  String get updateBusy => 'Another update is in progress.';

  @override
  String get updateFailed => 'The update could not be completed.';

  @override
  String updateLastFailed(String version) {
    return 'Version $version couldn\'t be installed, the previous version is running.';
  }

  @override
  String get updateUnsupported =>
      'This copy can\'t update itself. Install the new version by hand.';

  @override
  String get sectionFolderSync => 'Folder sync';

  @override
  String get overviewFolderSync => 'Keep a folder the same on both devices';

  @override
  String get syncIntro =>
      'The two folders always stay the same. A file you delete in one is deleted in the other too and stays in the Silinenler folder for 30 days.';

  @override
  String get syncAdd => 'Add folder';

  @override
  String get syncPickPhone => 'First choose the folder on the phone';

  @override
  String get syncAccess =>
      '“All files access” permission is needed to read and write folders';

  @override
  String get syncUnsupported =>
      'This folder can\'t be synced. Choose a folder in the phone\'s storage.';

  @override
  String get syncWhole =>
      'You can\'t sync the whole storage. Choose a folder inside it.';

  @override
  String get syncOverlap => 'This folder overlaps one that is already synced';

  @override
  String syncPhoneSide(String path) {
    return 'Phone: $path';
  }

  @override
  String syncPcSide(String path) {
    return 'Computer: $path';
  }

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncAuto => 'Sync automatically on the home network';

  @override
  String get syncAutoHint =>
      'Changes appear within a few minutes, or up to 15 minutes while the app is closed';

  @override
  String get syncNever => 'Not synced yet';

  @override
  String get syncChecking => 'Comparing folders…';

  @override
  String syncRunning(int done, int total, String name) {
    return '$done / $total · $name';
  }

  @override
  String syncSame(String when) {
    return '$when: no changes';
  }

  @override
  String syncResult(String when, int sent, int received, int trashed) {
    return '$when: $sent sent, $received received, $trashed moved to trash';
  }

  @override
  String syncConflicts(int n) {
    return '$n files changed on both sides, both versions are kept';
  }

  @override
  String syncFailed(int n) {
    return '$n files couldn\'t be synced, they\'ll be tried again later';
  }

  @override
  String syncSkipped(int n) {
    return '$n files have characters in their names that Windows doesn\'t accept. Rename them on the phone.';
  }

  @override
  String syncAsk(int n) {
    return '$n files look deleted. Sync stopped in case it was a mistake.';
  }

  @override
  String get syncAskDelete => 'Move to trash on the other side too';

  @override
  String get syncAskRestore => 'Copy them back';

  @override
  String get syncRemove => 'Stop syncing';

  @override
  String get syncRemoveTitle => 'Stop syncing this folder?';

  @override
  String get syncRemoveBody => 'The files stay as they are on both devices.';

  @override
  String get syncErrorFolder =>
      'Couldn\'t find the folder on the computer, nothing changed';

  @override
  String get syncErrorLocal =>
      'Couldn\'t find the folder on the phone, nothing changed';

  @override
  String get syncErrorPhoneSpace => 'No space left on the phone';

  @override
  String get syncErrorTooMany => 'The folder has more than 50,000 files';

  @override
  String get syncErrorConnection =>
      'Couldn\'t reach the computer, the rest will sync later';

  @override
  String get syncErrorOther => 'Syncing didn’t finish';

  @override
  String get syncCancelled => 'Stopped, the rest will sync later';

  @override
  String get screenRecordStart => 'Record screen';

  @override
  String get screenRecordStop => 'Stop and save recording';

  @override
  String screenRecordFile(String name, String date) {
    return 'Screen recording $name $date';
  }

  @override
  String get screenRecordStarted =>
      'Recording started without sound. The other device shows that it\'s being recorded.';

  @override
  String screenRecordSaved(String path) {
    return 'Recording saved: $path';
  }

  @override
  String screenRecordSavedMany(int count, String path) {
    return 'Recording saved as $count files: $path';
  }

  @override
  String get screenRecordEmpty => 'No picture arrived to record';

  @override
  String get screenRecordFailed => 'The recording could not be saved';

  @override
  String get screenRecordNoIndicator =>
      'Recording didn\'t start because the other device couldn\'t show the \"recording\" message. Check that someone is signed in on the computer, or that notifications are on for the phone.';

  @override
  String get screenRecordUnsupported =>
      'This device\'s screen cannot be recorded';

  @override
  String get auditScreenRecord => 'Screen recording';

  @override
  String get guestAccess => 'Guest access';

  @override
  String get guestAccessHint => 'Show someone your screen for a while';

  @override
  String get guestCreate => 'Guest code';

  @override
  String get guestPickTitle => 'How long can the guest watch?';

  @override
  String get guestPickBody =>
      'A guest only sees your screen and can\'t touch anything.';

  @override
  String guestOffer(String time) {
    return 'A guest only sees your screen for $time.';
  }

  @override
  String guestLeft(String time) {
    return 'Guest · $time left';
  }

  @override
  String get guestMark => 'Guest';

  @override
  String get guestHere =>
      'You\'re a guest on this device and only see its screen. It disconnects when time is up.';

  @override
  String get guestEnded =>
      'Your guest time is over. Ask the owner for a new code to see it again.';

  @override
  String guestSasBody(String clientName) {
    return '$clientName wants to see your screen as a guest. Approve if the codes match, decline if they don\'t.';
  }

  @override
  String get errGuestStrict =>
      'Guests can\'t be invited while strict mode is on. Turn strict mode off first.';

  @override
  String get errGuestOnly => 'A guest can only watch the screen.';

  @override
  String get errAlreadyPaired =>
      'This device is already paired, it doesn\'t need a guest code.';

  @override
  String get screenStopGuest => 'The guest time is up';

  @override
  String get screenViewOnly => 'View only';

  @override
  String get auditGuest => 'Guest connected';

  @override
  String get guestInvite => 'Invite';

  @override
  String get voiceTitle => 'Voice command';

  @override
  String get voiceListening => 'Listening…';

  @override
  String get voiceStopped => 'Stopped listening';

  @override
  String get voiceRunning => 'Working…';

  @override
  String get voiceDone => 'Done';

  @override
  String get voiceWhich => 'On which device?';

  @override
  String voiceConfirm(String action, String device) {
    return '$device: $action. Unsaved work may be lost.';
  }

  @override
  String get voiceExamples =>
      'Say \"Lock the computer\", \"Set the volume to 30 percent\", \"Open Spotify\" or \"Find my phone\"';

  @override
  String get voiceAgain => 'Speak again';

  @override
  String get voiceNotUnderstood => 'I don\'t know this command.';

  @override
  String get voiceNoDevice => 'No paired device can do this.';

  @override
  String voiceUnsupported(String device) {
    return '$device can\'t do this.';
  }

  @override
  String voiceAppMissing(String name) {
    return 'No app named \"$name\" was found.';
  }

  @override
  String get voiceLocked => 'Locked';

  @override
  String voiceShutdownIn(int seconds) {
    return 'Shutting down in $seconds seconds. Say \"Cancel the shutdown\" to stop it.';
  }

  @override
  String voiceRestartIn(int seconds) {
    return 'Restarting in $seconds seconds. Say \"Cancel the restart\" to stop it.';
  }

  @override
  String get voicePowerCancelled => 'Shutdown cancelled';

  @override
  String get voiceNothingPending => 'No shutdown is pending';

  @override
  String voiceVolume(int volume) {
    return 'Volume $volume%';
  }

  @override
  String get voiceMuted => 'Muted';

  @override
  String get voiceRinging => 'The phone is ringing';

  @override
  String voiceOpened(String app) {
    return 'Opening $app';
  }

  @override
  String get voiceNeedsMic =>
      'Allow the microphone for voice commands. You can do it in the phone\'s settings.';

  @override
  String get voiceUnavailable =>
      'Speech recognition is missing or turned off on this phone.';

  @override
  String get voiceNoLanguage =>
      'Your phone doesn\'t recognize speech in this language. Download the language pack in the phone\'s settings.';

  @override
  String get voiceNoMatch => 'I didn\'t hear anything.';

  @override
  String get voiceNetwork => 'Speech recognition couldn\'t reach the internet.';

  @override
  String get voiceBusy => 'The microphone is in use.';

  @override
  String get voiceFailed => 'Speech recognition failed. Try again.';

  @override
  String get fingerTitle => 'Fingerprint approval';

  @override
  String get fingerRowHint => 'Fingerprint instead of a password';

  @override
  String get fingerHint =>
      'This phone approves instead of a user name and password';

  @override
  String get fingerGroup => 'Approval';

  @override
  String get fingerOff => 'Off';

  @override
  String get fingerMethod => 'How to approve';

  @override
  String get fingerAny => 'Fingerprint or phone passcode';

  @override
  String get fingerOnly => 'Fingerprint only';

  @override
  String get fingerOnlyHint => 'If someone else knows your phone passcode';

  @override
  String get fingerAdvice =>
      'One of your computers has a time limit. If that person knows your phone passcode, choose fingerprint only.';

  @override
  String get fingerAnyMissing =>
      'Only fingerprints work on this Android version';

  @override
  String get fingerOnlyMissing => 'This phone has no saved fingerprint';

  @override
  String get fingerMissing =>
      'First add a screen lock or fingerprint to your phone';

  @override
  String get fingerComputers => 'Computers';

  @override
  String get fingerPcOn => 'The password won\'t be asked again';

  @override
  String get fingerPcOff => 'The password is asked once, at the first approval';

  @override
  String get fingerPcPrompt =>
      'This computer asks for approval on its own screen';

  @override
  String get fingerPcOld => 'Update the app on this computer';

  @override
  String get fingerPcOffline => 'Not connected right now';

  @override
  String get fingerOpen => 'Turn on';

  @override
  String get fingerClose => 'Turn off';

  @override
  String get fingerChanged =>
      'Your computers will ask for the password once more';

  @override
  String get fingerOnce => 'Asked once. After that your fingerprint is enough.';

  @override
  String get fingerUsePassword => 'Use the password';

  @override
  String get auditElevationKey => 'Fingerprint approval setting';

  @override
  String get auditByKey => 'Fingerprint or passcode on the phone';

  @override
  String fingerSetup(String name) {
    return 'Turn on approval for $name';
  }

  @override
  String fingerOpened(String name) {
    return 'Turned on for $name';
  }

  @override
  String fingerClosed(String name) {
    return '$name will ask for the password again';
  }

  @override
  String get auditWhySignature => 'The phone\'s approval couldn\'t be verified';

  @override
  String get helpOnPc => 'On the computer';

  @override
  String get helpOnPhone => 'On the phone';

  @override
  String get helpOnBoth => 'On both devices';

  @override
  String get guideSkip => 'Skip';

  @override
  String get guideStart => 'Start';

  @override
  String get guideNext => 'Continue';

  @override
  String get guideLater => 'Later';

  @override
  String get guideShowCode => 'Show the code';

  @override
  String guidePage(int n, int total) {
    return 'Page $n of $total';
  }

  @override
  String get guideWelcome => 'Welcome';

  @override
  String get guideWelcomeBody =>
      'Control your computer from your phone and your phone from your computer. Let\'s set it up together.';

  @override
  String get guideDirection => 'Which device is in control?';

  @override
  String get guideDirectionBody =>
      'Choose one. You can add the other direction later.';

  @override
  String get guidePhoneControls => 'This phone controls';

  @override
  String get guidePhoneControlled => 'This phone is controlled';

  @override
  String get guidePcControls => 'This computer controls';

  @override
  String get guidePcControlled => 'This computer is controlled';

  @override
  String get guideController => 'Controls';

  @override
  String get guideControlled => 'Controlled';

  @override
  String get guideFeatures => 'What can you do?';

  @override
  String get guideFxMouse => 'Mouse and keyboard';

  @override
  String get guideFxPower => 'Sound and power';

  @override
  String get guideFxScreenBody =>
      'See the other device\'s screen and use it by touch.';

  @override
  String get guideFxFilesBody =>
      'Browse and open files, and send them both ways.';

  @override
  String get guideFxMouseBody =>
      'Your phone becomes the computer\'s mouse and keyboard.';

  @override
  String get guideFxPowerBody =>
      'Turn the sound down, lock the computer or shut it down.';

  @override
  String get guideFxNotesBody =>
      'See your phone\'s notifications on the computer.';

  @override
  String get guideFxBalanceBody =>
      'Set a daily time limit for the computer and the phone.';

  @override
  String get guideArtMessage => 'New message';

  @override
  String get guideArtPhoto => 'Holiday.jpg';

  @override
  String get guideArtReport => 'Report.pdf';

  @override
  String get guideArtNotes => 'Notes.txt';

  @override
  String get guideArtArrived => 'New';

  @override
  String get guideArtMinutes => '45 min';

  @override
  String get guideArtHours => '2 h';

  @override
  String get guideArtLeft => 'Time left';

  @override
  String get guideArtDaily => 'Daily time';

  @override
  String get guideFirst => 'Add your first device';

  @override
  String get guideOpenAndShow => 'Open the app and show the code.';

  @override
  String get guidePressShow => 'Press the Show the code button below.';

  @override
  String get guideAddOnPc => 'Press Add device and type the code.';

  @override
  String get guideAddOnPhone => 'Tap Add device and scan the code.';

  @override
  String get guideInstallPhone =>
      'If the phone doesn\'t have the app yet, install it there first.';

  @override
  String get guideInstallPc =>
      'If the computer doesn\'t have the app yet, install it there first.';

  @override
  String get guideAgain => 'Open the guide again';

  @override
  String get guideAgainHint => 'A four-page tour';

  @override
  String get guideEnableTitle => 'Allow remote control of this phone?';

  @override
  String get guideEnableBody =>
      'The code is only shown while it is on. You can turn it off in Settings.';

  @override
  String get guideEnableAction => 'Turn on';

  @override
  String get devicesFirstTitle => 'No devices yet';

  @override
  String get devicesFirstBody => 'Adding your first device takes two steps.';

  @override
  String get devicesFirstHow => 'How do I add one?';
}
