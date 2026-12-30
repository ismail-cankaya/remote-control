#ifndef RUNNER_TRAY_H_
#define RUNNER_TRAY_H_

#include <windows.h>
#include <shellapi.h>

#include <functional>
#include <string>
#include <utility>
#include <vector>

// Bildirim alanı (saat yanı) simgesi, menüsü ve uyarıları (ADR-0039). Kendi gizli penceresi
// vardır; ikinci kez açılan uygulama var olanı bu pencereyle bulur.
class Tray {
 public:
  struct Events {
    std::function<void()> open;  // simgeye tıklandı, Aç ya da uygulama yeniden açıldı
    std::function<void()> quit;  // Çıkış
    std::function<void(const std::string& tag)> clicked;  // uyarıya tıklandı
    std::function<void(const std::string& client)> chat;  // ikinci açılış --chat ile geldi
    std::function<void(const std::string& ticket)> call;  // ikinci açılış --call ile geldi
    std::function<void()> ask;  // menüden ek süre istendi
    std::function<void()> child;  // menüden "Birine ver" (kişi yokken) ya da "Geri al" seçildi
    std::function<void()> status;  // menüden kalan süre satırı seçildi
    std::function<void(const std::string& id)> give;  // "Birine ver" altında kişi seçildi
  };

  Tray() = default;
  ~Tray();
  Tray(const Tray&) = delete;
  Tray& operator=(const Tray&) = delete;

  bool Create(Events events);
  void Destroy();

  // Simgeyi gösterir ya da kaldırır.
  void SetActive(bool on);
  bool active() const { return active_; }

  // İpucunda ve menünün başında görünen satır (kalan süre); boş: yok.
  void SetStatus(const std::wstring& text);
  // Menüde satırın altında "Ek süre iste" görünsün mü.
  void SetCanAsk(bool on) { can_ask_ = on; }
  struct Person {
    std::string id;
    std::wstring name;
  };
  // "Birine ver" altında seçilecek kişiler; boşsa satır tek başına durur.
  void SetPeople(std::vector<Person> people) { people_ = std::move(people); }
  // Menüdeki "Birine ver" ya da "Geri al": görünsün mü, bilgisayar şu an başkasında mı.
  void SetChild(bool shown, bool on) {
    child_shown_ = shown;
    child_on_ = on;
  }
  // Menünün ve ipucunun dili; varsayılan Türkçe.
  void SetEnglish(bool on);
  // Menüyü kurar; çağıran DestroyMenu ile bırakır.
  HMENU BuildMenu() const;
  // Menüde seçileni yapar.
  void Pick(UINT id);
  // Simgenin ipucu.
  std::wstring Tip() const;

  // Uyarı çıkarır; Rahatsız Etmeyin açıkken Windows göstermez. Simge yoksa false.
  bool Notify(const std::wstring& title, const std::wstring& body,
              const std::string& tag);

  // Görünen son uyarı bu etiketinse kaldırır (biten arama); sonrakine dokunmaz.
  void ClearNotification(const std::string& tag);

  HWND window() const { return window_; }

 private:
  static LRESULT CALLBACK WndProc(HWND window, UINT message, WPARAM wparam,
                                  LPARAM lparam) noexcept;
  LRESULT Handle(HWND window, UINT message, WPARAM wparam,
                 LPARAM lparam) noexcept;
  NOTIFYICONDATAW Data() const;
  bool Add();
  void UpdateTip();
  void ShowMenu(int x, int y);

  Events events_;
  HWND window_ = nullptr;
  HICON small_icon_ = nullptr;
  HICON large_icon_ = nullptr;
  UINT taskbar_created_ = 0;
  bool active_ = false;
  bool added_ = false;
  std::string tag_;  // son uyarının
  std::wstring status_;
  bool english_ = false;
  bool can_ask_ = false;
  bool child_shown_ = false;
  bool child_on_ = false;
  std::vector<Person> people_;
};

// Açılışta bir kez çağrılır. true: tek uygulama bu; false: başka biri çalışıyordu, ona iletildi
// (penceresini göster, `chat` doluysa o konuşmayı, `call` doluysa görüşmeyi aç ya da `quit` ise kapan). `quit` için çalışan
// yoksa da false.
bool ClaimSingleInstance(bool quit, const std::string& chat = "",
                         const std::string& call = "");

// En çok max UTF-16 birimi; bir karakteri (vekil çift) ortadan bölmez, kesilirse … ile biter.
std::wstring CutText(const std::wstring& text, size_t max);

// "Windows açılınca başlat": bu programın yolu --hidden ile HKCU Run kaydına yazılır.
constexpr wchar_t kAutoStartName[] = L"RemoteControl";
bool AutoStartEnabled(const wchar_t* name = kAutoStartName);
bool SetAutoStart(bool on, const wchar_t* name = kAutoStartName);

#endif  // RUNNER_TRAY_H_
