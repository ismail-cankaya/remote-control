import 'dart:typed_data';

import 'errors.dart';
import 'pc_models.dart' show asObject;

/// Kol düğmeleri; [bit] XInput ile aynıdır (protocol/README.md §11).
enum PadButton {
  up(0x0001),
  down(0x0002),
  left(0x0004),
  right(0x0008),
  start(0x0010),
  back(0x0020),
  l3(0x0040),
  r3(0x0080),
  lb(0x0100),
  rb(0x0200),
  guide(0x0400),
  a(0x1000),
  b(0x2000),
  x(0x4000),
  y(0x8000);

  const PadButton(this.bit);
  final int bit;
}

/// Kolun tam durumu. Çubuklar −32768…32767 (sağ ve yukarı artı), tetikler 0–255.
class PadReport {
  const PadReport({
    this.buttons = 0,
    this.lt = 0,
    this.rt = 0,
    this.lx = 0,
    this.ly = 0,
    this.rx = 0,
    this.ry = 0,
  });

  static const neutral = PadReport();
  static const length = 18;

  final int buttons, lt, rt, lx, ly, rx, ry;

  /// DataChannel mesajı; [seq] 32 bitte başa döner.
  Uint8List encode(int seq) {
    final d = ByteData(length)
      ..setUint8(0, 1)
      ..setUint8(1, 1)
      ..setUint32(2, seq & 0xFFFFFFFF, Endian.little)
      ..setUint16(6, buttons, Endian.little)
      ..setUint8(8, lt)
      ..setUint8(9, rt)
      ..setInt16(10, lx, Endian.little)
      ..setInt16(12, ly, Endian.little)
      ..setInt16(14, rx, Endian.little)
      ..setInt16(16, ry, Endian.little);
    return d.buffer.asUint8List();
  }

  @override
  bool operator ==(Object other) =>
      other is PadReport &&
      other.buttons == buttons &&
      other.lt == lt &&
      other.rt == rt &&
      other.lx == lx &&
      other.ly == ly &&
      other.rx == rx &&
      other.ry == ry;

  @override
  int get hashCode => Object.hash(buttons, lt, rt, lx, ly, rx, ry);

  @override
  String toString() => 'PadReport($buttons, $lt/$rt, $lx,$ly, $rx,$ry)';
}

/// Oyunun istediği titreşim; motorlar 0–255.
class PadRumble {
  const PadRumble(this.large, this.small);

  static const off = PadRumble(0, 0);

  final int large, small;

  /// Titreşim mesajı değilse null.
  static PadRumble? tryParse(List<int> b) =>
      b.length == 4 && b[0] == 1 && b[1] == 2 ? PadRumble(b[2], b[3]) : null;

  @override
  bool operator ==(Object other) =>
      other is PadRumble && other.large == large && other.small == small;

  @override
  int get hashCode => Object.hash(large, small);
}

/// PC'deki sanal kol sürücüsü. Tanınmayan durum [error] sayılır.
enum PadDriver { ready, missing, error }

/// `gamepad.status` sonucu.
class GamepadStatus {
  const GamepadStatus({
    required this.driver,
    this.backend,
    this.problem,
    this.inUse = 0,
    this.max = 4,
  });

  final PadDriver driver;

  /// `viiper` ya da `vigem`.
  final String? backend;

  /// `exposed`, `no_session`, `failed`.
  final String? problem;
  final int inUse, max;

  factory GamepadStatus.fromJson(Object? json) {
    final m = asObject(json, 'gamepad.status');
    if (m case {
      'driver': final String driver,
      'inUse': final int inUse,
      'max': final int max,
    }) {
      return GamepadStatus(
        driver: switch (driver) {
          'ready' => PadDriver.ready,
          'missing' => PadDriver.missing,
          _ => PadDriver.error,
        },
        backend: m['backend'] is String ? m['backend']! as String : null,
        problem: m['problem'] is String ? m['problem']! as String : null,
        inUse: inUse,
        max: max,
      );
    }
    throw const RcProtocolMismatchException('gamepad.status alanları eksik');
  }
}

/// `gamepad.start` sonucu: ajanın WebRTC teklifi.
class GamepadOffer {
  const GamepadOffer({required this.id, required this.sdp, this.player});
  final String id, sdp;

  /// XInput oyuncu numarası (1–4); sürücü bildirmiyorsa null.
  final int? player;

  factory GamepadOffer.fromJson(Object? json) {
    final m = asObject(json, 'gamepad.start');
    if (m case {'gamepadId': final String id, 'sdp': final String sdp}) {
      return GamepadOffer(
        id: id,
        sdp: sdp,
        player: switch (m['player']) {
          final int p when p >= 1 && p <= 4 => p,
          _ => null,
        },
      );
    }
    throw const RcProtocolMismatchException('gamepad.start alanları eksik');
  }
}

/// PC kolu çıkardı (`gamepad.stopped`).
class GamepadStopped {
  const GamepadStopped(this.id, this.reason);
  final String id, reason;

  static GamepadStopped? tryParse(String event, Map<String, Object?> data) =>
      event == 'gamepad.stopped' && data['gamepadId'] is String
      ? GamepadStopped(
          data['gamepadId']! as String,
          data['reason'] is String ? data['reason']! as String : 'error',
        )
      : null;
}
