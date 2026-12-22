#ifndef RUNNER_KEY_CAPTURE_LOGIC_H_
#define RUNNER_KEY_CAPTURE_LOGIC_H_

#include <cstdint>
#include <set>
#include <vector>

// Klavye kancasından gelen ham tuş (KBDLLHOOKSTRUCT'ın kullanılan alanları).
struct RawKey {
  uint32_t vk;
  uint32_t scan;
  bool extended;
  bool up;
  uintptr_t extra;
};

// swallow: yerel Windows tuşu görmez. forward: `code`/`down` karşı PC'ye gider.
struct KeyVerdict {
  bool swallow = false;
  bool forward = false;
  uint16_t code = 0;
  bool down = false;
};

// Klavye yakalamanın karar mantığı (ADR-0035 §1–4); Win32 çağrısı yapmaz. Yalnız kanca
// iş parçacığından kullanılır.
class KeyCaptureLogic {
 public:
  // Ajanın SendInput işareti (windows-agent/internal/screen/input InputMark).
  static constexpr uintptr_t kInputMark = 0x52434931;

  // codes: yakalanacak tuşlar (scancode, E0 önekliyse | 0x100; rc_ui kScanCodes).
  // held_vks: o anda basılı sanal tuşlar; bırakılana kadar yerelde kalırlar.
  void Start(const std::vector<uint16_t>& codes,
             const std::vector<uint32_t>& held_vks);
  void Stop();
  KeyVerdict OnKey(const RawKey& key, bool our_window_foreground);

 private:
  bool active_ = false;
  std::set<uint16_t> codes_;
  std::set<uint32_t> held_vks_;
  std::set<uint16_t> passed_;     // basılışı yerele geçmiş, hâlâ basılı
  std::set<uint16_t> swallowed_;  // basılışı yutulmuş, hâlâ basılı
};

#endif  // RUNNER_KEY_CAPTURE_LOGIC_H_
