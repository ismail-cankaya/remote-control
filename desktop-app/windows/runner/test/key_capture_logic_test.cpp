// KeyCaptureLogic testleri; bağımlılıksız küçük koşucu. Hata varsa çıkış kodu 1.
// cmake --build desktop-app/build/windows/x64 --config Release --target key_capture_logic_test
#include "../key_capture_logic.h"
#include "../keyboard_hook.h"

#include <cstdio>

namespace {

int failures = 0;

#define CHECK(cond)                                              \
  do {                                                           \
    if (!(cond)) {                                               \
      ++failures;                                                \
      std::printf("HATA %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    }                                                            \
  } while (0)

constexpr uint16_t kA = 0x1E, kCtrlL = 0x1D, kCtrlR = 0x11D, kAltR = 0x138,
                   kShiftR = 0x36, kPrint = 0x137;

RawKey Key(uint32_t vk, uint32_t scan, bool extended, bool up,
           uintptr_t extra = 0) {
  return RawKey{vk, scan, extended, up, extra};
}
RawKey ADown() { return Key('A', 0x1E, false, false); }
RawKey AUp() { return Key('A', 0x1E, false, true); }

bool Passed(const KeyVerdict& v) { return !v.swallow && !v.forward; }
bool Sent(const KeyVerdict& v, uint16_t code, bool down) {
  return v.swallow && v.forward && v.code == code && v.down == down;
}

void Start(KeyCaptureLogic& l, std::vector<uint32_t> held = {}) {
  l.Start({kA, kCtrlL, kCtrlR, kAltR, kShiftR, kPrint}, held);
}

void InactivePasses() {
  KeyCaptureLogic l;
  CHECK(Passed(l.OnKey(ADown(), true)));
  Start(l);
  l.Stop();
  CHECK(Passed(l.OnKey(ADown(), true)));
}

void ForwardsAndSwallows() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Sent(l.OnKey(ADown(), true), kA, true));
  CHECK(Sent(l.OnKey(ADown(), true), kA, true));  // otomatik tekrar
  CHECK(Sent(l.OnKey(AUp(), true), kA, false));
}

void OtherWindowPasses() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Passed(l.OnKey(ADown(), false)));
  // Başka pencerede basılmış tuşun tekrarı ve bırakılması da yerelde kalır.
  CHECK(Passed(l.OnKey(ADown(), true)));
  CHECK(Passed(l.OnKey(AUp(), true)));
  CHECK(Sent(l.OnKey(ADown(), true), kA, true));
}

void MarkedInputPasses() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Passed(l.OnKey(Key('A', 0x1E, false, false, 0x52434931), true)));
  CHECK(Passed(l.OnKey(Key('A', 0x1E, false, true, 0x52434931), true)));
}

void AltGrFakeCtrlIsDropped() {
  KeyCaptureLogic l;
  Start(l);
  KeyVerdict v = l.OnKey(Key(0xA2, 0x21D, false, false), true);
  CHECK(v.swallow && !v.forward);
  CHECK(Sent(l.OnKey(Key(0xA5, 0x38, true, false), true), kAltR, true));
  v = l.OnKey(Key(0xA2, 0x21D, false, true), true);
  CHECK(v.swallow && !v.forward);
  CHECK(Sent(l.OnKey(Key(0xA5, 0x38, true, true), true), kAltR, false));
}

void NormalizesQuirks() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Sent(l.OnKey(Key(0xA1, 0x36, true, false), true), kShiftR, true));
  CHECK(Sent(l.OnKey(Key(0x2C, 0x54, false, false), true), kPrint, true));
}

void UnknownKeysStayLocal() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Passed(l.OnKey(Key(0xAF, 0x30, true, false), true)));   // ses aç
  CHECK(Passed(l.OnKey(Key(0x13, 0x45, false, false), true)));  // Pause
}

// Ctrl basılıyken görüntüye tıklandı: tekrarı da bırakılması da yerelde kalmalı,
// yoksa yerel PC'de Ctrl takılı kalır.
void KeyHeldBeforeStartStaysLocal() {
  KeyCaptureLogic l;
  Start(l, {0xA2});
  CHECK(Passed(l.OnKey(Key(0xA2, 0x1D, false, false), true)));
  CHECK(Passed(l.OnKey(Key(0xA2, 0x1D, false, true), true)));
  CHECK(Sent(l.OnKey(Key(0xA2, 0x1D, false, false), true), kCtrlL, true));
}

void OrphanUpPasses() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Passed(l.OnKey(AUp(), true)));
}

void SwallowedKeyUpIsSwallowedInOtherWindow() {
  KeyCaptureLogic l;
  Start(l);
  l.OnKey(ADown(), true);
  KeyVerdict v = l.OnKey(AUp(), false);
  CHECK(v.swallow && !v.forward);
}

// Parola yöneticisi, dikte ve dokunmatik klavye: scan alanı tuş değil, karakterdir.
void UnicodePacketPasses() {
  KeyCaptureLogic l;
  Start(l);
  CHECK(Passed(l.OnKey(Key(0xE7, 0x1E, false, false), true)));
  CHECK(Passed(l.OnKey(Key(0xE7, 0x1E, false, true), true)));
  CHECK(Sent(l.OnKey(ADown(), true), kA, true));  // gerçek A etkilenmez
}

// Gerçek kanca kurulur ve hemen kaldırılır. Pencere ön planda olmadığı için hiçbir tuş yutulmaz.
void HookStartsAndStops() {
  HWND window = ::CreateWindowExW(0, L"STATIC", L"", 0, 0, 0, 0, 0,
                                  HWND_MESSAGE, nullptr, nullptr, nullptr);
  CHECK(window != nullptr);
  {
    KeyboardHook hook;
    CHECK(hook.Start(window, {kA}));
    CHECK(hook.Start(window, {kA}));  // yeniden başlatma
    KeyboardHook second;
    CHECK(!second.Start(window, {kA}));
    hook.Stop();
    hook.Stop();
    CHECK(second.Start(window, {kA}));
  }
  ::DestroyWindow(window);
}

}  // namespace

int main() {
  InactivePasses();
  ForwardsAndSwallows();
  OtherWindowPasses();
  MarkedInputPasses();
  AltGrFakeCtrlIsDropped();
  NormalizesQuirks();
  UnknownKeysStayLocal();
  KeyHeldBeforeStartStaysLocal();
  OrphanUpPasses();
  SwallowedKeyUpIsSwallowedInOtherWindow();
  UnicodePacketPasses();
  HookStartsAndStops();
  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures == 0 ? 0 : 1;
}
