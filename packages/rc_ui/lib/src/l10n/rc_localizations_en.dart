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
  String get hostLabel => 'Address (IP)';

  @override
  String get portLabel => 'Port';

  @override
  String get codeLabel => 'Pairing code';

  @override
  String get codeHint =>
      'The 6-digit code shown on the PC\'s \"This device\" screen';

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
      'Confirm if this code matches the one on the PC screen. If it differs, cancel: someone may be intercepting the connection.';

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
      'Couldn\'t reach the device. Check that it is on, on the same network or VPN, and that the app is running.';

  @override
  String get errIdentityChanged =>
      'The device\'s identity has changed, so no connection was made for your safety. Remove the device and pair it again.';

  @override
  String get errRevoked =>
      'Pairing with this device was revoked. Remove it from the list and pair again.';

  @override
  String get errCommitment =>
      'Security verification failed; someone may be intercepting the connection. Pair again on a network you trust.';

  @override
  String get errRejected =>
      'Pairing was declined or the code expired. Create a new pairing code on the device and try again.';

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
      'Something went wrong. Try again; if it keeps happening, restart the app.';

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
      'On the phone, scan the QR code from the \"Add device\" screen, or enter the code below together with this computer\'s IP address.';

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
      'Couldn\'t connect to the background service: it isn\'t running or this Windows user isn\'t allowed to use it. Restart the PC; if that doesn\'t help, reinstall the app.';

  @override
  String get serviceRetry => 'Try again';

  @override
  String get pairingFailed => 'Pairing couldn\'t be completed';

  @override
  String get noPairedClients => 'No paired controllers';

  @override
  String get pairingExpired => 'The code has expired';

  @override
  String timeLeft(String time) {
    return 'Time left: $time';
  }

  @override
  String sasApproveBody(String clientName) {
    return '$clientName wants to connect. Approve if the code on the phone matches this one; decline if it differs.';
  }

  @override
  String revokeConfirm(String name) {
    return 'Revoke access for $name? It will have to be paired again to reconnect.';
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
      'Unsaved work may be lost. When this is off, an app can block the action.';

  @override
  String get confirmSleepTitle => 'Put the computer to sleep?';

  @override
  String get confirmHibernateTitle => 'Hibernate the computer?';

  @override
  String get cannotWakeWarning =>
      'You can\'t wake the computer from the phone; you\'ll have to go to it to turn it back on.';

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
    return 'Reconnecting… (attempt $n)';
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
    return 'Remove $name? You\'ll have to pair again to use it.';
  }

  @override
  String get removeAction => 'Remove';

  @override
  String get errPairingFailed =>
      'Pairing ended unexpectedly. Try again; if it keeps happening, update both apps.';

  @override
  String get errNotPaired =>
      'The device no longer recognizes this controller (pairing was removed). Remove it from the list and pair again.';

  @override
  String get errVersion =>
      'The app on the device can\'t talk to this version. Update the app on both sides to the same version.';

  @override
  String get errBadRequest =>
      'The device didn\'t understand the request. Update the app on both sides to the same version.';

  @override
  String get errPermission =>
      'The device didn\'t allow this. Grant the required permission on the device and try again.';

  @override
  String get errNotFound =>
      'The item wasn\'t found on the device; it may have been deleted or moved. Refresh the list.';

  @override
  String get errConflict =>
      'This conflicts with another operation, or an item with the same name exists. Wait a moment and try again.';

  @override
  String get errUnavailable =>
      'The device can\'t do this right now. Try again shortly.';

  @override
  String get errNoSession =>
      'No user is signed in on the PC. Someone has to sign in on the PC for this.';

  @override
  String get errInternal =>
      'An error occurred on the device. Try again; if it keeps happening, restart the app on the device.';

  @override
  String get errProtocol =>
      'The device\'s reply couldn\'t be understood. Update the app on both sides to the same version.';

  @override
  String get clientNameHint =>
      'Shown under this name in the PC\'s list of paired devices.';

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
  String get filesSearchHint =>
      'Type the name or part of it. File contents aren\'t searched.';

  @override
  String get filesSearching => 'Searching… Takes up to 20 seconds.';

  @override
  String get filesSearchNone => 'No matching file or folder';

  @override
  String get filesSearchNoneSoFar =>
      'Time ran out and nothing was found. Open a folder and search there.';

  @override
  String get filesSearchMore =>
      'The search reached its limit; there may be more matches. Narrow the search or open a folder and search there.';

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
    return '“$folder” has too many items to list at once; nothing was downloaded';
  }

  @override
  String transferFolderTooBig(String max) {
    return 'The folder has more than $max files; download its subfolders separately';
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
      'The Recycle Bin can\'t be used because no user is signed in on the PC. Items will be deleted and can\'t be restored.';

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
      'The folder has too many items; only the first 10,000 are shown.';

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
      'The file had changed on the PC; it was downloaded from the start';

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
      'The desktop and taskbar will close; getting them back may require signing in at the PC. Unsaved work may be lost.';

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
      'Back, Home, Recent apps and locking the screen. Doesn\'t read screen content.';

  @override
  String get permAllFiles => 'Access to all files';

  @override
  String get permAllFilesHint =>
      'Browse, download and upload the phone\'s files from the computer.';

  @override
  String get permNotificationPolicy => 'Do Not Disturb access';

  @override
  String get permNotificationPolicyHint =>
      'Silence the ringer from the computer.';

  @override
  String get permBatteryOptimization => 'Unrestricted battery use';

  @override
  String get permBatteryOptimizationHint =>
      'Keeps connections alive while the screen is off.';

  @override
  String get permNotifications => 'Notifications';

  @override
  String get permNotificationsHint =>
      'An ongoing notification with a Stop button while remote control is on.';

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
      'This device has no recycle bin; items will be deleted and can\'t be restored.';

  @override
  String get filesPermanentNoBinBody =>
      'Items will be deleted and can\'t be restored.';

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
      'View the PC\'s screen and use its mouse and keyboard remotely.';

  @override
  String get screenSecureDesktop =>
      'The secure desktop is open on the PC (UAC prompt or lock screen). Admin approval is needed to see and control it.';

  @override
  String get screenElevationNeeded => 'Approval needed for admin control';

  @override
  String get screenElevatedWindow =>
      'The front window is running as administrator; approval is needed to control it.';

  @override
  String get screenElevate => 'Approve';

  @override
  String get adminMode => 'Admin Mode';

  @override
  String get adminModeHint =>
      'Opened with a password for protected actions and administrator windows';

  @override
  String get adminModeLocalHint =>
      'Opened with a password to change these settings and pairings';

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
    return 'The content of entry $id has been changed.';
  }

  @override
  String auditProblemMissingOne(int id) {
    return 'Entry $id has been deleted.';
  }

  @override
  String auditProblemMissing(int from, int to) {
    return 'Entries $from – $to have been deleted.';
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
  String get strictModeHint =>
      'Every remote action requires Admin Mode. Viewing status and ending a stream stay available.';

  @override
  String get strictModeRemote =>
      'Strict mode is on for this computer. Admin Mode is required to continue.';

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
  String get remotePcSettingsHint =>
      'Changing these requires Admin Mode. Paired devices and automations are shown while Admin Mode is open.';

  @override
  String get thisDeviceMark => 'This device';

  @override
  String get revokeSelfBody =>
      'This device will no longer be able to manage the computer, and the computer will be removed from the list.';

  @override
  String get elevationIdle => 'Admin Mode duration';

  @override
  String get elevationIdleHint => 'Closes after this long without activity';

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
      'Enter the Windows password of the user signed in on the PC. The password isn\'t stored.';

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
    return 'Too many wrong attempts. Try again in $minutes min $seconds sec.';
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
      'Asked before remotely controlling administrator windows and UAC prompts.';

  @override
  String get elevationMethodPassword => 'Windows password';

  @override
  String get elevationMethodPasswordHint =>
      'The password of the user signed in on the PC is entered on the controller';

  @override
  String get elevationMethodPrompt => 'Approval on the PC';

  @override
  String get elevationMethodPromptHint =>
      'The person at the PC answers \"Yes\" within 60 seconds';

  @override
  String settingSaveFailed(String error) {
    return 'Couldn\'t save the setting: $error';
  }

  @override
  String get screenCaptureFailed =>
      'Couldn\'t capture the keyboard; system shortcuts stay on this PC';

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
      'Not allowed on the remote PC. Turn it on there: Settings → Access to this PC → Remote Ctrl+Alt+Del.';

  @override
  String get errSasUnsupported =>
      'The version on the remote PC doesn\'t support this; update that PC.';

  @override
  String get allowSas => 'Remote Ctrl+Alt+Del';

  @override
  String get allowSasHint =>
      'Can be sent from another PC. Changes a Windows policy; it is restored when you turn this off';

  @override
  String get screenSelf => 'This PC can\'t control its own screen.';

  @override
  String get screenFullscreen => 'Full screen';

  @override
  String get screenExitFullscreen => 'Exit full screen';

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
      'Once approved (Windows password or approval on the PC), the \"screen is being viewed\" indicator on the PC turns off. It must be allowed on the PC.';

  @override
  String get screenErrIndicatorNotAllowed =>
      'The PC doesn\'t allow hiding the indicator. It can be allowed on the PC under Settings → Access to this PC.';

  @override
  String get screenIndicatorHidden => 'The indicator on the PC was turned off';

  @override
  String get allowHiddenIndicator =>
      'Hide the indicator for administrator connections';

  @override
  String get allowHiddenIndicatorHint =>
      'The \"Screen is being viewed\" indicator can be hidden; every connection is logged';

  @override
  String get screenShareSection => 'Screen sharing';

  @override
  String get keepSharing => 'Keep screen sharing ready';

  @override
  String get keepSharingHint =>
      'You approve once; capture waits while no PC is connected. The screen recording icon stays on.';

  @override
  String get autoConsent => 'Approve screen recording automatically';

  @override
  String get autoConsentHint =>
      'When a PC asks for the screen, the approval prompt is accepted automatically. Requires accessibility permission.';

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
  String get sideMenuShow => 'Open side menu (Ctrl+B)';

  @override
  String get sideMenuHide => 'Close side menu (Ctrl+B)';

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
      'Devices you connect to see you under this name';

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
  String get downloadDirSubtitle => 'Where downloaded files are saved';

  @override
  String get downloadDirDefault => 'Downloads';

  @override
  String get downloadDirReset => 'Save to Downloads';

  @override
  String get downloadDirResetAction => 'Reset';

  @override
  String get fileSortTitle => 'Sorting';

  @override
  String get fileSortSubtitle => 'Files open in this order';

  @override
  String get autoReconnectTitle => 'Reconnect automatically';

  @override
  String get autoReconnectSubtitle =>
      'Tries again on its own if the connection is lost';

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
  String get addressSubtitle => 'Used when adding manually';

  @override
  String get portTitle => 'Port';

  @override
  String get noNetwork => 'No network connection';

  @override
  String get mobileDataTitle => 'Use mobile data?';

  @override
  String get mobileDataBody =>
      'This network looks metered. The transfer may use your mobile data.';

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
      'The last image of a closed stream is shown dimmed. It is only kept in memory and is erased when the app closes.';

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
      'Keys such as Ctrl, Esc and F1 below the computer\'s screen';

  @override
  String get showStatsTitle => 'Show stream info';

  @override
  String get showStatsSubtitle => 'Frame rate and latency';

  @override
  String get controlSection => 'Control';

  @override
  String get releaseKeyTitle => 'Keyboard release key';

  @override
  String get releaseKeySubtitle => 'Returns a captured keyboard to this PC';

  @override
  String get releaseKeyValue => 'Right Ctrl';

  @override
  String get touchModeTitle => 'Touch mode';

  @override
  String get touchModeSubtitle => 'While controlling a PC screen';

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
  String get addressNameHint => 'Optional; for example Home or Tailscale';

  @override
  String get addressNew => 'New address';

  @override
  String get addressNewSubtitle =>
      'All addresses are tried together; ones you add aren\'t deleted automatically';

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
  String get hiddenFilesSubtitle => 'In the Files section';

  @override
  String get removeDeviceSubtitle => 'You\'ll have to pair again to use it';

  @override
  String get pairedControllers => 'Paired controllers';

  @override
  String get newController => 'New controller';

  @override
  String get newControllerHint => 'With a QR code or 6-digit code';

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
      'Asks for admin approval; the file stays on this PC';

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
      'Couldn\'t export the log. Choose a writable folder on this PC; network drives can\'t be used.';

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
      'On the device to be managed, open the This device page and press \"Pair a new device\". A QR code and a 6-digit code appear.';

  @override
  String get helpPairing2 =>
      'On the device that will be the controller, choose \"Add device\" on the Devices page; scan the QR code on a phone, or enter the address, port and 6-digit code.';

  @override
  String get helpPairing3 =>
      'Confirm if the verification code is the same on both screens. If it differs, cancel: someone may be intercepting.';

  @override
  String get helpConnection => 'Connection problems';

  @override
  String get helpConnection1 =>
      'The device to be managed must be on and on the same network or VPN. On a PC the network profile must be Private: Windows Settings, Network & internet.';

  @override
  String get helpConnection2 =>
      'If the device isn\'t listed, add it by address. The address is shown on that device under Settings → Connection; the port is 47800.';

  @override
  String get helpConnection3 =>
      'Away from home, use a VPN such as Tailscale and add the VPN address as an extra address under Settings → Devices. Don\'t open ports on your router.';

  @override
  String get helpScreen => 'Screen and keyboard';

  @override
  String get helpScreen1 =>
      'When connected from PC to PC, clicking the image moves the keyboard to the remote PC. To get it back, press and release right Ctrl on its own; without a right Ctrl, use Ctrl+Alt+Shift+K.';

  @override
  String get helpScreen2 =>
      'Win+L and Ctrl+Alt+Del always act on the PC in front of you. For the remote PC, use the buttons in the screen\'s top bar.';

  @override
  String get helpScreen3 =>
      'If there is no image while the lock screen or an administrator window is open, use \"Connect as administrator\".';

  @override
  String get helpFiles => 'Files';

  @override
  String get helpFiles1 =>
      'You can transfer files in both directions. The Transfers page shows transfers for all devices.';

  @override
  String get helpFiles2 =>
      'If the connection is lost, a transfer resumes where it left off after reconnecting. You are asked first on mobile data.';

  @override
  String get helpFiles3 =>
      'For files on a phone, \"Access to all files\" must be granted on that phone.';

  @override
  String get helpPermissions => 'Phone permissions';

  @override
  String get helpPermissions1 =>
      'To manage a phone, turn on remote control on it under Settings → Access to this phone.';

  @override
  String get helpPermissions2 =>
      'Permissions are in the same section. Accessibility is needed for back, home and lock; it doesn\'t read screen content.';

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
  String get messagesPcHint => 'Chat with paired devices';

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
  String get callHint =>
      'Starts once the person at the computer accepts. Audio and video go directly between the two devices and aren\'t recorded.';

  @override
  String get callReceive => 'Receive audio';

  @override
  String get callReceiveHint =>
      'Turns on the computer\'s microphone; you hear the other side';

  @override
  String get callSend => 'Send audio';

  @override
  String get callSendHint =>
      'Turns on your microphone; your voice plays on the computer';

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
    return 'Your microphone is on; $name can hear you';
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
      'The call wasn\'t started because its indicator couldn\'t be shown on the computer';

  @override
  String get callEndIndicatorLost =>
      'The call ended because its indicator closed on the computer';

  @override
  String get callEndNoApp =>
      'Remote Control couldn\'t be opened on the computer';

  @override
  String get callEndAppClosed =>
      'The call ended because the app on the computer closed';

  @override
  String get callEndMedia =>
      'Couldn\'t open the microphone or camera. Check that it is connected and allowed in Windows or phone settings.';

  @override
  String get callEndConnect =>
      'Couldn\'t connect the two devices. Check that they are on the same network.';

  @override
  String get callEndConnection =>
      'The call ended because the connection was lost';

  @override
  String get callEndAdminMode => 'The call ended because Admin Mode closed';

  @override
  String get callEndOther => 'Call ended';

  @override
  String get callMicDenied =>
      'To send audio, allow the microphone on the phone or turn off Send audio';

  @override
  String callCooldown(int n) {
    return 'It was just declined. You can ask again in $n seconds.';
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
      'Turns on the computer\'s camera; you see the other side';

  @override
  String get callVideoReceive => 'Receive video';

  @override
  String get callVideoSend => 'Send video';

  @override
  String get callVideoSendHint =>
      'Turns on your camera; you are shown on the computer';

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
    return 'Your camera is on; $name can see you';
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
    return 'Couldn\'t open: $media. Check that it is connected and not used by another app.';
  }

  @override
  String get callCameraDenied =>
      'To send video, allow the camera on the phone or turn off Send video';

  @override
  String get callCameraBusy =>
      'Your camera is currently sending video to the computer. First stop This device → Use phone as camera.';

  @override
  String get callCameraFailed => 'Couldn\'t switch the camera';

  @override
  String get cameraInCall =>
      'Your camera is being used in the call. End the call first, or turn off your camera in it.';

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
    return '$title is still open; it may be waiting for an answer on the PC';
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
    return '$name isn\'t in the PC\'s list; refreshing the list';
  }

  @override
  String get clipboardTitle => 'Clipboard';

  @override
  String clipboardAuto(String device) {
    return 'Sync clipboard: $device';
  }

  @override
  String get clipboardHintPhone =>
      'Text you copy on the computer comes to this phone. Text you copy on the phone goes to the computer while this app is open or as soon as you open it.';

  @override
  String get clipboardHintPc =>
      'Text you copy on one device is copied to the other.';

  @override
  String get clipboardHintToPhone =>
      'Text you copy on this PC is also copied to the phone. For the phone\'s text to come here, this PC must be paired in the phone\'s app.';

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
    return 'Last: $time · Content marked as private wasn\'t transferred';
  }

  @override
  String clipboardLastTooLarge(String time) {
    return 'Last: $time · The text is too long and wasn\'t transferred (128 KB at most)';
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
      'Install the driver from the computer: in Remote Control on the computer, Settings → Access to this PC → Gamepad driver → Install. Then restart the computer and check again here.';

  @override
  String get padSetupGroup => 'Gamepad';

  @override
  String get padSetupTitle => 'Gamepad driver';

  @override
  String get padSetupHint =>
      'Needed to use the phone as a gamepad. Downloaded from the official addresses and installed.';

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
      'Installing… USB devices may disconnect briefly.';

  @override
  String get padSetupConfirmTitle => 'Install the gamepad driver?';

  @override
  String get padSetupConfirmBody =>
      'Two programs are downloaded from their official GitHub pages (about 40 MB) and installed:\n\n• usbip-win2 0.9.8.1 — driver (BSD-2-Clause)\n• VIIPER 0.10.1 — gamepad server (GPL-3.0)\n\nWindows asks for admin approval. USB devices (keyboard, mouse, disk) may disconnect briefly during installation; save your open files. You\'ll need to restart the computer at the end.\n\nThe driver runs in the Windows kernel; a faulty version can cause a blue screen. Creating a restore point first is recommended.';

  @override
  String get padSetupCancelled =>
      'Admin approval wasn\'t given; nothing was installed.';

  @override
  String get padSetupOffline =>
      'Couldn\'t download. Check the internet connection and try again.';

  @override
  String get padSetupUntrusted =>
      'The downloaded file didn\'t pass the security check; it wasn\'t installed.';

  @override
  String get padSetupInstallerFailed =>
      'The driver\'s installer failed. Restart the computer and try again.';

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
  String get sendTextNoPc =>
      'There is no paired computer. Pair your computer in the Remote Control app first.';

  @override
  String get sendTextEmpty => 'There is no text to send.';

  @override
  String get sendTextTooLarge => 'The text is too long (128 KB at most).';

  @override
  String get sendTextOther => 'Another computer';

  @override
  String get sendTextOldAgent =>
      'The app on the computer is an old version. Update it and try again.';

  @override
  String get clipboardRemoteOff =>
      'Clipboard sharing is off on the other device';

  @override
  String get allowClipboard => 'Clipboard sharing';

  @override
  String get allowClipboardHint =>
      'Paired devices can get text copied on this PC and write text to its clipboard';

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
  String get mirrorSwitchHint =>
      'New notifications appear as Windows alerts. When you close the window, the app keeps running next to the clock';

  @override
  String get mirrorOffHint =>
      'While this is off, no notifications are taken from the phone.';

  @override
  String get noNotifications => 'No open notifications on the phone';

  @override
  String get notificationsNoPermission =>
      'Notification sharing is off on the phone. In the phone\'s app, turn on Settings → Access to this phone → Notification sharing and grant the Android permission it asks for.';

  @override
  String get notificationsUnsupported =>
      'The app on the phone doesn\'t support notification sharing. Update the app.';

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
      'Paired computers that ask for it can see and close this phone\'s notifications. The content of messages and bank notifications is visible too';

  @override
  String get notificationAccessNeeded =>
      'Android notification access is needed';

  @override
  String get notificationAccessNeededHint =>
      'Allow Remote Control on the screen that opens. If Android says \"Restricted setting\", allow restricted settings from the three-dot menu on the app info screen';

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
      'Restart the PC and try again. If you use VIIPER, make sure usbip-win2 is installed too. If it continues, remove and reinstall the driver.';

  @override
  String get padDriverExposed =>
      'The gamepad server (VIIPER) is open to other devices on the network. Close VIIPER on the PC; Remote Control starts it itself, open only to this PC.';

  @override
  String get padDriverNoSession =>
      'No user is signed in on the PC. Sign in on the PC and try again.';

  @override
  String get padUnsupported =>
      'The version on this PC doesn\'t support the gamepad. Update the app on the PC.';

  @override
  String padLimit(int max) {
    return 'A PC can have at most $max gamepads and all are in use. Turn off the gamepad on another phone.';
  }

  @override
  String get padCheckAgain => 'Check again';

  @override
  String get padProfiles => 'Ready-made layouts';

  @override
  String get padMine => 'My layouts';

  @override
  String get padMineEmpty =>
      'You can copy a ready-made layout and change the position, size and sensitivity of its buttons for your game.';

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
  String get padRaceHint =>
      'Tilt the phone like a steering wheel; analog throttle and brake';

  @override
  String get padShooter => 'Shooter';

  @override
  String get padShooterHint => 'Aim by turning the phone while holding LT';

  @override
  String get padFlight => 'Flight';

  @override
  String get padFlightHint =>
      'Steer by tilting; the throttle stays where you leave it';

  @override
  String get padFight => 'Fighting / classic';

  @override
  String get padFightHint => 'Large D-pad and six large buttons';

  @override
  String get padVibration => 'Vibration';

  @override
  String get padVibrationHint => 'The game\'s vibration is felt on the phone';

  @override
  String get padOnlineWarning =>
      'Online games: anti-cheat in some games rejects virtual gamepads or may penalize the account. If you aren\'t sure, don\'t use it in online games.';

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
      'This phone doesn\'t have the required motion sensor; use the touch stick.';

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
  String get padButtonL3 => 'L3 (press left stick)';

  @override
  String get padButtonR3 => 'R3 (press right stick)';

  @override
  String get padEditorPart => 'Selected part';

  @override
  String padHiddenPart(String name) {
    return '$name (hidden)';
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
      'When off, aiming only works while LT is held';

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
      'No network or app on the computer is needed; mouse, keyboard and gamepad work';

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
      'Windows didn\'t accept the input. This doesn\'t work on the lock screen or on admin approval prompts.';

  @override
  String get inputNotWorking => 'Not working?';

  @override
  String get inputNetHint =>
      'Windows doesn\'t accept this on the lock screen or in windows running as administrator. When the phone is connected over Bluetooth, it works there too.';

  @override
  String get btStarting => 'Preparing Bluetooth…';

  @override
  String get btUnsupported => 'This phone can\'t act as a Bluetooth keyboard';

  @override
  String get btUnsupportedHint =>
      'The phone\'s manufacturer turned this feature off; the app can\'t turn it on. You can manage the computer over Wi-Fi: open the computer from the Devices page.';

  @override
  String get btPermission => 'Bluetooth permission is needed';

  @override
  String get btPermissionHint =>
      'Grant the “Nearby devices” permission so the phone can connect to the computer as a keyboard. Location isn\'t requested.';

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
      'If another app is using the phone as a keyboard, close it and try again.';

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
      'The computer must be on, nearby and have Bluetooth on. If it still fails, add it again with the steps below.';

  @override
  String get btRefused =>
      'The computer doesn\'t recognize the phone as a keyboard';

  @override
  String get btRefusedHint =>
      'The computer was reached but refused the connection. It was most likely paired while this page was closed. Remove the pairing on both sides with the steps below and add it again while this page is open.';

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
  String get btAddOld =>
      'This page must stay open until pairing finishes. A computer paired from the phone\'s Bluetooth settings, or while this page is closed, won\'t recognize the phone as a keyboard.';

  @override
  String get btAdd1 =>
      '1. If the computer was paired with the phone before, remove that pairing on both sides: remove the phone in Windows, and unpair the computer in the phone\'s Bluetooth settings. Then come back to this page.';

  @override
  String get btAdd2 => '2. Make the phone visible and stay on this page.';

  @override
  String get btAdd3 =>
      '3. In Windows, open Settings → Bluetooth & devices → Add device → Bluetooth and choose this phone.';

  @override
  String get btAdd4 =>
      '4. If the code is the same on both screens, confirm on both sides.';

  @override
  String get btDiscoverable => 'Make phone visible';

  @override
  String get btSettings => 'Bluetooth settings';

  @override
  String get btSafety =>
      'This doesn\'t go through the app on the computer: the app\'s permissions and device list don\'t apply here. To remove access, delete the phone from Windows\' Bluetooth devices.';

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
      'Must match the layout in Windows; otherwise wrong letters appear.';

  @override
  String get btLayoutTr => 'Turkish Q';

  @override
  String get btLayoutUs => 'English (US)';

  @override
  String get btPadHint =>
      'Some games don\'t see this gamepad; turn on Steam Input in Steam. For games, the Wi-Fi gamepad on the computer\'s page is recommended. The Bluetooth gamepad has no vibration.';

  @override
  String get btPadStopped => 'The Bluetooth connection was lost.';

  @override
  String get viewerBlocked =>
      'Programs and scripts can\'t be opened here; they can only be downloaded.';

  @override
  String get viewerLoading => 'Opening file…';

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
  String get shortcutName => 'Name (optional)';

  @override
  String get shortcutKeysNote =>
      'The combination goes to the front window on the computer. Windows running as administrator don\'t receive it; Ctrl + Alt + Delete can\'t be sent.';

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
  String get pcAudioHint =>
      'Listen to the computer\'s sound on this phone; permission is asked on the computer first';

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
  String get allowAudioHint =>
      'When off, permission is asked here if a paired device wants to listen to this PC\'s sound';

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
      'Lowers sound quality; uses about 170 MB per hour on mobile data, 700 MB at full quality';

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
      'Access to photos is needed to back up your photos to the computer. Photos on the phone aren\'t changed or deleted.';

  @override
  String get backupAllow => 'Grant permission';

  @override
  String get backupNoAccess =>
      'Access to photos wasn\'t granted. You can grant the Photos permission to the app in the phone\'s Settings';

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
    return 'Stopped; $n files backed up';
  }

  @override
  String backupNoConnection(int n) {
    return 'Couldn\'t reach the computer; $n files backed up, the rest will continue later';
  }

  @override
  String get backupUnpaired => 'The computer removed the pairing; pair again';

  @override
  String get backupBadFolder =>
      'Can\'t write to the folder on the computer; choose another folder';

  @override
  String photoBackedUp(String name) {
    return '$name, backed up';
  }

  @override
  String get autoBackupTitle => 'Back up automatically on home network';

  @override
  String get autoBackupSubtitle =>
      'Photos taken from now on are copied to the computer while the phone is on the Wi-Fi you are connected to now';

  @override
  String get autoBackupAllFolders => 'Other folders too';

  @override
  String get autoBackupAllFoldersSubtitle =>
      'Screenshots, downloads and photos from apps';

  @override
  String get autoBackupAccess =>
      'Allow access to all photos for automatic backup';

  @override
  String get autoBackupWifi => 'Connect to your home Wi-Fi first';

  @override
  String get autoBackupAway =>
      'The computer isn\'t on the same network as the phone; turn this on at home';

  @override
  String autoBackupLast(String when, int n) {
    return 'Last backup $when: $n files';
  }

  @override
  String autoBackupUnfinished(String when) {
    return 'The backup on $when didn\'t finish; the rest will continue later';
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
      'The computer\'s disk is full; choose another folder or free up space';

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
      'Processes whose bell you tapped in Apps → Processes';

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
      'A computer that sees notifications can reply to messages on your behalf and press notification buttons';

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
      'The notification has changed or closed; not sent';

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
  String get sendFilesNoConnection =>
      'Connection lost; the file couldn\'t be sent';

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
    return 'Last: $time · The image is too large and wasn\'t transferred (16 MB at most)';
  }

  @override
  String get clipboardImagesBoth => 'Sync images too';

  @override
  String get findPhone => 'Find my phone';

  @override
  String get findPhoneHint => 'Rings loudly even when the phone is silent';

  @override
  String get findPhoneRinging =>
      'The phone is ringing; it stops when unlocked or after two minutes';

  @override
  String get findPhoneStart => 'Ring';

  @override
  String get findPhoneStop => 'Silence';

  @override
  String get findPhoneOff =>
      'Off on the phone. Turn it on in the phone\'s app under Settings → Access to this phone.';

  @override
  String get findPhoneAllowHint =>
      'Paired computers can ring this phone even when it is silent';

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
      'The device hasn\'t been seen on this network yet; the rule starts working once it connects';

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
      'Whether the device is present is read from the local network; the app doesn\'t have to be open on the phone. If the phone\'s Wi-Fi turns off, it counts as gone too.';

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
      'The rule doesn\'t run if the computer is asleep at that time. Shutdown is announced two minutes ahead and can be cancelled.';

  @override
  String get automationBatteryNote =>
      'Doesn\'t run while the computer is plugged in. Shutdown is announced two minutes ahead and can be cancelled.';

  @override
  String get automationHistory => 'Rule history';

  @override
  String get automationHistoryHint => 'Recently run rules';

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
      'Paired phones can connect over Bluetooth when there is no network. The screen, files and sound still need Wi-Fi.';

  @override
  String get btPairHint =>
      'Pairing will be done over Bluetooth. Open Remote Control on the computer and enter the code from Add device. You won\'t have to pair again on Wi-Fi.';

  @override
  String get btTunnelFailed =>
      'Couldn\'t reach it over Bluetooth. The computer needs Remote Control 1.15.1 or later with Bluetooth on.';

  @override
  String get btPadOnly =>
      'While on Bluetooth, the gamepad works as the phone\'s Bluetooth gamepad.';

  @override
  String get errNeedsNetwork =>
      'This can\'t be done over a Bluetooth connection. Connect to Wi-Fi and try again.';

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
      'The choice returns to Automatic when the device disconnects.';

  @override
  String get linkFellBack =>
      'The path you chose couldn\'t be reached. The connection is Automatic again.';

  @override
  String get linkChooseFailed =>
      'Couldn\'t connect this way. The previous connection continues.';

  @override
  String get linkStopsStream =>
      'The screen stream stops when switching to Bluetooth.';

  @override
  String get linkSwitch => 'Switch';

  @override
  String get screenNoVideo =>
      'Connected, but no image is arriving. The computer\'s screen may be off or locked, or Windows may not allow screen capture. Turn on the screen and try again.';

  @override
  String get homeControlsTitle => 'Home screen shortcuts';

  @override
  String get homeControlsUse => 'Shortcuts control this computer';

  @override
  String get homeControlsSubtitle =>
      'Home screen widget and quick settings tiles: lock, mute/unmute, mouse, \"Child is using\". Add them from the phone\'s home screen and quick settings';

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
      'When the phone rings, the caller is shown and the ringer can be silenced from here. When you close the window, the app keeps running next to the clock';

  @override
  String get callShowNeedsPhone =>
      'First turn on Settings → Access to this phone → Share incoming calls on the phone';

  @override
  String get callShare => 'Share incoming calls';

  @override
  String get callShareHint =>
      'The caller\'s name is shown on paired computers and the ringer can be silenced from there. Independent of notification sharing';

  @override
  String get sectionCamera => 'Camera';

  @override
  String get cameraOverview => 'Use the phone as the computer\'s camera';

  @override
  String get cameraHowTitle => 'Start the camera on the phone';

  @override
  String get cameraHowSteps =>
      '1. Open Remote Control on the phone.\n2. On the This device page, tap Use phone as camera.\n3. Choose this computer and tap Start camera.\n\nThe video opens here automatically.';

  @override
  String get cameraPrivacy =>
      'The camera can only be started from the phone; the computer can\'t turn it on.';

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
  String get cameraRotationHint =>
      'Turns the video 90 degrees if it is sideways or upside down';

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
  String get cameraEndError =>
      'The camera turned off because of a problem. Try starting it again.';

  @override
  String get cameraPhoneTitle => 'Use phone as camera';

  @override
  String get cameraPhoneHint =>
      'The video opens on the computer you choose; sound isn\'t sent';

  @override
  String get cameraTarget => 'Computer that will see it';

  @override
  String get cameraNoPc =>
      'There is no paired computer. Pair a computer from the This device page first.';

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
      'Can\'t start without camera permission. You can grant it in the app\'s settings.';

  @override
  String get cameraOpenSettings => 'Open settings';

  @override
  String get cameraStartFailed =>
      'Couldn\'t start the camera. Reopen the app and try again.';

  @override
  String get cameraPowerHint =>
      'The phone heats up and its battery drains quickly during long use; keep it charging.';

  @override
  String get cameraEverywhere => 'Use in all apps';

  @override
  String get cameraEverywhereHint =>
      'While the camera is on, it appears as Remote Control Kamera in Zoom, Teams and browsers';

  @override
  String get cameraEverywhereOn =>
      'Choose Remote Control Kamera in your calling app';

  @override
  String get cameraEverywhereWindows11 =>
      'Requires Windows 11. The video opens in this app.';

  @override
  String get cameraEverywhereNotInstalled =>
      'This feature comes with the installer. Reinstall Remote Control from its setup package.';

  @override
  String get cameraEverywhereDenied =>
      'Windows didn\'t allow it. In Settings > Privacy & security > Camera, allow desktop apps and turn the switch on again.';

  @override
  String get cameraEverywhereFailed =>
      'The camera couldn\'t be shared with other apps. Turn the switch off and on again.';

  @override
  String get elevationAccountRequired =>
      'This computer has a time limit. Admin Mode needs the name and password of a Windows administrator account.';

  @override
  String get elevationNotAdmin =>
      'This account can\'t open it. Use a Windows administrator account without a time limit.';

  @override
  String get elevationAccountBody =>
      'This computer has a time limit. Enter the name and password of a Windows administrator account on the computer. The password isn\'t stored.';

  @override
  String get elevationAccountLabel => 'Administrator account name';

  @override
  String get sectionBalance => 'Digital balance';

  @override
  String get overviewBalance => 'Time spent on the computer and daily limit';

  @override
  String get balanceHint =>
      'Time is counted while signed in and unlocked. The counter pauses after 5 minutes without input or sound.';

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
  String get balanceUsedToday => 'Used today';

  @override
  String get balanceCurrent => 'On screen now';

  @override
  String balanceLimitValue(String time) {
    return 'Daily limit: $time';
  }

  @override
  String balanceLeft(String time) {
    return '$time left';
  }

  @override
  String get balanceOver => 'Time is up';

  @override
  String get balanceSkipped => 'Not applied today';

  @override
  String get balanceActionWarn => 'Only warn';

  @override
  String get balanceActionLock => 'Lock';

  @override
  String get balanceActionLabel => 'When time is up';

  @override
  String get balanceChange => 'Change';

  @override
  String get balanceAdd => 'Set a limit';

  @override
  String get balanceNoLimit => 'No daily limit';

  @override
  String get balanceAdminAccount => 'This is an administrator account';

  @override
  String get balanceNoOtherAdmin =>
      'Another Windows administrator account without a limit is needed first';

  @override
  String get balanceSkipToday => 'Don\'t apply today';

  @override
  String get balanceSkipHint => 'The limit returns by itself tomorrow';

  @override
  String get balanceRemoveTitle => 'Remove limit';

  @override
  String get balanceRemove => 'Remove';

  @override
  String balanceRemoveConfirm(String name) {
    return 'Remove the daily limit for $name?';
  }

  @override
  String get balanceClockBehind => 'The computer\'s clock was turned back';

  @override
  String balanceClockBehindHint(String day) {
    return 'The counter is waiting on $day. If the clock is right, correct the day; counted time isn\'t lost.';
  }

  @override
  String get balanceAlign => 'Correct';

  @override
  String balanceDialogTitle(String name) {
    return '$name: daily limit';
  }

  @override
  String get balanceHoursLabel => 'Hours';

  @override
  String get balanceMinutesLabel => 'Minutes';

  @override
  String get balanceAdminWarning =>
      'This person is a Windows administrator and can stop the counter. For the limit to work, change their account to a standard account.';

  @override
  String balanceElevationNote(String admins) {
    return 'While there is a limit, Admin Mode only opens with the password of a Windows administrator account: $admins. Make sure you know its password.';
  }

  @override
  String get balanceSave => 'Save';

  @override
  String balanceTrayLeft(String time) {
    return 'Time left: $time';
  }

  @override
  String get balanceTrayOver => 'Today\'s time is up';

  @override
  String get balanceTraySkipped => 'The time limit isn\'t applied today';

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
  String balanceAppsOf(String name) {
    return '$name: apps';
  }

  @override
  String get balanceUnderMinute => 'less than 1 min';

  @override
  String balanceMoreApps(int n) {
    return '$n more apps';
  }

  @override
  String get balanceAddApp => 'Limit an app';

  @override
  String get balanceAppHint => 'Time is only counted while the app is in front';

  @override
  String get balancePickApp => 'Choose app';

  @override
  String get balancePick => 'Choose';

  @override
  String get balanceSearchApp => 'Search apps';

  @override
  String get balanceNoApps => 'No apps found';

  @override
  String get balanceAppLockHint =>
      'The screen only locks while this app is in front. Whoever unlocks it has 60 seconds to close the app.';

  @override
  String get balanceApplyAgain => 'Apply again today';

  @override
  String balanceAppRemoveConfirm(String name, String app) {
    return 'Remove the $app limit for $name?';
  }

  @override
  String get balanceActionDim => 'Black out';

  @override
  String get balanceActionSleep => 'Sleep';

  @override
  String get balanceDimHint =>
      'All screens go black. Programs aren\'t closed; the computer can be shut down or the account switched from there.';

  @override
  String get balanceAppDimHint =>
      'The screen only goes black while this app is in front. It comes back when another app is opened.';

  @override
  String get balanceSleepHint =>
      'The computer goes to sleep. If woken, it sleeps again after 60 seconds.';

  @override
  String balanceAsking(String name) {
    return '$name is asking for more time';
  }

  @override
  String balanceAskingApp(String name, String app) {
    return '$name is asking for more time for $app';
  }

  @override
  String get balanceAnswer => 'Answer';

  @override
  String balanceGive(int n) {
    return 'Give $n minutes';
  }

  @override
  String get balanceDeny => 'Decline';

  @override
  String balanceExtra(String time) {
    return '$time extra time today';
  }

  @override
  String get balanceAskMore => 'Ask for more time';

  @override
  String get balanceAskShort => 'Ask';

  @override
  String get balanceAskMoreHint =>
      'The request goes to the administrator\'s phone';

  @override
  String get balanceAskSent => 'More time requested';

  @override
  String get balanceAskSentHint => 'The answer will appear on this computer.';

  @override
  String get balanceAskFailed => 'Couldn\'t ask for more time';

  @override
  String get balanceAskOffer =>
      'Notify this phone when more time is requested?';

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
  String get balanceNow => 'Applies now';

  @override
  String get balanceNowNone => 'The limit isn\'t applied';

  @override
  String balanceNowExempt(String name) {
    return '$name doesn\'t count toward the limit';
  }

  @override
  String get balanceNowDayOff => 'No limit is applied today';

  @override
  String get balanceNowSkipped => 'The limit was paused for today';

  @override
  String balanceNowLimit(String state) {
    return 'Daily limit: $state';
  }

  @override
  String balanceNowAppLimit(String name, String state) {
    return '$name limit: $state';
  }

  @override
  String balanceHoursClosed(String time) {
    return 'Outside allowed hours, starts at $time';
  }

  @override
  String balanceHoursOpen(String time) {
    return 'Allowed hours end at $time';
  }

  @override
  String get balanceNotCounted => 'Doesn\'t count toward the limit';

  @override
  String get balanceOffDays => 'Days without a limit';

  @override
  String balanceOffDaysValue(String days) {
    return 'Not applied: $days';
  }

  @override
  String get balanceHoursTitle => 'Allowed hours';

  @override
  String get balanceNoHours => 'No allowed hours set';

  @override
  String get balanceHoursHint =>
      'The computer can only be used during the hours you choose';

  @override
  String balanceHoursDialog(String name) {
    return '$name: allowed hours';
  }

  @override
  String get balanceHoursNote =>
      'On the chosen days the computer can only be used during these hours. Days you don\'t choose are unrestricted. The daily limit still applies within these hours.';

  @override
  String get balanceHoursActionLabel => 'When the hours end';

  @override
  String get balanceHoursRemove => 'Remove hours';

  @override
  String balanceHoursRemoveConfirm(String name) {
    return 'Remove allowed hours for $name?';
  }

  @override
  String get balanceFrom => 'Start';

  @override
  String get balanceTo => 'End';

  @override
  String get balanceOvernight => 'Ends the next day.';

  @override
  String get balanceWindowSame => 'Start and end can\'t be the same.';

  @override
  String get balanceWindowNoDay => 'Choose at least one day.';

  @override
  String get balanceWindowAdd => 'Add time range';

  @override
  String get balanceWindowRemove => 'Delete time range';

  @override
  String get balanceExemptAdd => 'App that doesn\'t count toward the limit';

  @override
  String get balanceExemptHint =>
      'While this app is in front, time isn\'t counted and no limit is applied';

  @override
  String get balanceExemptRemove => 'Remove';

  @override
  String get auditBalanceHours => 'Allowed hours changed';

  @override
  String get auditBalanceExempt =>
      'App that doesn\'t count toward the limit changed';

  @override
  String get screenAdminConnectOff =>
      'Not allowed on the computer: the \"screen is being viewed\" notice stays visible even in Admin Mode. Allow it on the computer: Settings → Access to this PC.';

  @override
  String get screenStartWithIndicator => 'Start with indicator';

  @override
  String get adminModeIsOn => 'Admin Mode is open';

  @override
  String get balanceShared => 'Shared account';

  @override
  String get balanceSharedHint =>
      'Children use this account too. When time is up the screen goes black and opens with a password';

  @override
  String get balanceSharedParent =>
      'When time is up the screen goes black and opens with the parent password';

  @override
  String balanceSharedAccount(String account) {
    return 'When time is up the screen goes black and opens with the Windows password of $account';
  }

  @override
  String balanceShareTitle(String name) {
    return '$name: shared account';
  }

  @override
  String get balanceShareBody =>
      'When time is up all screens go black and a password is asked. After entering it you choose how long to keep the computer open. Enter the password once so we know you remember it; it isn\'t stored.';

  @override
  String get balanceShareTurnOn => 'Turn on';

  @override
  String get balanceShareFirst => 'Make it a shared account first';

  @override
  String balanceShareFirstBody(String name) {
    return '$name is this computer\'s only administrator account. A limit can\'t be set because no other account could unlock it when time is up.\n\nIf you make the account shared, the screen goes black when time is up and asks for a password. You enter it and continue.';
  }

  @override
  String get balanceShareMake => 'Make shared account';

  @override
  String get balanceNowParent => 'A parent is using it, time isn\'t counted';

  @override
  String get balanceParentTitle => 'Parent password';

  @override
  String get balanceParentNone => 'No parent password';

  @override
  String get balanceParentNoneHint =>
      'If you set one, the black screen opens with it instead of the Windows password';

  @override
  String balanceParentNoneAccount(String account) {
    return 'The black screen opens with the Windows password of $account. You can set a separate password';
  }

  @override
  String get balanceParentIsSet => 'Parent password is on';

  @override
  String get balanceParentIsSetHint =>
      'Only this password opens the black screen';

  @override
  String get balanceParentSet => 'Set';

  @override
  String get balanceParentRemove => 'Remove parent password';

  @override
  String get balanceParentRemoveHint =>
      'The Windows password opens the screen again';

  @override
  String get balanceParentRemote => 'If forgotten, reset only from the phone';

  @override
  String get balanceParentRemoteHint =>
      'Someone who learns the Windows password can\'t change the parent password on this computer. If you lose the phone as well, the password can\'t be reset.';

  @override
  String get balanceParentRemoteOn => 'Limit resetting to the phone';

  @override
  String get balanceParentRemoteOff => 'Allow resetting on the computer';

  @override
  String get balanceParentSetTitle => 'Set parent password';

  @override
  String get balanceParentChangeTitle => 'Change parent password';

  @override
  String get balanceParentCurrent => 'Current parent password';

  @override
  String get balanceParentNew => 'New parent password';

  @override
  String get balanceParentRepeat => 'New password again';

  @override
  String get balanceParentShort => 'Enter at least 4 characters';

  @override
  String get balanceParentDiffer => 'The two passwords don\'t match';

  @override
  String get balanceParentForgot => 'I forgot the password';

  @override
  String get balanceParentForgotBody =>
      'Reset with a Windows administrator account. Paired phones are notified.';

  @override
  String get balanceParentForgotRemote =>
      'If you forgot it, reset it from the paired phone.';

  @override
  String get balanceParentProof =>
      'Enter the name and password of a Windows administrator account. The password isn\'t stored.';

  @override
  String get elevationParentBody =>
      'This computer has a time limit. Enter the parent password. The password isn\'t stored.';

  @override
  String get elevationParentLabel => 'Parent password';

  @override
  String get elevationUseAccount => 'Open with a Windows account';

  @override
  String get elevationUseParent => 'Open with the parent password';

  @override
  String get elevationBlank =>
      'This Windows account has no password. Set one in Windows or use a parent password.';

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
  String get auditBalanceUnlock => 'Password entered on the black screen';

  @override
  String get auditBalanceShadeClosed => 'Black screen closed';

  @override
  String get auditByParent => 'Parent password';

  @override
  String get auditWhyBlank => 'The Windows account has no password';

  @override
  String get balanceSharedAdminWarning =>
      'While in this account the child counts as a Windows administrator and can stop the counter. The strongest option is a separate standard account for them.';

  @override
  String get balanceParentNoPhone =>
      'Pair a phone first; otherwise a forgotten password can never be reset.';

  @override
  String get balanceChildOnly => 'Don\'t count my time';

  @override
  String get balanceChildOnlyHint =>
      'Time only runs while \"A child is using it now\" is on. If you forget to turn it on when handing over the computer, no limits are applied';

  @override
  String get balanceChild => 'A child is using it now';

  @override
  String get balanceChildOnHint =>
      'Time is running. Turning this off asks for the password';

  @override
  String get balanceChildOffHint =>
      'Time isn\'t running and no limits are applied. Turning this on also closes Admin Mode on this computer';

  @override
  String get balanceChildStarted => 'Child is using';

  @override
  String get balanceChildStartedHint =>
      'Time is running. Turning this off asks for the password';

  @override
  String get balanceChildFailed => 'Couldn\'t turn on';

  @override
  String get auditBalanceChildOnly => 'Change whose time is counted';

  @override
  String get auditBalanceChildOn => 'A child is using it';

  @override
  String get auditBalanceChildOff => 'A parent is using it';

  @override
  String get balanceDaysSame => 'Same every day';

  @override
  String get balanceDaysWeek => 'Weekdays and weekend';

  @override
  String get balanceDaysEach => 'Each day separately';

  @override
  String get balanceDaysSchool => 'Weekdays';

  @override
  String get balanceDaysWeekend => 'Weekend';

  @override
  String get balanceDayFree => 'No limit';

  @override
  String get balanceDaysNone => 'Give time to at least one day';

  @override
  String get balanceSchoolNight => 'Fill in school night hours';

  @override
  String get balanceSchoolNightHint =>
      'Ends at 20:30 Sunday to Thursday and at 22:00 on Friday and Saturday. You can change the hours afterwards';

  @override
  String get balanceHolidays => 'Holidays';

  @override
  String get balanceHolidayAdd => 'Add holiday';

  @override
  String get balanceHolidayPick => 'First and last day of the holiday';

  @override
  String get balanceHolidayHint =>
      'On holidays, Saturday\'s time and hours apply. The day before a holiday counts as a Friday, the last day before school as a Sunday. Applied to all accounts';

  @override
  String balanceHolidayLong(int days) {
    return 'A holiday can be at most $days days long';
  }

  @override
  String get balanceHolidayOverlap => 'These days overlap with another holiday';

  @override
  String get auditBalanceHolidays => 'Change holidays';

  @override
  String get balanceKids => 'Children';

  @override
  String get balanceKidsHint =>
      'Each child\'s time, limits and usage are kept separately. They can use the same Windows account';

  @override
  String get balanceKidAdd => 'Add child';

  @override
  String get balanceKidAddShort => 'Add';

  @override
  String get balanceKidEdit => 'Name and age';

  @override
  String get balanceKidName => 'Child\'s name';

  @override
  String get balanceKidAge => 'Age range (optional)';

  @override
  String get balanceKidNoAge => 'No age range chosen';

  @override
  String balanceKidAgeValue(String age) {
    return 'Age $age';
  }

  @override
  String get balanceKidWho => 'Who is using it?';

  @override
  String balanceKidOf(String account) {
    return 'Child using $account';
  }

  @override
  String get balanceKidNone => 'Not a child';

  @override
  String get balanceKidUser => 'Child using the account';

  @override
  String balanceKidUserHint(String name) {
    return '$name. Time is recorded to their profile and their limits are applied';
  }

  @override
  String get balanceKidUserNone =>
      'Not chosen. The account\'s own limits are applied';

  @override
  String get balanceKidLimitNote =>
      'The limit is applied in the account where this child is selected. In a shared account, or if a parent password is set, the black screen opens with the password';

  @override
  String get balanceKidRemoveTitle => 'Delete profile';

  @override
  String get balanceKidRemove => 'Delete';

  @override
  String balanceKidRemoveConfirm(String name) {
    return 'Delete the profile for $name?';
  }

  @override
  String get balanceKidRemoveBody =>
      'Their limits and usage records are deleted too. Their limits will no longer be applied in the linked account';

  @override
  String get balancePreset => 'Suggested settings';

  @override
  String get balancePresetHint =>
      'Time and hours by age; you can change them later';

  @override
  String get balancePresetShow => 'Show';

  @override
  String get balancePresetApply => 'Apply';

  @override
  String balancePresetTitle(String age) {
    return 'Suggestion for age $age';
  }

  @override
  String balancePresetSchool(String time) {
    return 'Weekdays $time a day';
  }

  @override
  String balancePresetFree(String time) {
    return 'Weekend $time a day';
  }

  @override
  String get balancePresetNote =>
      'This is a starting suggestion, not an official rule. It replaces the current daily time and allowed hours; app limits stay.';

  @override
  String get auditBalanceKidSave => 'Child profile saved';

  @override
  String get auditBalanceKidRemove => 'Child profile deleted';

  @override
  String get auditBalanceProfile => 'Child using the account changed';

  @override
  String get childTitle => 'My time and rules';

  @override
  String get childNobody => 'No one is signed in on the computer';

  @override
  String get childNoLimit => 'No time limit';

  @override
  String childUsed(String time) {
    return '$time used today';
  }

  @override
  String get childRules => 'Rules';

  @override
  String get childComputer => 'Computer time';

  @override
  String get childToday => 'Used today';

  @override
  String childThen(String what) {
    return 'When time is up: $what';
  }

  @override
  String get childThenWarn => 'only a warning is shown';

  @override
  String get childThenLock => 'the screen locks';

  @override
  String get childThenDim => 'the screen goes black';

  @override
  String get childThenSleep => 'the computer goes to sleep';

  @override
  String get childWhyHours =>
      'It is outside the allowed hours. That\'s why the screen may go black or lock.';

  @override
  String get childWhyLimit =>
      'Today\'s time is over. That\'s why the screen may go black or lock. It starts again tomorrow.';

  @override
  String childWhyApp(String app) {
    return 'Today\'s time for $app is over. Other apps stay open.';
  }

  @override
  String get childSeen => 'What can be seen?';

  @override
  String get childSeenApps => 'Which app was open and for how long';

  @override
  String get childSeenAppsHint =>
      'App names and times are kept on this computer for 90 days. A parent can see them on their phone by day and as a weekly summary. They aren\'t sent to any server on the internet';

  @override
  String get childSeenLog => 'Time and rule changes';

  @override
  String get childSeenLogHint =>
      'Time running out, requests for more time and changed rules are kept for 180 days';

  @override
  String get childSeenPhone => 'What a paired phone can do';

  @override
  String get childSeenPhoneHint =>
      'It can open the computer\'s screen, open windows and files. A notice is shown at the top while the screen is being viewed; it may not appear if a parent allowed hiding it in settings. It can also record the screen to a video; the notice always appears while recording';

  @override
  String get childUnseen => 'What digital balance doesn\'t record';

  @override
  String get childUnseenHint =>
      'Your messages, what you type, window titles and the pages you visit';

  @override
  String get balancePrivate => 'Other accounts';

  @override
  String get balancePrivateHint =>
      'Their usage and rules are only shown while Admin Mode is open';

  @override
  String get balancePrivateShow => 'Show';

  @override
  String get protectTitle => 'Protection';

  @override
  String protectCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open gaps',
      one: '1 open gap',
    );
    return '$_temp0';
  }

  @override
  String get protectHint =>
      'The time limit is strong enough that a child can\'t get past it without breaking the computer, but it isn\'t unbreakable. You carry out the steps below; the app doesn\'t change Windows settings.';

  @override
  String get protectDoors => 'Open gaps';

  @override
  String get protectNoDoors => 'No known gaps';

  @override
  String get protectNoDoorsHint =>
      'Accounts and the Windows permission setting were checked';

  @override
  String protectDoorAdmin(String account) {
    return '$account is a Windows administrator';
  }

  @override
  String get protectDoorAdminHint =>
      'A child using this account can stop the service. Make the account standard';

  @override
  String get protectDoorUac =>
      'Windows permission prompts don\'t ask for a password';

  @override
  String get protectDoorUacHint =>
      'Answering \"Yes\" in the administrator window is enough. You can make it ask for a password with the step below';

  @override
  String protectDoorUnlimited(String account) {
    return '$account has no limit';
  }

  @override
  String get protectDoorUnlimitedHint =>
      'If a child can open this account, no limit is applied. Set a limit or don\'t share the account\'s password';

  @override
  String get protectSteps => 'To make it stronger';

  @override
  String get protectAccount =>
      'A separate standard account for the child (strongest)';

  @override
  String get protectAccountSteps =>
      '1. Windows Settings → Accounts → Other users → Add account.\n2. Leave the account type as \"Standard User\".\n3. Use a strong password on your own account and don\'t share it with the child.\n4. Come back to this page and set a limit on the new account or choose the child\'s profile.';

  @override
  String get protectUac => 'Make Windows permission prompts ask for a password';

  @override
  String get protectUacSteps =>
      'Important on a shared account. If your account has no password, set one first; otherwise this step has no effect.\n1. Type \"cmd\" in Start and choose \"Run as administrator\".\n2. Paste this line:\nreg add HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Policies\\System /v ConsentPromptBehaviorAdmin /t REG_DWORD /d 1 /f\nTo undo it, use 5 instead of the 1 at the end.';

  @override
  String get protectPhone => 'Don\'t pair the child\'s phone';

  @override
  String get protectPhoneSteps =>
      'A paired phone sees everyone\'s usage on this computer and manages it remotely. If the child\'s phone is paired, remove it under Settings → Devices. Use a screen lock on your own phone.';

  @override
  String get protectSafe => 'Safe Mode and starting another system';

  @override
  String get protectSafeSteps =>
      'In Safe Mode, or in another system started from USB, the limit most likely won\'t work; this wasn\'t tested and sends no notification. A child can get there from Windows\' recovery menu.\n1. Turn on Windows Settings → Privacy & security → Device encryption (or BitLocker) and keep the recovery key to yourself.\n2. Setting a password in the computer\'s BIOS/UEFI makes starting from USB harder. Don\'t forget it; it is hard to recover.';

  @override
  String get protectAlerts =>
      'Your phone is notified if the service stays off for more than 3 minutes or a new Windows account is created. Time while the computer is off or asleep isn\'t counted.';

  @override
  String get auditBalanceOff => 'The time limit service was off';

  @override
  String get auditBalanceNewAccount => 'New account without a limit';

  @override
  String get quickTitle => 'Quick actions from the phone';

  @override
  String get quickFinger => 'Approve with fingerprint';

  @override
  String get quickFingerHint =>
      'For pause, resume and give time, this phone\'s fingerprint or screen lock is asked for instead of the password. Don\'t turn this on if your child\'s fingerprint is registered on this phone';

  @override
  String get quickPause => 'Pause';

  @override
  String get quickPauseShort => 'Pause';

  @override
  String get quickPauseHint =>
      'The screen goes black immediately and time doesn\'t run. Ends when you resume or at midnight';

  @override
  String get quickPaused => 'Paused';

  @override
  String get quickPausedHint => 'The screen is black, time isn\'t running';

  @override
  String get quickResume => 'Resume';

  @override
  String get quickGive => 'Give time';

  @override
  String get quickGiveShort => 'Give time';

  @override
  String get quickGiveHint =>
      'Extra time for today without waiting for a request';

  @override
  String quickPauseTitle(String name) {
    return '$name: pause';
  }

  @override
  String quickResumeTitle(String name) {
    return '$name: resume';
  }

  @override
  String quickGiveTitle(String name) {
    return '$name: give time';
  }

  @override
  String get quickConfirm => 'Approve';

  @override
  String get quickUsePassword => 'Use password';

  @override
  String get balanceNowPaused => 'Paused, time isn\'t counted';

  @override
  String get auditBalanceQuick => 'Quick action from the phone';

  @override
  String get auditBalanceQuickKey => 'Quick action approval changed';

  @override
  String get gateTitle => 'Allowed and blocked apps';

  @override
  String gateHint(String name) {
    return 'When a closed app comes to the front in $name, the screen goes black; it comes back when another app is opened. Websites aren\'t affected.';
  }

  @override
  String get gateAllOpen => 'All apps are open';

  @override
  String gateOnlyAllowed(int n) {
    return 'Only allowed apps are open ($n)';
  }

  @override
  String gateBlockedCount(int n) {
    return '$n blocked';
  }

  @override
  String get gateAllowOnly => 'Only apps I allow can open';

  @override
  String get gateAllowOnlyHint =>
      'Apps not in the list don\'t open. The desktop, File Explorer, Settings and Windows\' own tools stay open';

  @override
  String get gateAllowed => 'Allowed';

  @override
  String get gateBlocked => 'Blocked';

  @override
  String get gateAddAllowed => 'Allow an app';

  @override
  String get gateAddAllowedHint => 'The time limit still applies';

  @override
  String get gateAddBlocked => 'Block an app';

  @override
  String get gateAddBlockedHint => 'Doesn\'t open even if time is left';

  @override
  String get gateToday => 'Used today and not in the list';

  @override
  String get gateAllow => 'Allow';

  @override
  String get gateBlock => 'Block';

  @override
  String balanceNowBlocked(String app) {
    return '$app is closed for this account';
  }

  @override
  String get childGateAllow => 'Only these apps can open';

  @override
  String get childGateNone => 'No apps have been allowed yet';

  @override
  String get childGateBlock => 'Closed apps';

  @override
  String get auditBalanceGate => 'Allowed and blocked apps changed';

  @override
  String get gateOpen => 'All apps can open';

  @override
  String get gateOpenHint => 'Only the ones you block are closed';

  @override
  String get gateNew => 'New apps ask for permission';

  @override
  String get gateNewHint =>
      'Apps installed now can open. Apps added later open once you allow them; the child asks from the black screen and the request comes to your phone';

  @override
  String get gateSuggested => 'Suggested for this age';

  @override
  String get gateNewAsks => 'New app asks for permission';

  @override
  String gateAsking(String name, String app) {
    return '$name is asking to use $app';
  }

  @override
  String get gateAskingHint =>
      'If you allow it, it opens; if not, it is added to the blocked apps';

  @override
  String get gateDeny => 'Block';

  @override
  String get childGateNew => 'A new app opens when a parent allows it';

  @override
  String get childGateAsked => 'Permission requested, waiting for an answer';

  @override
  String get auditBalanceAppAnswer => 'App permission request answered';

  @override
  String get categoryTitle => 'App categories';

  @override
  String get categoryNavHint => 'Games, video, chat, study';

  @override
  String get categoryHint =>
      'Time set on a category is shared by all apps in it. Categories are guessed; if one is wrong, tap the app to correct it. Applies to all accounts. Games and videos opened in a browser count toward the browser\'s time.';

  @override
  String get categoryGame => 'Games';

  @override
  String get categoryVideo => 'Video';

  @override
  String get categoryChat => 'Chat';

  @override
  String get categoryStudy => 'Study';

  @override
  String get categoryNone => 'Uncategorized';

  @override
  String get categoryAuto => 'Choose automatically';

  @override
  String get categoryManual => 'Chosen manually';

  @override
  String get categoryAdd => 'Another app';

  @override
  String get categoryLimit => 'Limit a category';

  @override
  String get categoryLimitHint => 'For example, shared time for all games';

  @override
  String get categoryShared => 'Shared time';

  @override
  String get auditBalanceCategory => 'App category changed';

  @override
  String get homeworkTitle => 'Homework time';

  @override
  String get homeworkHint => 'Only study apps open during the hours you choose';

  @override
  String homeworkDialog(String name) {
    return '$name: homework time';
  }

  @override
  String get homeworkNote =>
      'During these hours only apps in the Study category, File Explorer and Settings open; everything else goes black. If homework needs a browser, set the browser to Study on the App categories page.';

  @override
  String get homeworkRemove => 'Remove homework time';

  @override
  String homeworkOn(String when) {
    return 'It\'s homework time, ends $when';
  }

  @override
  String get childHomework => 'Only study apps open during these hours';

  @override
  String balanceNowHomework(String app) {
    return 'Homework time: $app is closed';
  }

  @override
  String get auditBalanceHomework => 'Homework time changed';

  @override
  String get weekNav => 'Weekly summary';

  @override
  String weekTitle(String name) {
    return '$name: weekly summary';
  }

  @override
  String get weekOlder => 'Previous week';

  @override
  String get weekNewer => 'Next week';

  @override
  String get weekTotal => 'Total';

  @override
  String get weekAverage => 'Daily average';

  @override
  String get weekPrevious => 'Previous seven days';

  @override
  String get weekExtra => 'Extra time given';

  @override
  String weekOff(String time) {
    return 'Records are incomplete: the service was off for $time';
  }

  @override
  String get weekOffHint =>
      'The Remote Control service wasn\'t running while the computer was on. Usage during that time isn\'t in this summary';

  @override
  String get weekDays => 'Days';

  @override
  String weekDayExtra(String time) {
    return '$time extra time';
  }

  @override
  String weekDayOff(String time) {
    return '$time without records';
  }

  @override
  String get weekCategories => 'Categories';

  @override
  String get weekApps => 'Most used';

  @override
  String get breaksTitle => 'Breaks and eye rest';

  @override
  String get breaksHint =>
      'Reminder or mandatory break after a long time at the screen';

  @override
  String get breaksSet => 'Set up';

  @override
  String breaksDialog(String name) {
    return '$name: breaks';
  }

  @override
  String get breaksEyes => 'Eye rest reminder';

  @override
  String get breaksEyesHint =>
      'Every 20 minutes, reminds to look into the distance for 20 seconds';

  @override
  String get breaksEvery => 'A break every how many minutes?';

  @override
  String get breaksNone => 'No breaks';

  @override
  String breaksMinutes(int count) {
    return '$count min';
  }

  @override
  String get breaksLength => 'How long should a break last?';

  @override
  String get breaksForce => 'Mandatory break';

  @override
  String get breaksForceHint =>
      'The screen is black during the break; it is announced one minute ahead. The parent password ends the break. When off, there is only a reminder';

  @override
  String breaksForced(int every, int length) {
    return '$length min mandatory break every $every minutes';
  }

  @override
  String breaksReminder(int every, int length) {
    return '$length min break reminder every $every minutes';
  }

  @override
  String get breaksEyesOn => 'eye rest';

  @override
  String get balanceNowRest => 'On a break';

  @override
  String get auditBalanceBreaks => 'Break setting changed';

  @override
  String get taskTitle => 'Tasks';

  @override
  String get taskHint =>
      'Time earned by finishing tasks. The child says “I\'m done” on the computer; once you approve, the time is added to that day\'s limit.';

  @override
  String taskCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tasks',
      one: '1 task',
    );
    return '$_temp0';
  }

  @override
  String get taskDaily => 'Every day';

  @override
  String get taskDailyHint => 'When off, the task is deleted once approved';

  @override
  String taskBonus(int count) {
    return 'Earns $count min';
  }

  @override
  String taskBonusFor(String app, int count) {
    return 'Earns $count min for $app';
  }

  @override
  String get taskWaiting => 'Waiting for approval';

  @override
  String get taskDone => 'Approved today';

  @override
  String get taskDenied => 'Not approved';

  @override
  String get taskAdd => 'Add task';

  @override
  String get taskAddShort => 'Add';

  @override
  String get taskEdit => 'Edit task';

  @override
  String get taskName => 'Task';

  @override
  String get taskMinutes => 'How much time should it earn?';

  @override
  String get taskWhere => 'Where should the time be added?';

  @override
  String get taskNoLimit =>
      'Set a daily time first; earned time is added to it';

  @override
  String get taskApproveTitle => 'Done';

  @override
  String get taskApprove => 'Approve';

  @override
  String get taskNotYet => 'Not done yet';

  @override
  String get taskRemove => 'Delete task';

  @override
  String taskRemoveConfirm(String name) {
    return 'Delete $name?';
  }

  @override
  String taskAsking(String account, String name) {
    return '$account finished the task: $name';
  }

  @override
  String taskApproveGive(int count) {
    return 'Approve, give $count min';
  }

  @override
  String get taskFinished => 'I\'m done';

  @override
  String get auditBalanceTaskSave => 'Task saved';

  @override
  String get auditBalanceTaskRemove => 'Task deleted';

  @override
  String get auditBalanceTaskAnswer => 'Task answered';

  @override
  String get allBalanceTitle => 'Today on all computers';

  @override
  String get allBalanceHint => 'Children\'s time in one place';

  @override
  String get allBalanceTotal => 'Total today';

  @override
  String allBalanceOn(int count) {
    return 'on $count computers';
  }

  @override
  String get allBalanceMissing =>
      'Some computers couldn\'t be read; the total may be incomplete.';

  @override
  String get allBalanceSeparate =>
      'Accounts with the same name are added up. Each computer has its own limit: when time is up on one, it continues on the other. To limit the total, split the time between computers.';

  @override
  String get allBalanceNoReach => 'Unreachable';

  @override
  String get allBalanceLoading => 'Connecting…';

  @override
  String get allBalanceNone => 'No accounts with a limit';

  @override
  String get allBalanceNoneHint => 'Tap to set time';

  @override
  String get sectionNetworkGuard => 'Network Guard';

  @override
  String get overviewNetworkGuard => 'Sites closed on this device';

  @override
  String get networkGuardLocal => 'Choose which device will send the rules';

  @override
  String get networkGuardInstall =>
      'Not installed; closes chosen sites on this device';

  @override
  String get networkGuardUpdate => 'A new version is available';

  @override
  String get networkGuardAlertOffer =>
      'Get a notification if Network Guard stops?';

  @override
  String get pcAlertGuard => 'When Network Guard stops';

  @override
  String get pcAlertGuardSubtitle =>
      'Only if this phone is the manager; you\'re also told if it is removed';

  @override
  String get guardHubHint => 'Close chosen sites on your devices';

  @override
  String get guardHubIntro =>
      'Closes the sites you choose on this device or on paired devices. The add-on is only installed on the device to be supervised; each device supervises its own internet.';

  @override
  String get guardHubDevices => 'Devices that can be supervised';

  @override
  String get guardHubNoReach => 'Unreachable; tap to try again';

  @override
  String get guardHubAbsent => 'Not installed';

  @override
  String get guardHubNoManager => 'Installed; no manager chosen';

  @override
  String get guardHubOther => 'Another device manages the rules';

  @override
  String get guardHubManaged => 'This device manages the rules';

  @override
  String get guardHubProblem => 'Rules can\'t be applied';

  @override
  String get guardHubStopped => 'Not running; the internet is open';

  @override
  String guardHubHow(String device) {
    return 'Open Remote Control on $device and install it from the Network Guard page. It can\'t be installed remotely.';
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
      'The rules and manager on this device are deleted and all sites open. The manager\'s phone is notified.';

  @override
  String get guardRemoveYes => 'Remove';

  @override
  String get guardRemoveFailed => 'Couldn\'t remove Network Guard';

  @override
  String get phoneChildTitle => 'Child mode';

  @override
  String get phoneChildHint =>
      'Only the apps you choose open when you hand the phone to a child';

  @override
  String get phoneChildIntro =>
      'Once on, only the apps you choose and the phone (calls, emergency calls) can be used. A password is needed to leave.';

  @override
  String get phoneChildNeedAccess => 'Accessibility permission is needed';

  @override
  String get phoneChildAccessWhy =>
      'To see the name of the app in front and close it if it isn\'t allowed';

  @override
  String get phoneChildNeedPassword => 'Set a child mode password first';

  @override
  String get phoneChildNeedApps => 'Choose at least one app';

  @override
  String get phoneChildApps => 'Allowed apps';

  @override
  String phoneChildAppsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count apps',
      one: '1 app',
      zero: 'None chosen',
    );
    return '$_temp0';
  }

  @override
  String get phoneChildTime => 'Time';

  @override
  String get phoneChildTimeHint =>
      'Only runs while the screen is on; apps close when it ends';

  @override
  String get phoneChildNoLimit => 'Unlimited';

  @override
  String get phoneChildPassword => 'Child mode password';

  @override
  String get phoneChildPasswordSet => 'Set; tap to change';

  @override
  String get phoneChildPasswordNone => 'Not set';

  @override
  String get phoneChildPasswordRule =>
      '4–12 digits. Choose something different from the phone\'s screen lock.';

  @override
  String get phoneChildPasswordAgain => 'Password again';

  @override
  String get phoneChildPasswordMismatch => 'The passwords don\'t match';

  @override
  String get phoneChildFinger => 'Allow leaving with a fingerprint too';

  @override
  String get phoneChildFingerHint =>
      'Don\'t turn this on if the child\'s fingerprint is registered on the phone';

  @override
  String get phoneChildStart => 'Start child mode';

  @override
  String get phoneChildLimits =>
      'If you forget the password, start the phone in safe mode and turn off Remote Control\'s accessibility permission. A child who knows this can do it too; the mode isn\'t an unbreakable lock.';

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
      'Paired computers can answer or decline incoming calls. The conversation stays on the phone';

  @override
  String get btBackground => 'Stay connected in the background';

  @override
  String get btBackgroundHint =>
      'The connection continues when you switch to another app or the screen turns off. You can change pages or disconnect from the notification';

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
      'Looks at the GitHub release page once a day while the app is open. None of your information is sent.';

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
      'It is downloaded, checked and installed. Windows asks for administrator approval; the app closes and reopens when it is done.';

  @override
  String get updateHintPhone =>
      'It is downloaded and checked; then Android asks you to confirm the installation.';

  @override
  String updateDownloading(int percent) {
    return 'Downloading: $percent%';
  }

  @override
  String get updatePreparing => 'Preparing…';

  @override
  String get updateStarted =>
      'Installation has started. The app will close and reopen shortly.';

  @override
  String get updateWaiting => 'Waiting for Android\'s installation prompt.';

  @override
  String get updatePermission =>
      'Allow this app to install apps in the settings page that opened, then try again.';

  @override
  String get updateCancelled => 'Not approved; the update was not installed.';

  @override
  String get updateOffline =>
      'Could not reach the release page. Check your internet connection.';

  @override
  String get updateUntrusted =>
      'The downloaded file did not pass the security check; it was not installed.';

  @override
  String get updateBusy => 'Another update is in progress.';

  @override
  String get updateFailed => 'The update could not be completed.';

  @override
  String updateLastFailed(String version) {
    return 'Updating to $version could not be completed; the previous version is running.';
  }

  @override
  String get updateUnsupported =>
      'This copy was not built with the release key, so it cannot update itself. Install new versions manually.';

  @override
  String get sectionFolderSync => 'Folder sync';

  @override
  String get overviewFolderSync => 'Keep a folder the same on both devices';

  @override
  String get syncIntro =>
      'Two folders, one on the phone and one on the computer, are kept the same: a file added, changed or deleted in one is updated in the other. Deleted files and old versions stay for 30 days in “Silinenler (Remote Control)” inside the folder.';

  @override
  String get syncAdd => 'Add folder';

  @override
  String get syncPickPhone => 'First choose the folder on the phone';

  @override
  String get syncAccess =>
      '“All files access” permission is needed to read and write folders';

  @override
  String get syncUnsupported =>
      'This folder can’t be synced; choose one in the phone’s storage';

  @override
  String get syncWhole =>
      'The whole storage can’t be synced; choose a folder in it';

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
      'Changes on the phone go within a few minutes; changes on the computer are fetched every minute while the app is open, about every 15 minutes otherwise';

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
    return '$n files had changed on both sides; both versions are kept, the phone’s has “telefondaki” in its name';
  }

  @override
  String syncFailed(int n) {
    return '$n files failed or were in use; they are tried again next time';
  }

  @override
  String syncSkipped(int n) {
    return '$n files have names Windows can’t use (such as : or ?); rename them on the phone';
  }

  @override
  String syncAsk(int n) {
    return '$n files look deleted. Syncing stopped in case this is a mistake.';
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
      'The folder on the computer was not found; nothing was changed';

  @override
  String get syncErrorLocal =>
      'The folder on the phone was not found or can’t be read; nothing was changed';

  @override
  String get syncErrorPhoneSpace => 'No space left on the phone';

  @override
  String get syncErrorTooMany =>
      'The folder has too many files (50,000 at most)';

  @override
  String get syncErrorConnection =>
      'Couldn’t reach the computer; the rest will sync later';

  @override
  String get syncErrorOther => 'Syncing didn’t finish';

  @override
  String get syncCancelled => 'Stopped; the rest will sync later';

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
      'Recording started. The other device shows that it is being recorded. There is no sound.';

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
      'Recording did not start because the other device could not show that it is being recorded. On a phone, Remote Control notifications must be on; on a PC, someone must be signed in.';

  @override
  String get screenRecordUnsupported =>
      'This device\'s screen cannot be recorded';

  @override
  String get auditScreenRecord => 'Screen recording';

  @override
  String get guestAccess => 'Guest access';

  @override
  String get guestAccessHint =>
      'Let someone only watch the screen for a limited time';

  @override
  String get guestCreate => 'Guest code';

  @override
  String get guestPickTitle => 'How long can the guest watch?';

  @override
  String get guestPickBody =>
      'The time starts when the guest connects. The guest only watches the screen; they can\'t touch it, see files or notifications, or record.';

  @override
  String guestOffer(String time) {
    return 'This code is for a guest: they can only watch the screen for $time.';
  }

  @override
  String guestLeft(String time) {
    return 'Guest · $time left';
  }

  @override
  String get guestMark => 'Guest';

  @override
  String get guestHere =>
      'You are a guest on this device: you can only watch its screen. The connection closes when the time is up.';

  @override
  String get guestEnded =>
      'Your guest access has ended. Ask the device\'s owner for a new code to watch again.';

  @override
  String guestSasBody(String clientName) {
    return '$clientName wants to watch the screen as a guest. Approve if the code on their screen matches this one; decline if it differs.';
  }

  @override
  String get errGuestStrict =>
      'Guests can\'t be invited while strict mode is on. Turn strict mode off first.';

  @override
  String get errGuestOnly => 'A guest can only watch the screen.';

  @override
  String get errAlreadyPaired =>
      'This device is already paired; no guest code is needed.';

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
    return '$action — $device. Unsaved work may be lost.';
  }

  @override
  String get voiceExamples =>
      'Examples: \"Lock the computer\", \"Set the volume to 30\", \"Next song\", \"Open Spotify\", \"Find my phone\", \"Show the screen\"';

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
      'Voice commands need microphone access. You can allow it in your phone\'s settings.';

  @override
  String get voiceUnavailable =>
      'Speech recognition is missing or turned off on this phone.';

  @override
  String get voiceNoLanguage =>
      'The phone\'s speech recognition doesn\'t know this language. Download the language pack in your phone\'s settings.';

  @override
  String get voiceNoMatch => 'I didn\'t hear anything.';

  @override
  String get voiceNetwork => 'Speech recognition couldn\'t reach the internet.';

  @override
  String get voiceBusy => 'The microphone is in use.';

  @override
  String get voiceFailed => 'Speech recognition failed. Try again.';
}
