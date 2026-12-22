#include "keyboard_hook.h"

#include <utility>

KeyboardHook* KeyboardHook::current_ = nullptr;

bool KeyboardHook::Start(HWND window, std::vector<uint16_t> codes) {
  Stop();
  if (current_ != nullptr) return false;
  window_ = window;
  codes_ = std::move(codes);
  installed_ = false;
  ready_ = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (ready_ == nullptr) return false;
  current_ = this;
  thread_ = ::CreateThread(nullptr, 0, &KeyboardHook::ThreadMain, this, 0,
                           &thread_id_);
  if (thread_ != nullptr) {
    ::SetThreadPriority(thread_, THREAD_PRIORITY_HIGHEST);
    ::WaitForSingleObject(ready_, INFINITE);
  }
  if (!installed_) {
    Stop();
    return false;
  }
  return true;
}

void KeyboardHook::Stop() {
  if (thread_ != nullptr) {
    ::PostThreadMessageW(thread_id_, WM_QUIT, 0, 0);
    ::WaitForSingleObject(thread_, INFINITE);
    ::CloseHandle(thread_);
    thread_ = nullptr;
  }
  if (ready_ != nullptr) {
    ::CloseHandle(ready_);
    ready_ = nullptr;
  }
  if (current_ == this) current_ = nullptr;
}

DWORD WINAPI KeyboardHook::ThreadMain(void* self) {
  static_cast<KeyboardHook*>(self)->Run();
  return 0;
}

void KeyboardHook::Run() {
  MSG msg;
  // Mesaj kuyruğunu oluşturur; Stop'un WM_QUIT'i kaybolmasın.
  ::PeekMessageW(&msg, nullptr, WM_USER, WM_USER, PM_NOREMOVE);

  std::vector<uint32_t> held;
  for (int vk = 1; vk < 0xFF; ++vk) {
    if (::GetAsyncKeyState(vk) & 0x8000) held.push_back(vk);
  }
  logic_.Start(codes_, held);

  HHOOK hook = ::SetWindowsHookExW(WH_KEYBOARD_LL, &KeyboardHook::HookProc,
                                   ::GetModuleHandleW(nullptr), 0);
  HWINEVENTHOOK desktop = nullptr;
  if (hook != nullptr) {
    desktop = ::SetWinEventHook(
        EVENT_SYSTEM_DESKTOPSWITCH, EVENT_SYSTEM_DESKTOPSWITCH, nullptr,
        &KeyboardHook::DesktopSwitchProc, 0, 0, WINEVENT_OUTOFCONTEXT);
  }
  installed_ = hook != nullptr;
  ::SetEvent(ready_);
  if (hook == nullptr) return;

  while (::GetMessageW(&msg, nullptr, 0, 0) > 0) {
    ::DispatchMessageW(&msg);
  }
  if (desktop != nullptr) ::UnhookWinEvent(desktop);
  ::UnhookWindowsHookEx(hook);
  logic_.Stop();
}

LRESULT CALLBACK KeyboardHook::HookProc(int code, WPARAM wparam,
                                        LPARAM lparam) {
  KeyboardHook* self = current_;
  if (code == HC_ACTION && self != nullptr) {
    const auto* k = reinterpret_cast<const KBDLLHOOKSTRUCT*>(lparam);
    const RawKey key{k->vkCode, k->scanCode, (k->flags & LLKHF_EXTENDED) != 0,
                     (k->flags & LLKHF_UP) != 0, k->dwExtraInfo};
    const KeyVerdict v =
        self->logic_.OnKey(key, ::GetForegroundWindow() == self->window_);
    if (v.forward) {
      ::PostMessageW(self->window_, kKeyMessage, v.code, v.down ? 1 : 0);
    }
    if (v.swallow) return 1;
  }
  return ::CallNextHookEx(nullptr, code, wparam, lparam);
}

void CALLBACK KeyboardHook::DesktopSwitchProc(HWINEVENTHOOK, DWORD, HWND, LONG,
                                              LONG, DWORD, DWORD) {
  if (KeyboardHook* self = current_) {
    ::PostMessageW(self->window_, kDesktopSwitchMessage, 0, 0);
  }
}
