#ifndef RUNNER_CLIPBOARD_H_
#define RUNNER_CLIPBOARD_H_

#include <windows.h>

#include <string>

// Bu PC'nin panosundan düz metin okuma ve yazma (ADR-0038). Kurallar yardımcınınkiyle aynıdır
// (windows-agent/internal/clipboard). Pano başka programda açıksa ~1 sn denenir, sahibi yanıt
// vermezse çağrı bekler: arayüz iş parçacığında çağrılmaz.

enum class ClipboardStatus { kOk, kEmpty, kSensitive, kBusy, kTooLarge, kFailed };

struct ClipboardResult {
  ClipboardStatus status = ClipboardStatus::kFailed;
  std::string text;  // UTF-8, satır sonu \n
  bool sensitive = false;
};

// İçerik hassas işaretliyse metin yalnız allow_sensitive ile okunur (kSensitive).
ClipboardResult ReadClipboardText(bool allow_sensitive);

// Hassas metin Windows pano geçmişine ve bulut panosuna alınmaz.
ClipboardStatus WriteClipboardText(const std::string& text, bool sensitive);

// Satır sonu çevirileri (testler için açık).
std::wstring ToClipboardLines(const std::wstring& text);
std::wstring FromClipboardLines(const std::wstring& text);

#endif  // RUNNER_CLIPBOARD_H_
