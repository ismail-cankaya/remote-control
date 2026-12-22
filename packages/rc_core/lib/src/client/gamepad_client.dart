import 'connection.dart';
import 'gamepad_models.dart';

/// Oyun kolu sinyalleşmesi (protocol/README.md §5.15). Kol durumu WebRTC ile akar.
class GamepadClient {
  GamepadClient(this._c);

  final RcConnection _c;

  /// Ajanın en kötü süresinin üstünde: VIIPER'ın açılması + kolun Windows'a takılması.
  static const startTimeout = Duration(seconds: 60);

  Stream<GamepadStopped> get stopped => _c.events
      .map((e) => GamepadStopped.tryParse(e.event, e.data))
      .where((e) => e != null)
      .cast<GamepadStopped>();

  /// Durum sorgusu VIIPER sunucusunu başlatabilir.
  Future<GamepadStatus> status() async => GamepadStatus.fromJson(
    await _c.requestWithTimeout('gamepad.status', const {}, startTimeout),
  );

  Future<GamepadOffer> start() async => GamepadOffer.fromJson(
    await _c.requestWithTimeout('gamepad.start', const {}, startTimeout),
  );

  Future<void> answer(String id, String sdp) =>
      _c.request('gamepad.answer', {'gamepadId': id, 'sdp': sdp});

  Future<void> stop(String id) => _c.request('gamepad.stop', {'gamepadId': id});
}
