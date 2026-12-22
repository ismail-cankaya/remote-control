#include "key_capture_logic.h"

namespace {

constexpr uint16_t kExtendedBit = 0x100;

// AltGr'li düzenlerde (Türkçe) Windows'un sağ Alt'tan önce ürettiği sahte sol Ctrl.
constexpr uint16_t kAltGrFakeCtrl = 0x21D;

// VK_PACKET: SendInput'un Unicode metni; scan alanı tuş kodu değil, karakterdir.
constexpr uint32_t kVkPacket = 0xE7;

// Kancanın scancode'unu ortak tabloya (protocol/vectors/scan_codes.json) uydurur.
uint16_t Normalize(const RawKey& key) {
  if (key.scan == 0x36) return 0x36;                 // sağ Shift "extended" gelir
  if (key.scan == 0x54) return 0x37 | kExtendedBit;  // Alt+PrintScreen (SysRq)
  return static_cast<uint16_t>(key.scan | (key.extended ? kExtendedBit : 0));
}

}  // namespace

void KeyCaptureLogic::Start(const std::vector<uint16_t>& codes,
                            const std::vector<uint32_t>& held_vks) {
  codes_ = std::set<uint16_t>(codes.begin(), codes.end());
  held_vks_ = std::set<uint32_t>(held_vks.begin(), held_vks.end());
  passed_.clear();
  swallowed_.clear();
  active_ = true;
}

void KeyCaptureLogic::Stop() { active_ = false; }

KeyVerdict KeyCaptureLogic::OnKey(const RawKey& key,
                                  bool our_window_foreground) {
  const KeyVerdict pass;
  if (!active_ || key.extra == kInputMark || key.vk == kVkPacket) return pass;
  const uint16_t code = Normalize(key);

  if (key.up) {
    // Bırakma, basılışın gittiği yere gider; yoksa o tarafta tuş takılı kalır.
    held_vks_.erase(key.vk);
    passed_.erase(code);
    if (swallowed_.erase(code) == 0) return pass;
    return {true, our_window_foreground && code != kAltGrFakeCtrl, code, false};
  }

  const bool known = code == kAltGrFakeCtrl || codes_.count(code) != 0;
  if (!known || !our_window_foreground || held_vks_.count(key.vk) != 0 ||
      passed_.count(code) != 0) {
    swallowed_.erase(code);
    passed_.insert(code);
    return pass;
  }
  swallowed_.insert(code);
  return {true, code != kAltGrFakeCtrl, code, true};
}
