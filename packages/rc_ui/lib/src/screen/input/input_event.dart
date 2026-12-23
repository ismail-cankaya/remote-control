/// Giriş DataChannel'ı (`input`) mesajları (protocol/README.md §10).
///
/// Adlar Flutter'ın `KeyEvent`, `TextInput` ve `TargetPlatform` türleriyle çakışmasın diye
/// `Input` önekiyle başlar.
sealed class InputEvent {
  const InputEvent();
  Map<String, Object?> toJson();
}

/// Fare düğmesi; [back] ve [forward] yan düğmelerdir (Android ve eski ajan yok sayar).
enum PcButton { left, right, middle, back, forward }

/// Seçili monitör içinde normalize imleç konumu (0–1, sol üst 0,0).
final class InputMove extends InputEvent {
  const InputMove(this.x, this.y);
  final double x, y;
  @override
  Map<String, Object?> toJson() => {'t': 'move', 'x': x, 'y': y};
}

/// Göreli hareket, piksel; yalnız `input.send` ile (Windows).
final class InputMoveBy extends InputEvent {
  const InputMoveBy(this.dx, this.dy);
  final int dx, dy;
  @override
  Map<String, Object?> toJson() => {'t': 'moveBy', 'dx': dx, 'dy': dy};
}

final class InputButton extends InputEvent {
  const InputButton(this.button, this.down);
  final PcButton button;
  final bool down;
  @override
  Map<String, Object?> toJson() => {
    't': 'button',
    'b': button.name,
    'down': down,
  };
}

/// 120 = bir çentik; pozitif `dy` yukarı, pozitif `dx` sağa.
final class InputWheel extends InputEvent {
  const InputWheel(this.dx, this.dy);
  final int dx, dy;
  @override
  Map<String, Object?> toJson() => {'t': 'wheel', 'dx': dx, 'dy': dy};
}

/// Fiziksel tuş (W3C `KeyboardEvent.code`).
final class InputKey extends InputEvent {
  const InputKey(this.code, this.down);
  final String code;
  final bool down;
  @override
  Map<String, Object?> toJson() => {'t': 'key', 'code': code, 'down': down};
}

/// Unicode metin (≤ 64 karakter); klavye düzeninden bağımsız yazılır.
final class InputText extends InputEvent {
  const InputText(this.s);
  final String s;
  @override
  Map<String, Object?> toJson() => {'t': 'text', 's': s};
}

final class InputReleaseAll extends InputEvent {
  const InputReleaseAll();
  @override
  Map<String, Object?> toJson() => {'t': 'releaseAll'};
}
