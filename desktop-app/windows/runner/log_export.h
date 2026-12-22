#ifndef RUNNER_LOG_EXPORT_H_
#define RUNNER_LOG_EXPORT_H_

#include <windows.h>

#include <string>

// Günlüğü dışa aktarma (ADR-0036 §8): `rc-service.exe export-logs <zip>` komutunu yönetici
// onayıyla (UAC) çalıştırır.

enum class LogExportResult { kDone, kCancelled, kFailed, kUnavailable };

// Dart'taki LogExportResult adı.
const char* LogExportResultName(LogExportResult result);

// Tek argümanı Windows komut satırı kurallarına göre tırnaklar (CommandLineToArgvW'nin tersi).
std::wstring QuoteArgument(const std::wstring& arg);

// `{app}\app\rc_desktop.exe` için `{app}\rc-service.exe`; uygulama kurulu düzende değilse boş.
// PATH'e ya da çalışma klasörüne bakılmaz: yönetici haklarıyla başka bir program çalışmasın.
std::wstring ServicePathFor(const std::wstring& app_exe);

// Bu uygulamanın yanındaki rc-service.exe; yoksa boş.
std::wstring FindService();

// rc-service.exe'yi yönetici onayıyla (UAC) çalıştırır ve bitmesini bekler. Çıkış kodunu, onay
// verilmediyse kElevationCancelled, başlatılamadıysa kElevationFailed döner. Arayüz iş
// parçacığında çağrılmaz.
constexpr int kElevationCancelled = -1;
constexpr int kElevationFailed = -2;
int RunServiceElevated(HWND owner, const std::wstring& service,
                       const std::wstring& parameters);

// Komutu çalıştırır ve bitmesini bekler. Arayüz iş parçacığında çağrılmaz.
LogExportResult RunLogExport(HWND owner, const std::wstring& service,
                             const std::wstring& target);

#endif  // RUNNER_LOG_EXPORT_H_
