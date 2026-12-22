#ifndef RUNNER_CLIPBOARD_H_
#define RUNNER_CLIPBOARD_H_

#include <windows.h>

#include <cstdint>
#include <string>
#include <vector>

// Bu PC'nin panosundan düz metin okuma ve yazma (ADR-0038). Kurallar yardımcınınkiyle aynıdır
// (windows-agent/internal/clipboard). Pano başka programda açıksa ~1 sn denenir, sahibi yanıt
// vermezse çağrı bekler: arayüz iş parçacığında çağrılmaz.

enum class ClipboardStatus { kOk, kEmpty, kSensitive, kBusy, kTooLarge, kFailed };

struct ClipboardResult {
  ClipboardStatus status = ClipboardStatus::kFailed;
  std::string text;  // UTF-8, satır sonu \n
  bool sensitive = false;
  std::vector<uint8_t> image;  // PNG ya da BMP dosyası
  bool png = false;
};

// İçerik hassas işaretliyse metin yalnız allow_sensitive ile okunur (kSensitive).
ClipboardResult ReadClipboardText(bool allow_sensitive);

// Panodaki görsel (ADR-0053): varsa PNG, yoksa DIB'den kurulan BMP. Metin de varsa kEmpty.
ClipboardResult ReadClipboardImage();

// CF_DIB bloğunun önüne BMP dosya başlığını koyar; başlık bozuksa boş (testler için açık).
std::vector<uint8_t> BmpFromDib(const std::vector<char>& dib);

// Hassas metin Windows pano geçmişine ve bulut panosuna alınmaz.
ClipboardStatus WriteClipboardText(const std::string& text, bool sensitive);

// Satır sonu çevirileri (testler için açık).
std::wstring ToClipboardLines(const std::wstring& text);
std::wstring FromClipboardLines(const std::wstring& text);

#endif  // RUNNER_CLIPBOARD_H_
