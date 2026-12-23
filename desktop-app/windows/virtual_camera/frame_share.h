#ifndef VIRTUAL_CAMERA_FRAME_SHARE_H_
#define VIRTUAL_CAMERA_FRAME_SHARE_H_

#include <windows.h>

#include <atomic>
#include <cstdint>
#include <string>

// Uygulamadan sanal kameraya kare aktarımı (ADR-0061). Kaynak Windows'un kamera hizmetinde
// (LocalService) çalışır; uygulama `Global\` nesne açamadığından alanı kaynak yaratır, uygulama
// adıyla bulur. Alana yalnız hizmet hesapları ve o kullanıcı erişir. Kaynak alandaki hiçbir
// değere güvenmez: boyut ve sıra her okumada denetlenir.

inline constexpr int kMaxFrameWidth = 1920;
inline constexpr int kMaxFrameHeight = 1080;
inline constexpr size_t kMaxFrameBytes =
    static_cast<size_t>(kMaxFrameWidth) * kMaxFrameHeight * 3 / 2;
inline constexpr int kFrameSlots = 3;

// Bu süreden eski kare gösterilmez: donuk görüntü yerine siyah.
inline constexpr uint64_t kFrameStaleMs = 2000;
// Kaynak bu süre kare istemezse uygulama alanı bırakıp yeniden arar.
inline constexpr uint64_t kReaderGoneMs = 3000;

struct FrameSlot {
  // Tek: yazılıyor. Okuyan, kopyanın önünde ve arkasında aynı çift değeri görmelidir.
  std::atomic<uint32_t> version;
  uint32_t width;
  uint32_t height;
  uint32_t reserved;
  std::atomic<uint64_t> tick;
  uint8_t data[kMaxFrameBytes];  // NV12, satır aralığı = width
};

struct FrameShare {
  // Kaynağın istediği boyut ve son istek anı (GetTickCount64).
  std::atomic<uint32_t> want_width;
  std::atomic<uint32_t> want_height;
  std::atomic<uint64_t> reader_tick;
  std::atomic<uint32_t> latest;  // son bitmiş kare; kFrameSlots: yok
  uint32_t reserved;
  FrameSlot slots[kFrameSlots];
};
static_assert(std::atomic<uint32_t>::is_always_lock_free &&
              std::atomic<uint64_t>::is_always_lock_free);

// `Global\RemoteControlCamera-<guid>`; testlerde `Local\`. Başka adlar açılmaz.
bool ValidShareName(const std::wstring& name);

// Kaynak tarafı.
class FrameReader {
 public:
  ~FrameReader() { Close(); }
  // Alanı yaratır ya da var olanı açar; |user_sid| yazabilir.
  HRESULT Open(const std::wstring& name, const std::wstring& user_sid);
  void Close();

  // İstenen boyutu ve "buradayım" damgasını yazar.
  void Want(int width, int height);

  // Son kare |width|×|height| ve tazeyse |dst|'e kopyalar; değilse false.
  bool Read(int width, int height, uint8_t* dst, int dst_stride);

  // Yeni kare olayı; açılmadıysa null.
  HANDLE frame_event() const { return event_; }

 private:
  HANDLE mapping_ = nullptr;
  HANDLE event_ = nullptr;
  FrameShare* share_ = nullptr;
};

// Uygulama tarafı.
class FrameWriter {
 public:
  explicit FrameWriter(std::wstring name) : name_(std::move(name)) {}
  ~FrameWriter() { Close(); }

  // I420 kareyi, kaynak bekliyorsa istediği boyutta NV12 olarak yazar. Kaynak yoksa ara sıra
  // arar; hemen döner.
  bool Write(const uint8_t* y, int stride_y, const uint8_t* u, int stride_u,
             const uint8_t* v, int stride_v, int width, int height);
  void Close();

 private:
  bool Connect(uint64_t now);

  std::wstring name_;
  HANDLE mapping_ = nullptr;
  HANDLE event_ = nullptr;
  FrameShare* share_ = nullptr;
  uint64_t next_try_ = 0;
  uint64_t connected_at_ = 0;
};

#endif  // VIRTUAL_CAMERA_FRAME_SHARE_H_
