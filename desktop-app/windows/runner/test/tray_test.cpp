// Bildirim alanı testleri; bağımlılıksız küçük koşucu. Hata varsa çıkış kodu 1.
// DİKKAT: `canli` argümanıyla görev çubuğuna kısa süre simge ekler, uyarı çıkarır ve
// HKCU Run altına geçici bir kayıt yazıp siler.
// cmake --build desktop-app/build/windows/x64 --config Release --target tray_test
#include "../tray.h"

#include <atomic>
#include <cstdio>
#include <string>
#include <thread>

namespace {

int failures = 0;

#define CHECK(cond)                                              \
  do {                                                           \
    if (!(cond)) {                                               \
      ++failures;                                                \
      std::printf("HATA %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    }                                                            \
  } while (0)

void Cut() {
  CHECK(CutText(L"abc", 3) == L"abc");
  CHECK(CutText(L"abcd", 3) == L"ab\u2026");
  CHECK(CutText(L"", 3).empty());
  CHECK(CutText(L"abc", 0).empty());
  CHECK(CutText(L"abc", 1) == L"\u2026");
  // Vekil çift bölünmez: a 🙂 b c → 3 birime "a…".
  CHECK(CutText(L"a\U0001F642bc", 3) == L"a\u2026");
  CHECK(CutText(L"a\U0001F642bc", 4) == L"a\U0001F642\u2026");
  const std::wstring smiles = [] {
    std::wstring s;
    for (int i = 0; i < 200; ++i) s += L"\U0001F642";
    return s;
  }();
  const std::wstring cut = CutText(smiles, 255);
  CHECK(cut.size() == 255 && cut.back() == L'\u2026' &&
        IS_LOW_SURROGATE(cut[cut.size() - 2]));
}

void Pump() {
  MSG msg;
  while (::PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
    ::DispatchMessageW(&msg);
  }
}

void Events() {
  int opened = 0, quit = 0, child = 0, status = 0;
  std::string clicked, chat, call, given;
  Tray tray;
  CHECK(tray.Create({[&] { ++opened; }, [&] { ++quit; },
                     [&](const std::string& t) { clicked = t; },
                     [&](const std::string& c) { chat = c; },
                     [&](const std::string& c) { call = c; }, [] {},
                     [&] { ++child; }, [&] { ++status; },
                     [&](const std::string& id) { given = id; }}));
  const HWND w = tray.window();
  // "Birine ver" ve "Geri al" (4): yoksa görünmez; geri alırken pencere de açılır.
  const auto state = [&] {
    const HMENU menu = tray.BuildMenu();
    const UINT s = ::GetMenuState(menu, 4, MF_BYCOMMAND);
    ::DestroyMenu(menu);
    return s;
  };
  CHECK(state() == static_cast<UINT>(-1));
  tray.SetChild(true, false);
  CHECK(state() != static_cast<UINT>(-1));
  tray.Pick(4);
  CHECK(child == 1 && opened == 0);
  // Kişiler varsa alt menüden seçilir.
  tray.SetPeople({{"child:1", L"Ada & Efe"}, {"child:2", L"Ali"}});
  CHECK(state() == static_cast<UINT>(-1));
  {
    const HMENU menu = tray.BuildMenu();
    wchar_t text[64] = L"";
    ::GetMenuStringW(menu, 100, text, 64, MF_BYCOMMAND);
    CHECK(std::wstring(text) == L"Ada && Efe");
    ::DestroyMenu(menu);
  }
  tray.Pick(101);
  CHECK(given == "child:2" && child == 1 && opened == 0);
  given.clear();
  tray.Pick(102);  // listede yok
  CHECK(given.empty());
  tray.SetChild(true, true);
  CHECK(state() != static_cast<UINT>(-1));
  tray.Pick(4);
  CHECK(child == 2 && opened == 1);
  opened = 0;
  CHECK(::FindWindowW(L"RemoteControlTray", nullptr) == w);
  CHECK(!tray.Notify(L"a", L"b", "t"));  // simge yok
  // Simge yokken gelen olay yok sayılır.
  ::SendMessageW(w, WM_APP + 1, 0, NIN_SELECT);
  CHECK(opened == 0);
  tray.SetStatus(L"Kalan s\u00fcre: 5 dk");  // simgeden önce de verilebilir
  tray.SetActive(true);
  CHECK(tray.active());
  CHECK(tray.Tip() == L"Uzaktan Kontrol\nKalan s\u00fcre: 5 dk");
  tray.Pick(5);  // kalan süre satırı çocuk ekranını açar
  CHECK(status == 1 && opened == 1);
  opened = 0;
  tray.SetStatus(std::wstring(300, L'x'));  // ipucu sınırını aşan metin
  tray.SetStatus(L"");
  CHECK(tray.Tip() == L"Uzaktan Kontrol");
  tray.SetEnglish(true);
  CHECK(tray.Tip() == L"Remote Control");
  tray.SetEnglish(false);
  ::SendMessageW(w, WM_APP + 1, 0, MAKELPARAM(NIN_SELECT, 1));
  CHECK(opened == 1);
  tray.Notify(L"Sohbet: Ay\u015fe", std::wstring(400, L'x'), "tel-1");
  ::SendMessageW(w, WM_APP + 1, 0, MAKELPARAM(NIN_BALLOONUSERCLICK, 1));
  CHECK(opened == 2);
  CHECK(clicked == "tel-1");
  tray.ClearNotification("tel-2");  // başkasının uyarısı: durur
  ::SendMessageW(w, WM_APP + 1, 0, MAKELPARAM(NIN_BALLOONUSERCLICK, 1));
  CHECK(clicked == "tel-1");
  tray.ClearNotification("tel-1");
  ::SendMessageW(w, WM_APP + 1, 0, MAKELPARAM(NIN_BALLOONUSERCLICK, 1));
  CHECK(clicked.empty());
  opened = 2;
  ::SendMessageW(w, ::RegisterWindowMessageW(L"TaskbarCreated"), 0, 0);
  CHECK(tray.active());
  ::SendMessageW(w, WM_CLOSE, 0, 0);
  CHECK(::IsWindow(w));

  // İkinci uygulama: kilidi bu iş parçacığı tutar, öteki bulup iletir.
  CHECK(ClaimSingleInstance(false));
  bool second = true;
  std::thread([&] { second = ClaimSingleInstance(false); }).join();
  CHECK(!second);
  Pump();
  CHECK(opened == 3 && quit == 0);
  // --chat ile açılan ikinci uygulama konuşmayı iletir; yanıt bu iş parçacığından gelir.
  std::atomic<bool> done{false};
  std::thread chatter([&] {
    second = ClaimSingleInstance(false, "tel \"1\" \xC5\x9F");
    done = true;
  });
  while (!done) {
    Pump();
    ::Sleep(5);
  }
  chatter.join();
  CHECK(!second && opened == 4 && chat == "tel \"1\" \xC5\x9F");
  // --call ile açılan görüşmenin biletini iletir; konuşma isteğiyle karışmaz.
  done = false;
  std::thread caller([&] {
    second = ClaimSingleInstance(false, "", "BILET");
    done = true;
  });
  while (!done) {
    Pump();
    ::Sleep(5);
  }
  caller.join();
  CHECK(!second && opened == 5 && call == "BILET" &&
        chat == "tel \"1\" \xC5\x9F");
  COPYDATASTRUCT other{1, 3, const_cast<char*>("abc")};  // başka programın verisi
  CHECK(::SendMessageW(w, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&other)) ==
        FALSE);
  CHECK(opened == 5);
  ::PostMessageW(w, WM_APP + 3, 0, 0);
  Pump();
  CHECK(quit == 1);

  tray.SetActive(false);
  CHECK(!tray.active());
  tray.Destroy();
  CHECK(!::IsWindow(w));
}

void AutoStart() {
  constexpr wchar_t kName[] = L"RemoteControlTrayTest";
  CHECK(!AutoStartEnabled(kName));
  CHECK(SetAutoStart(false, kName));
  CHECK(SetAutoStart(true, kName));
  CHECK(AutoStartEnabled(kName));
  CHECK(SetAutoStart(false, kName));
  CHECK(!AutoStartEnabled(kName));
}

}  // namespace

int main(int argc, char** argv) {
  Cut();
  if (argc > 1 && std::string(argv[1]) == "canli") {
    Events();
    AutoStart();
  }
  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures == 0 ? 0 : 1;
}
