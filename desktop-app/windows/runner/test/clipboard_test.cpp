// clipboard testleri; bağımlılıksız küçük koşucu. Hata varsa çıkış kodu 1.
// DİKKAT: `canli` argümanıyla kullanıcının panosunu değiştirir.
// cmake --build desktop-app/build/windows/x64 --config Release --target clipboard_test
#include "../clipboard.h"

#include <cstdio>
#include <cstring>
#include <string>

namespace {

int failures = 0;

#define CHECK(cond)                                              \
  do {                                                           \
    if (!(cond)) {                                               \
      ++failures;                                                \
      std::printf("HATA %s:%d: %s\n", __FILE__, __LINE__, #cond); \
    }                                                            \
  } while (0)

void Lines() {
  CHECK(ToClipboardLines(L"a\nb\r\nc\n") == L"a\r\nb\r\nc\r\n");
  CHECK(FromClipboardLines(L"a\r\nb\rc\nd\r") == L"a\nb\nc\nd\n");
  CHECK(FromClipboardLines(L"").empty());
}

void Put(const wchar_t* format, DWORD value) {
  ::OpenClipboard(nullptr);
  const HGLOBAL h = ::GlobalAlloc(GMEM_MOVEABLE, sizeof(value));
  *static_cast<DWORD*>(::GlobalLock(h)) = value;
  ::GlobalUnlock(h);
  ::SetClipboardData(::RegisterClipboardFormatW(format), h);
  ::CloseClipboard();
}

void Live() {
  const std::string text = u8"\u00c7a\u011fr\u0131 \U0001F642\nikinci sat\u0131r";
  CHECK(WriteClipboardText(text, false) == ClipboardStatus::kOk);
  ClipboardResult r = ReadClipboardText(false);
  CHECK(r.status == ClipboardStatus::kOk && r.text == text && !r.sensitive);

  // İzleyici bu işarete bakar (windows-agent/internal/clipboard).
  CHECK(::IsClipboardFormatAvailable(
      ::RegisterClipboardFormatW(L"RemoteControlClipboard")));

  CHECK(WriteClipboardText("gizli", true) == ClipboardStatus::kOk);
  r = ReadClipboardText(false);
  CHECK(r.status == ClipboardStatus::kSensitive && r.text.empty());
  r = ReadClipboardText(true);
  CHECK(r.status == ClipboardStatus::kOk && r.text == "gizli" && r.sensitive);

  for (const wchar_t* name :
       {L"CanIncludeInClipboardHistory", L"CanUploadToCloudClipboard"}) {
    for (const DWORD value : {0u, 1u}) {
      CHECK(WriteClipboardText("x", false) == ClipboardStatus::kOk);
      Put(name, value);
      CHECK(ReadClipboardText(true).sensitive == (value == 0));
    }
  }

  const std::string max(128 * 1024, '\n');
  CHECK(WriteClipboardText(max, false) == ClipboardStatus::kOk);
  CHECK(ReadClipboardText(false).text == max);
  CHECK(WriteClipboardText(std::string(300 * 1024, 'a'), false) ==
        ClipboardStatus::kOk);
  CHECK(ReadClipboardText(false).status == ClipboardStatus::kTooLarge);

  ::OpenClipboard(nullptr);
  ::EmptyClipboard();
  ::CloseClipboard();
  CHECK(ReadClipboardText(false).status == ClipboardStatus::kEmpty);

  HWND other = ::CreateWindowExW(0, L"STATIC", nullptr, 0, 0, 0, 0, 0,
                                 HWND_MESSAGE, nullptr, nullptr, nullptr);
  ::OpenClipboard(other);
  CHECK(WriteClipboardText("x", false) == ClipboardStatus::kBusy);
  ::CloseClipboard();
  CHECK(WriteClipboardText("x", false) == ClipboardStatus::kOk);
}

void Bmp() {
  BITMAPINFOHEADER h{};
  h.biSize = sizeof(h);
  h.biWidth = 1;
  h.biHeight = 1;
  h.biPlanes = 1;
  h.biBitCount = 32;
  std::vector<char> dib(sizeof(h) + 4);
  std::memcpy(dib.data(), &h, sizeof(h));
  std::vector<uint8_t> bmp = BmpFromDib(dib);
  CHECK(bmp.size() == 14 + dib.size() && bmp[0] == 'B' && bmp[1] == 'M');
  CHECK(bmp[10] == 14 + 40);
  h.biCompression = BI_BITFIELDS;
  dib.resize(sizeof(h) + 16);
  std::memcpy(dib.data(), &h, sizeof(h));
  CHECK(BmpFromDib(dib)[10] == 14 + 52);
  CHECK(BmpFromDib(std::vector<char>(10)).empty());
  CHECK(BmpFromDib(std::vector<char>(100)).empty());
}

}  // namespace

int main(int argc, char** argv) {
  Lines();
  Bmp();
  if (argc > 1 && std::string(argv[1]) == "canli") Live();
  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures == 0 ? 0 : 1;
}
