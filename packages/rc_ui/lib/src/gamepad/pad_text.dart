import '../l10n/rc_localizations.dart';

import 'package:rc_core/rc_core.dart';

import '../bluetooth_input/bt_input_session.dart'
    show
        kPadBluetooth,
        kPadBluetoothFailed,
        kPadBluetoothOff,
        kPadBluetoothPermission;
import '../screens/error_text.dart';
import 'gamepad_session.dart';
import 'pad_layout.dart';

String padProfileName(RcLocalizations l, PadProfile p) => switch (p) {
  PadProfile.general => l.padGeneral,
  PadProfile.race => l.padRace,
  PadProfile.shooter => l.padShooter,
  PadProfile.flight => l.padFlight,
  PadProfile.fight => l.padFight,
};

String padProfileHint(RcLocalizations l, PadProfile p) => switch (p) {
  PadProfile.general => l.padGeneralHint,
  PadProfile.race => l.padRaceHint,
  PadProfile.shooter => l.padShooterHint,
  PadProfile.flight => l.padFlightHint,
  PadProfile.fight => l.padFightHint,
};

String padLayoutName(RcLocalizations l, PadLayout p) =>
    p.name ?? padProfileName(l, p.profile);

/// Parçanın üstündeki kısa yazı.
String padControlLabel(RcLocalizations l, PadControl c) => switch (c) {
  PadControl.ls => 'L',
  PadControl.rs => 'R',
  PadControl.dpad => '',
  PadControl.back => 'Back',
  PadControl.start => 'Start',
  PadControl.guide => '',
  PadControl.gas || PadControl.throttle => l.padGas,
  PadControl.brake => l.padBrake,
  PadControl.center => l.padCenter,
  _ => c.name.toUpperCase(),
};

/// Ekran okuyucu ve düzenleyici için tam ad.
String padControlName(RcLocalizations l, PadControl c) => switch (c) {
  PadControl.ls => l.padStickLeft,
  PadControl.rs => l.padStickRight,
  PadControl.dpad => l.padDpad,
  PadControl.throttle => l.padThrottle,
  PadControl.guide => l.padGuide,
  PadControl.l3 => l.padButtonL3,
  PadControl.r3 => l.padButtonR3,
  _ => padControlLabel(l, c),
};

/// Kol açılamadı: ne oldu, ne yapmalı.
String describePadError(RcLocalizations l, Object e) => switch (e) {
  RcRemoteException(reason: 'driver_missing') => l.padDriverMissing,
  RcRemoteException(reason: 'driver_error') =>
    '${l.padDriverError}. ${l.padDriverErrorHint}',
  RcRemoteException(reason: 'exposed') => l.padDriverExposed,
  RcRemoteException(reason: 'no_session') => l.padDriverNoSession,
  RcRemoteException(reason: 'limit') => l.padLimit(4),
  RcRemoteException(code: RcErrorCode.unknownMethod) ||
  RcRemoteException(reason: 'unsupported') => l.padUnsupported,
  _ => describeActionError(l, e),
};

String describePadStop(RcLocalizations l, String? reason) => switch (reason) {
  kPadPaused => l.padStoppedPaused,
  kPadBluetooth => l.btPadStopped,
  kPadBluetoothOff => l.btOff,
  kPadBluetoothFailed => l.btFailed,
  kPadBluetoothPermission => l.btPermission,
  'replaced' => l.padStoppedReplaced,
  'admin_required' => l.screenStopAdmin,
  'ice' => l.padStoppedIce,
  'driver' => l.padStoppedDriver,
  _ => l.padStopped,
};
