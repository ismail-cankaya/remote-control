#include "clipboard.h"

#include <cstring>
#include <iterator>
#include <vector>

namespace {

// Aktarım sınırı 128 KiB UTF-8 (protocol/README.md §5.13); kesin denetim Dart'tadır.
constexpr size_t kMaxBytes = 128 * 1024;

// Görsel sınırları (windows-agent/internal/clipboard/image.go): PNG 16 MiB, açık hâli 8K ekran.
constexpr size_t kMaxImageBytes = 16 * 1024 * 1024;
constexpr size_t kMaxDibBytes = size_t{7680} * 4320 * 4 + 4096;

// Dart 3 sn bekler (ChannelLocalClipboard); bundan geç kalan yazma yapılmaz.
constexpr ULONGLONG kWriteLimitMs = 2500;

// "Cloud Clipboard and Clipboard History Formats": ilkinin varlığı, diğer ikisinin 0 değeri.
constexpr const wchar_t* kExcludeFormat =
    L"ExcludeClipboardContentFromMonitorProcessing";
constexpr const wchar_t* kHistoryFormat = L"CanIncludeInClipboardHistory";
constexpr const wchar_t* kCloudFormat = L"CanUploadToCloudClipboard";

// Başka cihazdan alınan metnin işareti: yardımcının pano izleyicisi onu yeni bir kopyalama
// saymaz (windows-agent/internal/clipboard fmtOwn).
constexpr const wchar_t* kOwnFormat = L"RemoteControlClipboard";

// Panoyu açık tutar; yazabilmek için panonun sahibi görünmez bir pencere olur.
class OpenedClipboard {
 public:
  OpenedClipboard() {
    // Yanıt vermeyen sahibin panosunu açıp beklemek onu bütün programlara kapatırdı.
    const HWND owner = ::GetClipboardOwner();
    if (owner != nullptr && ::IsHungAppWindow(owner)) {
      hung_ = true;
      return;
    }
    window_ = ::CreateWindowExW(0, L"STATIC", nullptr, 0, 0, 0, 0, 0,
                                HWND_MESSAGE, nullptr, nullptr, nullptr);
    if (window_ == nullptr) return;
    constexpr DWORD kDelays[] = {10, 20, 40, 80, 150, 200, 250, 250};
    for (size_t i = 0;; ++i) {
      if (::OpenClipboard(window_)) {
        open_ = true;
        return;
      }
      if (i == std::size(kDelays)) return;
      ::Sleep(kDelays[i]);
    }
  }
  ~OpenedClipboard() {
    if (open_) ::CloseClipboard();
    if (window_ != nullptr) ::DestroyWindow(window_);
  }
  OpenedClipboard(const OpenedClipboard&) = delete;
  OpenedClipboard& operator=(const OpenedClipboard&) = delete;

  ClipboardStatus status() const {
    if (open_) return ClipboardStatus::kOk;
    return window_ == nullptr && !hung_ ? ClipboardStatus::kFailed
                                        : ClipboardStatus::kBusy;
  }

 private:
  HWND window_ = nullptr;
  bool open_ = false;
  bool hung_ = false;
};

// Biçimin en çok max baytını kopyalar.
bool ReadData(UINT format, size_t max, std::vector<char>* out) {
  const HANDLE handle = ::GetClipboardData(format);
  if (handle == nullptr) return false;
  const void* data = ::GlobalLock(handle);
  if (data == nullptr) return false;
  const size_t size = ::GlobalSize(handle);
  out->resize(size < max ? size : max);
  if (!out->empty()) std::memcpy(out->data(), data, out->size());
  ::GlobalUnlock(handle);
  return true;
}

// Değeri okunamayan işaret hassas sayılır.
bool IsSensitive() {
  if (::IsClipboardFormatAvailable(::RegisterClipboardFormatW(kExcludeFormat))) {
    return true;
  }
  for (const wchar_t* name : {kHistoryFormat, kCloudFormat}) {
    const UINT format = ::RegisterClipboardFormatW(name);
    if (!::IsClipboardFormatAvailable(format)) continue;
    std::vector<char> data;
    DWORD value = 0;
    if (!ReadData(format, sizeof(value), &data) || data.size() < sizeof(value)) {
      return true;
    }
    std::memcpy(&value, data.data(), sizeof(value));
    if (value == 0) return true;
  }
  return false;
}

bool PutData(UINT format, const void* data, size_t size) {
  if (format == 0) return false;
  const HGLOBAL handle = ::GlobalAlloc(GMEM_MOVEABLE, size);
  if (handle == nullptr) return false;
  void* target = ::GlobalLock(handle);
  if (target != nullptr) {
    std::memcpy(target, data, size);
    ::GlobalUnlock(handle);
    if (::SetClipboardData(format, handle) != nullptr) {
      return true;  // blok artık Windows'undur
    }
  }
  ::GlobalFree(handle);
  return false;
}

}  // namespace

std::wstring ToClipboardLines(const std::wstring& text) {
  std::wstring out;
  out.reserve(text.size());
  for (size_t i = 0; i < text.size(); ++i) {
    if (text[i] == L'\n' && (i == 0 || text[i - 1] != L'\r')) out += L'\r';
    out += text[i];
  }
  return out;
}

std::wstring FromClipboardLines(const std::wstring& text) {
  std::wstring out;
  out.reserve(text.size());
  for (size_t i = 0; i < text.size(); ++i) {
    if (text[i] != L'\r') {
      out += text[i];
    } else if (i + 1 == text.size() || text[i + 1] != L'\n') {
      out += L'\n';
    }
  }
  return out;
}

ClipboardResult ReadClipboardText(bool allow_sensitive) {
  ClipboardResult result;
  if (!::IsClipboardFormatAvailable(CF_UNICODETEXT)) {
    result.status = ClipboardStatus::kEmpty;
    return result;
  }
  std::vector<char> data;
  {
    const OpenedClipboard clipboard;
    result.status = clipboard.status();
    if (result.status != ClipboardStatus::kOk) return result;
    if (!::IsClipboardFormatAvailable(CF_UNICODETEXT)) {
      result.status = ClipboardStatus::kEmpty;
      return result;
    }
    result.sensitive = IsSensitive();
    if (result.sensitive && !allow_sensitive) {
      result.status = ClipboardStatus::kSensitive;
      return result;
    }
    // \r\n tek bayta iner: en çok iki kat birim gerekir.
    if (!ReadData(CF_UNICODETEXT, (2 * kMaxBytes + 1) * sizeof(wchar_t), &data)) {
      result.status = ClipboardStatus::kFailed;
      return result;
    }
  }
  std::wstring wide(data.size() / sizeof(wchar_t), L'\0');
  if (!wide.empty()) {
    std::memcpy(wide.data(), data.data(), wide.size() * sizeof(wchar_t));
  }
  wide.resize(::wcsnlen(wide.data(), wide.size()));
  if (wide.size() > 2 * kMaxBytes) {
    result.status = ClipboardStatus::kTooLarge;
    return result;
  }
  wide = FromClipboardLines(wide);
  if (wide.empty()) {
    result.status = ClipboardStatus::kEmpty;
    result.sensitive = false;
    return result;
  }
  // Bozuk UTF-16 yer tutucuya (U+FFFD) döner.
  const int size = static_cast<int>(wide.size());
  const int length = ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), size,
                                           nullptr, 0, nullptr, nullptr);
  if (length <= 0) {
    result.status = ClipboardStatus::kFailed;
    return result;
  }
  result.text.resize(static_cast<size_t>(length));
  ::WideCharToMultiByte(CP_UTF8, 0, wide.data(), size, result.text.data(),
                        length, nullptr, nullptr);
  return result;
}

std::vector<uint8_t> BmpFromDib(const std::vector<char>& dib) {
  BITMAPINFOHEADER header;
  if (dib.size() < sizeof(header)) return {};
  std::memcpy(&header, dib.data(), sizeof(header));
  if (header.biSize < sizeof(header) || header.biClrUsed > 256) return {};
  size_t offset = static_cast<size_t>(header.biSize) +
                  header.biClrUsed * sizeof(RGBQUAD);
  if (header.biClrUsed == 0 && header.biBitCount <= 8) {
    offset += (size_t{1} << header.biBitCount) * sizeof(RGBQUAD);
  }
  // Maskeler yalnız eski başlıkta ayrı durur.
  if (header.biCompression == BI_BITFIELDS &&
      header.biSize == sizeof(BITMAPINFOHEADER)) {
    offset += 3 * sizeof(DWORD);
  }
  if (offset >= dib.size()) return {};
  BITMAPFILEHEADER file{};
  file.bfType = 0x4D42;  // "BM"
  file.bfSize = static_cast<DWORD>(sizeof(file) + dib.size());
  file.bfOffBits = static_cast<DWORD>(sizeof(file) + offset);
  std::vector<uint8_t> out(sizeof(file) + dib.size());
  std::memcpy(out.data(), &file, sizeof(file));
  std::memcpy(out.data() + sizeof(file), dib.data(), dib.size());
  return out;
}

ClipboardResult ReadClipboardImage() {
  ClipboardResult result;
  const UINT png = ::RegisterClipboardFormatW(L"PNG");
  std::vector<char> data;
  {
    const OpenedClipboard clipboard;
    result.status = clipboard.status();
    if (result.status != ClipboardStatus::kOk) return result;
    result.png = ::IsClipboardFormatAvailable(png) != 0;
    if (::IsClipboardFormatAvailable(CF_UNICODETEXT) ||
        (!result.png && !::IsClipboardFormatAvailable(CF_DIB))) {
      result.status = ClipboardStatus::kEmpty;
      return result;
    }
    if (IsSensitive()) {
      result.sensitive = true;
      result.status = ClipboardStatus::kSensitive;
      return result;
    }
    const size_t max = result.png ? kMaxImageBytes : kMaxDibBytes;
    if (!ReadData(result.png ? png : CF_DIB, max + 1, &data)) {
      result.status = ClipboardStatus::kFailed;
      return result;
    }
    if (data.size() > max) {
      result.status = ClipboardStatus::kTooLarge;
      return result;
    }
  }
  if (result.png) {
    result.image.assign(data.begin(), data.end());
  } else {
    result.image = BmpFromDib(data);
  }
  if (result.image.empty()) result.status = ClipboardStatus::kFailed;
  return result;
}

ClipboardStatus WriteClipboardText(const std::string& text, bool sensitive) {
  const ULONGLONG start = ::GetTickCount64();
  const int size = static_cast<int>(text.size());
  const int length =
      ::MultiByteToWideChar(CP_UTF8, 0, text.data(), size, nullptr, 0);
  if (length <= 0) return ClipboardStatus::kFailed;
  std::wstring wide(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, text.data(), size, wide.data(), length);
  wide = ToClipboardLines(wide);

  const OpenedClipboard clipboard;
  if (clipboard.status() != ClipboardStatus::kOk) return clipboard.status();
  if (!::EmptyClipboard()) return ClipboardStatus::kFailed;
  // Eski sahip bekletmiş olabilir: kullanıcı "meşgul" iletisini gördükten sonra yazılmaz.
  if (::GetTickCount64() - start > kWriteLimitMs) return ClipboardStatus::kBusy;
  const DWORD own = 1;
  bool ok =
      PutData(::RegisterClipboardFormatW(kOwnFormat), &own, sizeof(own));
  if (sensitive) {
    const DWORD zero = 0;
    for (const wchar_t* name : {kExcludeFormat, kHistoryFormat, kCloudFormat}) {
      ok = ok &&
           PutData(::RegisterClipboardFormatW(name), &zero, sizeof(zero));
    }
  }
  ok = ok && PutData(CF_UNICODETEXT, wide.c_str(),
                     (wide.size() + 1) * sizeof(wchar_t));
  if (!ok) {
    ::EmptyClipboard();  // yarım ya da işaretsiz içerik kalmasın
    return ClipboardStatus::kFailed;
  }
  return ClipboardStatus::kOk;
}
