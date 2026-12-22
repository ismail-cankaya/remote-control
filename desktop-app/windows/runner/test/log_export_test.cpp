// log_export testleri; bağımlılıksız küçük koşucu. Hata varsa çıkış kodu 1.
// cmake --build desktop-app/build/windows/x64 --config Release --target log_export_test
#include "../log_export.h"

#include <shellapi.h>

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

// Windows komut satırını ayrıştırınca argüman aynen geri gelmeli.
bool RoundTrips(const std::wstring& arg) {
  const std::wstring line = L"x.exe export-logs " + QuoteArgument(arg);
  int count = 0;
  LPWSTR* argv = ::CommandLineToArgvW(line.c_str(), &count);
  const bool ok = argv != nullptr && count == 3 && arg == argv[2];
  ::LocalFree(argv);
  return ok;
}

void Quoting() {
  CHECK(QuoteArgument(L"C:\\a b\\g.zip") == L"\"C:\\a b\\g.zip\"");
  CHECK(QuoteArgument(L"C:\\a b\\") == L"\"C:\\a b\\\\\"");
  CHECK(RoundTrips(L"C:\\Users\\Ali Veli\\Desktop\\g\u00fcnl\u00fck.zip"));
  CHECK(RoundTrips(L"C:\\sonu ters b\u00f6l\u00fc\\"));
  CHECK(RoundTrips(L"C:\\iki\\\\"));
  CHECK(RoundTrips(L"a\" b\\\" --c"));
  CHECK(RoundTrips(L""));
}

void ServicePath() {
  CHECK(ServicePathFor(L"C:\\Program Files\\RemoteControl\\app\\rc_desktop.exe") ==
        L"C:\\Program Files\\RemoteControl\\rc-service.exe");
  CHECK(ServicePathFor(L"D:\\RC\\App\\rc_desktop.exe") ==
        L"D:\\RC\\rc-service.exe");
  // Geliştirici derlemesi: üst klasör `app` değil.
  CHECK(ServicePathFor(L"C:\\src\\runner\\Release\\rc_desktop.exe").empty());
  CHECK(ServicePathFor(L"rc_desktop.exe").empty());
  CHECK(ServicePathFor(L"C:\\rc_desktop.exe").empty());
  CHECK(FindService().empty());
}

void Names() {
  CHECK(std::string(LogExportResultName(LogExportResult::kDone)) == "done");
  CHECK(std::string(LogExportResultName(LogExportResult::kCancelled)) ==
        "cancelled");
  CHECK(std::string(LogExportResultName(LogExportResult::kFailed)) == "failed");
  CHECK(std::string(LogExportResultName(LogExportResult::kUnavailable)) ==
        "unavailable");
}

}  // namespace

int main() {
  Quoting();
  ServicePath();
  Names();
  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures == 0 ? 0 : 1;
}
