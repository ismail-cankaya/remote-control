#include "frame_share.h"

#include <sddl.h>

#include <cstring>

#include "nv12_scale.h"

namespace {
constexpr wchar_t kNameStem[] = L"RemoteControlCamera-";
constexpr uint64_t kConnectEveryMs = 250;

std::wstring EventName(const std::wstring& name) { return name + L"-frame"; }

bool ValidSize(uint32_t w, uint32_t h) {
  return w >= 2 && h >= 2 && w <= kMaxFrameWidth && h <= kMaxFrameHeight &&
         w % 2 == 0 && h % 2 == 0;
}
}  // namespace

bool ValidShareName(const std::wstring& name) {
  size_t at = 0;
  if (name.rfind(L"Global\\", 0) == 0) {
    at = 7;
  } else if (name.rfind(L"Local\\", 0) == 0) {
    at = 6;
  } else {
    return false;
  }
  const size_t stem = std::size(kNameStem) - 1;
  if (name.compare(at, stem, kNameStem) != 0) return false;
  const std::wstring id = name.substr(at + stem);
  if (id.size() < 32 || id.size() > 40) return false;
  return id.find_first_not_of(L"0123456789abcdefABCDEF-{}") ==
         std::wstring::npos;
}

HRESULT FrameReader::Open(const std::wstring& name,
                          const std::wstring& user_sid) {
  Close();
  if (!ValidShareName(name)) return E_INVALIDARG;
  // SID, izin metnine girmeden önce çözülüp yeniden yazılır.
  PSID sid = nullptr;
  if (!::ConvertStringSidToSidW(user_sid.c_str(), &sid)) return E_INVALIDARG;
  LPWSTR sid_text = nullptr;
  const BOOL converted = ::ConvertSidToStringSidW(sid, &sid_text);
  ::LocalFree(sid);
  if (!converted) return E_INVALIDARG;
  // Hizmetler tam, kullanıcı yalnız okuma-yazma (0x6) ve bekleme/olay verme (0x100002).
  // Orta düzey etiketi: hizmetin yüksek düzeyi uygulamanın yazmasını engellemesin.
  const std::wstring sddl =
      L"D:P(A;;GA;;;SY)(A;;GA;;;LS)(A;;0x100006;;;" + std::wstring(sid_text) +
      L")S:(ML;;NW;;;ME)";
  ::LocalFree(sid_text);
  PSECURITY_DESCRIPTOR sd = nullptr;
  if (!::ConvertStringSecurityDescriptorToSecurityDescriptorW(
          sddl.c_str(), SDDL_REVISION_1, &sd, nullptr)) {
    return HRESULT_FROM_WIN32(::GetLastError());
  }
  SECURITY_ATTRIBUTES sa = {sizeof(sa), sd, FALSE};
  mapping_ = ::CreateFileMappingW(INVALID_HANDLE_VALUE, &sa, PAGE_READWRITE, 0,
                                  sizeof(FrameShare), name.c_str());
  DWORD error = ::GetLastError();
  const bool created = mapping_ != nullptr && error != ERROR_ALREADY_EXISTS;
  if (mapping_ != nullptr) {
    event_ = ::CreateEventW(&sa, FALSE, FALSE, EventName(name).c_str());
    if (event_ == nullptr) error = ::GetLastError();
  }
  ::LocalFree(sd);
  if (mapping_ != nullptr && event_ != nullptr) {
    share_ = static_cast<FrameShare*>(::MapViewOfFile(
        mapping_, FILE_MAP_READ | FILE_MAP_WRITE, 0, 0, sizeof(FrameShare)));
    if (share_ == nullptr) error = ::GetLastError();
  }
  if (share_ == nullptr) {
    Close();
    return HRESULT_FROM_WIN32(error);
  }
  if (created) share_->latest.store(kFrameSlots);
  return S_OK;
}

void FrameReader::Close() {
  if (share_ != nullptr) {
    share_->reader_tick.store(0);
    ::UnmapViewOfFile(share_);
  }
  if (event_ != nullptr) ::CloseHandle(event_);
  if (mapping_ != nullptr) ::CloseHandle(mapping_);
  share_ = nullptr;
  event_ = nullptr;
  mapping_ = nullptr;
}

void FrameReader::Want(int width, int height) {
  if (share_ == nullptr) return;
  share_->want_width.store(static_cast<uint32_t>(width));
  share_->want_height.store(static_cast<uint32_t>(height));
  share_->reader_tick.store(::GetTickCount64());
}

bool FrameReader::Read(int width, int height, uint8_t* dst, int dst_stride) {
  if (share_ == nullptr) return false;
  for (int attempt = 0; attempt < 3; ++attempt) {
    const uint32_t i = share_->latest.load(std::memory_order_acquire);
    if (i >= kFrameSlots) return false;
    const FrameSlot& s = share_->slots[i];
    const uint32_t before = s.version.load(std::memory_order_acquire);
    if (before % 2 != 0) continue;
    const uint64_t tick = s.tick.load();
    const uint64_t now = ::GetTickCount64();
    if (now > tick + kFrameStaleMs) return false;
    if (s.width != static_cast<uint32_t>(width) ||
        s.height != static_cast<uint32_t>(height)) {
      return false;
    }
    // Boyut |width|/|height| parametrelerinden: alandaki değer değişse de taşmaz.
    for (int row = 0; row < height * 3 / 2; ++row) {
      std::memcpy(dst + static_cast<ptrdiff_t>(row) * dst_stride,
                  s.data + static_cast<size_t>(row) * width, width);
    }
    std::atomic_thread_fence(std::memory_order_acquire);
    if (s.version.load(std::memory_order_relaxed) == before) return true;
  }
  return false;
}

bool FrameWriter::Connect(uint64_t now) {
  if (now < next_try_) return false;
  next_try_ = now + kConnectEveryMs;
  mapping_ = ::OpenFileMappingW(FILE_MAP_READ | FILE_MAP_WRITE, FALSE,
                                name_.c_str());
  if (mapping_ == nullptr) return false;
  event_ = ::OpenEventW(EVENT_MODIFY_STATE, FALSE, EventName(name_).c_str());
  share_ = static_cast<FrameShare*>(::MapViewOfFile(
      mapping_, FILE_MAP_READ | FILE_MAP_WRITE, 0, 0, sizeof(FrameShare)));
  if (event_ == nullptr || share_ == nullptr) {
    Close();
    return false;
  }
  connected_at_ = now;
  return true;
}

void FrameWriter::Close() {
  if (share_ != nullptr) ::UnmapViewOfFile(share_);
  if (event_ != nullptr) ::CloseHandle(event_);
  if (mapping_ != nullptr) ::CloseHandle(mapping_);
  share_ = nullptr;
  event_ = nullptr;
  mapping_ = nullptr;
}

bool FrameWriter::Write(const uint8_t* y, int stride_y, const uint8_t* u,
                        int stride_u, const uint8_t* v, int stride_v,
                        int width, int height) {
  const uint64_t now = ::GetTickCount64();
  if (share_ == nullptr && !Connect(now)) return false;
  const uint64_t seen = share_->reader_tick.load();
  if (now > seen + kReaderGoneMs && now > connected_at_ + kReaderGoneMs) {
    // Kaynak kapandı; yenisi başka bir alan açmış olabilir.
    Close();
    return false;
  }
  const uint32_t w = share_->want_width.load();
  const uint32_t h = share_->want_height.load();
  if (!ValidSize(w, h) || width < 2 || height < 2) return false;
  const uint32_t latest = share_->latest.load();
  const uint32_t next = latest >= kFrameSlots ? 0 : (latest + 1) % kFrameSlots;
  FrameSlot& s = share_->slots[next];
  // Yarım kalmış bir yazma sürümü tek bırakmış olabilir.
  const uint32_t version = s.version.load() | 1u;
  s.version.store(version);
  std::atomic_thread_fence(std::memory_order_release);
  s.width = w;
  s.height = h;
  ScaleI420ToNv12(y, stride_y, u, stride_u, v, stride_v, width, height, s.data,
                  static_cast<int>(w), static_cast<int>(h));
  s.tick.store(now);
  s.version.store(version + 1, std::memory_order_release);
  share_->latest.store(next, std::memory_order_release);
  ::SetEvent(event_);
  return true;
}
