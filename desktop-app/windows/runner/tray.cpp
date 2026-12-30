#include "tray.h"

#include <strsafe.h>
#include <windowsx.h>

#include <utility>

#include "resource.h"

namespace {

constexpr wchar_t kClassName[] = L"RemoteControlTray";
constexpr wchar_t kMutexName[] = L"Local\\RemoteControlDesktop";
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kAppName[] = L"Uzaktan Kontrol";

constexpr UINT kIconMessage = WM_APP + 1;
constexpr UINT kOpenMessage = WM_APP + 2;  // ikinci kez açıldı
constexpr UINT kQuitMessage = WM_APP + 3;  // --quit
// WM_COPYDATA türü: --chat ile açılan ikinci uygulamanın istediği konuşma.
constexpr ULONG_PTR kChatData = 0x52434348;
// WM_COPYDATA türü: --call ile açılan ikinci uygulamanın taşıdığı görüşme bileti.
constexpr ULONG_PTR kCallData = 0x5243434C;
constexpr DWORD kMaxRequestBytes = 512;
constexpr UINT kIconId = 1;
constexpr UINT_PTR kRetryTimer = 1;
constexpr UINT kRetryMs = 2000;
constexpr UINT kMenuOpen = 1;
constexpr UINT kMenuQuit = 2;
constexpr UINT kMenuAsk = 3;
constexpr UINT kMenuChild = 4;
constexpr UINT kMenuStatus = 5;
constexpr UINT kMenuPeople = 100;  // kişi sırasıyla artar

HICON LoadAppIcon(int width_metric, int height_metric) {
  return static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(width_metric), ::GetSystemMetrics(height_metric), 0));
}

std::wstring AutoStartCommand() {
  std::wstring path(MAX_PATH, L'\0');
  for (;;) {
    const DWORD n = ::GetModuleFileNameW(nullptr, path.data(),
                                         static_cast<DWORD>(path.size()));
    if (n == 0) return L"";
    if (n < path.size()) {
      path.resize(n);
      return L"\"" + path + L"\" --hidden";
    }
    path.resize(path.size() * 2);
  }
}

}  // namespace

Tray::~Tray() { Destroy(); }

bool Tray::Create(Events events) {
  events_ = std::move(events);
  // Gezgin yeniden başlayınca bütün üst düzey pencerelere gönderilir.
  taskbar_created_ = ::RegisterWindowMessageW(L"TaskbarCreated");
  WNDCLASSW wc{};
  wc.lpfnWndProc = WndProc;
  wc.hInstance = ::GetModuleHandleW(nullptr);
  wc.lpszClassName = kClassName;
  ::RegisterClassW(&wc);
  ::CreateWindowExW(0, kClassName, L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr,
                    wc.hInstance, this);
  if (window_ == nullptr) return false;
  small_icon_ = LoadAppIcon(SM_CXSMICON, SM_CYSMICON);
  large_icon_ = LoadAppIcon(SM_CXICON, SM_CYICON);
  return true;
}

void Tray::Destroy() {
  SetActive(false);
  if (window_ != nullptr) ::DestroyWindow(window_);
  window_ = nullptr;
  if (small_icon_ != nullptr) ::DestroyIcon(small_icon_);
  if (large_icon_ != nullptr) ::DestroyIcon(large_icon_);
  small_icon_ = large_icon_ = nullptr;
}

NOTIFYICONDATAW Tray::Data() const {
  NOTIFYICONDATAW d{};
  d.cbSize = sizeof(d);
  d.hWnd = window_;
  d.uID = kIconId;
  return d;
}

bool Tray::Add() {
  NOTIFYICONDATAW d = Data();
  d.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP;
  d.uCallbackMessage = kIconMessage;
  d.hIcon = small_icon_;
  ::StringCchCopyW(d.szTip, ARRAYSIZE(d.szTip),
                   CutText(Tip(), ARRAYSIZE(d.szTip) - 1).c_str());
  // Oturum açılırken görev çubuğu geç yanıt verebilir: simge eklenmiş olsa da hata döner.
  if (!::Shell_NotifyIconW(NIM_ADD, &d) &&
      !::Shell_NotifyIconW(NIM_MODIFY, &d)) {
    ::SetTimer(window_, kRetryTimer, kRetryMs, nullptr);
    return false;
  }
  ::KillTimer(window_, kRetryTimer);
  d.uVersion = NOTIFYICON_VERSION_4;
  ::Shell_NotifyIconW(NIM_SETVERSION, &d);
  return true;
}

void Tray::SetActive(bool on) {
  if (window_ == nullptr || on == active_) return;
  active_ = on;
  if (on) {
    added_ = Add();
    return;
  }
  ::KillTimer(window_, kRetryTimer);
  NOTIFYICONDATAW d = Data();
  ::Shell_NotifyIconW(NIM_DELETE, &d);
  added_ = false;
}

std::wstring Tray::Tip() const {
  const std::wstring name = english_ ? L"Remote Control" : kAppName;
  return status_.empty() ? name : name + L"\n" + status_;
}

void Tray::SetEnglish(bool on) {
  if (on == english_) return;
  english_ = on;
  UpdateTip();
}

void Tray::SetStatus(const std::wstring& text) {
  if (text == status_) return;
  status_ = text;
  UpdateTip();
}

void Tray::UpdateTip() {
  if (!added_) return;  // eklenirken yazılır
  NOTIFYICONDATAW d = Data();
  d.uFlags = NIF_TIP | NIF_SHOWTIP;
  ::StringCchCopyW(d.szTip, ARRAYSIZE(d.szTip),
                   CutText(Tip(), ARRAYSIZE(d.szTip) - 1).c_str());
  ::Shell_NotifyIconW(NIM_MODIFY, &d);
}

bool Tray::Notify(const std::wstring& title, const std::wstring& body,
                  const std::string& tag) {
  if (!added_) return false;
  NOTIFYICONDATAW d = Data();
  d.uFlags = NIF_INFO;
  d.dwInfoFlags = NIIF_USER | NIIF_LARGE_ICON | NIIF_RESPECT_QUIET_TIME;
  d.hBalloonIcon = large_icon_;
  ::StringCchCopyW(d.szInfoTitle, ARRAYSIZE(d.szInfoTitle),
                   CutText(title, ARRAYSIZE(d.szInfoTitle) - 1).c_str());
  // Boş metin uyarıyı göstermek yerine kaldırır.
  ::StringCchCopyW(
      d.szInfo, ARRAYSIZE(d.szInfo),
      body.empty() ? L" " : CutText(body, ARRAYSIZE(d.szInfo) - 1).c_str());
  if (!::Shell_NotifyIconW(NIM_MODIFY, &d)) return false;
  tag_ = tag;
  return true;
}

void Tray::ClearNotification(const std::string& tag) {
  if (!added_ || tag.empty() || tag != tag_) return;
  NOTIFYICONDATAW d = Data();
  d.uFlags = NIF_INFO;  // boş metin uyarıyı kaldırır
  ::Shell_NotifyIconW(NIM_MODIFY, &d);
  tag_.clear();
}

HMENU Tray::BuildMenu() const {
  const HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return nullptr;
  if (!status_.empty()) {
    ::AppendMenuW(menu, MF_STRING, kMenuStatus, status_.c_str());
    if (can_ask_) {
      ::AppendMenuW(menu, MF_STRING, kMenuAsk, 
                    english_ ? L"Ask for more time" : L"Ek s\u00fcre iste");
    }
  }
  if (child_shown_) {
    const wchar_t* give = english_ ? L"Hand over" : L"Birine ver";
    const HMENU people =
        child_on_ || people_.empty() ? nullptr : ::CreatePopupMenu();
    if (people != nullptr) {
      for (size_t i = 0; i < people_.size(); ++i) {
        std::wstring name;
        for (const wchar_t c : people_[i].name) {
          name.append(c == L'&' ? 2 : 1, c);  // tek & altı çizili harf olurdu
        }
        ::AppendMenuW(people, MF_STRING, kMenuPeople + static_cast<UINT>(i),
                      name.c_str());
      }
      ::AppendMenuW(menu, MF_POPUP, reinterpret_cast<UINT_PTR>(people), give);
    } else if (child_on_) {
      ::AppendMenuW(menu, MF_STRING, kMenuChild,
                    english_ ? L"Take back" : L"Geri al");
    } else {
      ::AppendMenuW(menu, MF_STRING, kMenuChild, give);
    }
  }
  if (!status_.empty() || child_shown_) {
    ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  }
  ::AppendMenuW(menu, MF_STRING, kMenuOpen,
                english_ ? L"Open" : L"A\u00e7");
  ::AppendMenuW(menu, MF_STRING, kMenuQuit,
                english_ ? L"Exit" : L"\u00c7\u0131k\u0131\u015f");
  ::SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  return menu;
}

void Tray::Pick(UINT id) {
  if (id == kMenuOpen && events_.open) events_.open();
  if (id == kMenuQuit && events_.quit) events_.quit();
  if (id == kMenuAsk && events_.ask) events_.ask();
  if (id == kMenuStatus) {
    if (events_.open) events_.open();
    if (events_.status) events_.status();
  }
  if (id == kMenuChild) {
    // Kapatmak parola ister: pencere açılır.
    if (child_on_ && events_.open) events_.open();
    if (events_.child) events_.child();
  }
  if (id >= kMenuPeople && id - kMenuPeople < people_.size() && events_.give) {
    events_.give(people_[id - kMenuPeople].id);
  }
}

void Tray::ShowMenu(int x, int y) {
  const HMENU menu = BuildMenu();
  if (menu == nullptr) return;
  // Öne alınmazsa başka yere tıklayınca menü kapanmaz.
  ::SetForegroundWindow(window_);
  const UINT align = ::GetSystemMetrics(SM_MENUDROPALIGNMENT) != 0
                         ? TPM_RIGHTALIGN
                         : TPM_LEFTALIGN;
  const int picked = ::TrackPopupMenuEx(
      menu, align | TPM_BOTTOMALIGN | TPM_RIGHTBUTTON | TPM_RETURNCMD, x, y,
      window_, nullptr);
  ::DestroyMenu(menu);
  if (window_ != nullptr) ::PostMessageW(window_, WM_NULL, 0, 0);
  Pick(static_cast<UINT>(picked));
}

LRESULT CALLBACK Tray::WndProc(HWND window, UINT message, WPARAM wparam,
                               LPARAM lparam) noexcept {
  if (message == WM_NCCREATE) {
    auto* create = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<Tray*>(create->lpCreateParams);
    self->window_ = window;
    ::SetWindowLongPtrW(window, GWLP_USERDATA,
                        reinterpret_cast<LONG_PTR>(self));
  }
  auto* self =
      reinterpret_cast<Tray*>(::GetWindowLongPtrW(window, GWLP_USERDATA));
  if (self == nullptr) return ::DefWindowProcW(window, message, wparam, lparam);
  return self->Handle(window, message, wparam, lparam);
}

LRESULT Tray::Handle(HWND window, UINT message, WPARAM wparam,
                     LPARAM lparam) noexcept {
  if (message == taskbar_created_ && taskbar_created_ != 0) {
    if (active_) added_ = Add();
    return 0;
  }
  switch (message) {
    case kIconMessage:
      if (!active_) return 0;
      // NOTIFYICON_VERSION_4: olay LOWORD(lparam), yer wparam.
      switch (LOWORD(lparam)) {
        case NIN_SELECT:
        case NIN_KEYSELECT:
          if (events_.open) events_.open();
          break;
        case WM_CONTEXTMENU:
          ShowMenu(GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam));
          break;
        case NIN_BALLOONUSERCLICK:
          if (events_.open) events_.open();
          if (events_.clicked) events_.clicked(tag_);
          break;
      }
      return 0;
    case kOpenMessage:
      if (events_.open) events_.open();
      return 0;
    case WM_COPYDATA: {
      const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (data == nullptr ||
          (data->dwData != kChatData && data->dwData != kCallData) ||
          data->lpData == nullptr || data->cbData == 0 ||
          data->cbData > kMaxRequestBytes) {
        return FALSE;
      }
      const std::string value(static_cast<const char*>(data->lpData),
                              data->cbData);
      if (events_.open) events_.open();
      const auto& on = data->dwData == kCallData ? events_.call : events_.chat;
      if (on) on(value);
      return TRUE;
    }
    case kQuitMessage:
      if (events_.quit) events_.quit();
      return 0;
    case WM_TIMER:
      if (wparam == kRetryTimer && active_ && !added_) added_ = Add();
      return 0;
    case WM_CLOSE:
      return 0;  // yalnız Destroy() kapatır
    case WM_NCDESTROY:
      ::SetWindowLongPtrW(window, GWLP_USERDATA, 0);
      window_ = nullptr;
      break;
  }
  return ::DefWindowProcW(window, message, wparam, lparam);
}

bool ClaimSingleInstance(bool quit, const std::string& chat,
                         const std::string& call) {
  const std::string& request = call.empty() ? chat : call;
  // Tutamaç süreç bitene kadar açık kalır.
  const HANDLE mutex = ::CreateMutexW(nullptr, FALSE, kMutexName);
  // Öteki uygulama açılıyor ya da kapanıyor olabilir: penceresi görünene veya kilidi bırakana
  // kadar beklenir.
  for (int i = 0; i < 100; ++i) {
    // Kilit başka kullanıcınınsa açılamayabilir (kaldırma başka hesapla); pencere yine aranır.
    const DWORD wait =
        mutex == nullptr ? WAIT_FAILED : ::WaitForSingleObject(mutex, 0);
    if (wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED) {
      if (quit) ::ReleaseMutex(mutex);
      return !quit;
    }
    if (const HWND other = ::FindWindowW(kClassName, nullptr)) {
      DWORD pid = 0;
      ::GetWindowThreadProcessId(other, &pid);
      ::AllowSetForegroundWindow(pid);
      if (!quit && !request.empty() && request.size() <= kMaxRequestBytes) {
        COPYDATASTRUCT data{call.empty() ? kChatData : kCallData,
                            static_cast<DWORD>(request.size()),
                            const_cast<char*>(request.data())};
        DWORD_PTR taken = FALSE;
        if (::SendMessageTimeoutW(other, WM_COPYDATA, 0,
                                  reinterpret_cast<LPARAM>(&data),
                                  SMTO_ABORTIFHUNG, 5000, &taken) != 0 &&
            taken != FALSE) {
          return false;
        }
        // Eski sürüm ya da yanıt yok: en azından pencere açılsın.
      }
      if (!::PostMessageW(other, quit ? kQuitMessage : kOpenMessage, 0, 0)) {
        return !quit;  // ulaşılamıyor (ör. yönetici olarak açılmış)
      }
      // Kaldırma programı dosyalar bırakılsın diye bekler.
      if (quit && mutex != nullptr) {
        ::WaitForSingleObject(mutex, 5000);
      } else if (quit) {
        ::Sleep(2000);
      }
      return false;
    }
    if (mutex == nullptr) break;
    ::Sleep(50);
  }
  return !quit;
}

std::wstring CutText(const std::wstring& text, size_t max) {
  if (text.size() <= max) return text;
  if (max == 0) return L"";
  size_t end = max - 1;
  if (end > 0 && IS_HIGH_SURROGATE(text[end - 1])) --end;
  return text.substr(0, end) + L"\u2026";
}

bool AutoStartEnabled(const wchar_t* name) {
  wchar_t value[1024];
  DWORD size = sizeof(value);
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, name, RRF_RT_REG_SZ,
                        nullptr, value, &size) == ERROR_SUCCESS &&
         ::lstrcmpiW(value, AutoStartCommand().c_str()) == 0;
}

bool SetAutoStart(bool on, const wchar_t* name) {
  if (!on) {
    const LSTATUS r = ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, name);
    return r == ERROR_SUCCESS || r == ERROR_FILE_NOT_FOUND;
  }
  const std::wstring command = AutoStartCommand();
  if (command.empty()) return false;
  return ::RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, name, REG_SZ,
                           command.c_str(),
                           static_cast<DWORD>((command.size() + 1) *
                                              sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}
