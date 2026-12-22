#ifndef RUNNER_KEYBOARD_HOOK_H_
#define RUNNER_KEYBOARD_HOOK_H_

#include <windows.h>

#include <vector>

#include "key_capture_logic.h"

// Düşük seviyeli klavye kancası (WH_KEYBOARD_LL). Kendi iş parçacığında çalışır: arayüzün
// takılması bütün sistemin klavyesini geciktirmesin. Aynı anda en fazla bir örnek etkindir.
class KeyboardHook {
 public:
  // Pencereye postalanır: wparam = tuş kodu, lparam = basıldı (1) / bırakıldı (0).
  static constexpr UINT kKeyMessage = WM_APP + 1;
  // Giriş masaüstü değişti (UAC, kilit ekranı): tuş bırakmaları artık görülmez.
  static constexpr UINT kDesktopSwitchMessage = WM_APP + 2;

  KeyboardHook() = default;
  ~KeyboardHook() { Stop(); }
  KeyboardHook(const KeyboardHook&) = delete;
  KeyboardHook& operator=(const KeyboardHook&) = delete;

  // Kancayı kurar; kurulamazsa false. Zaten etkinse yeniden kurar.
  bool Start(HWND window, std::vector<uint16_t> codes);
  // Kancayı kaldırır ve iş parçacığını bekler. Etkin değilse etkisizdir.
  void Stop();

 private:
  static DWORD WINAPI ThreadMain(void* self);
  static LRESULT CALLBACK HookProc(int code, WPARAM wparam, LPARAM lparam);
  static void CALLBACK DesktopSwitchProc(HWINEVENTHOOK, DWORD, HWND, LONG, LONG,
                                         DWORD, DWORD);
  void Run();

  static KeyboardHook* current_;  // kanca işlevleri için; iş parçacığı yaşarken sabit

  HWND window_ = nullptr;
  std::vector<uint16_t> codes_;
  KeyCaptureLogic logic_;  // yalnız kanca iş parçacığı kullanır
  HANDLE thread_ = nullptr;
  DWORD thread_id_ = 0;
  HANDLE ready_ = nullptr;
  bool installed_ = false;  // ready_ sinyalinden önce yazılır
};

#endif  // RUNNER_KEYBOARD_HOOK_H_
