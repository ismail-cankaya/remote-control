#include "nv12_scale.h"

#include <algorithm>
#include <cstddef>
#include <cstring>
#include <vector>

namespace {
constexpr uint8_t kBlackY = 16;
constexpr uint8_t kNeutralUv = 128;

// Bir eksende hedef pikselin kaynaktaki iki komşusu ve ikincinin ağırlığı (0-256).
struct Tap {
  int a, b, weight;
};

std::vector<Tap> Taps(int src, int dst) {
  std::vector<Tap> out(dst);
  for (int i = 0; i < dst; ++i) {
    // Piksel merkezleri hizalı, 16 bit kesirli.
    int64_t at = ((2 * static_cast<int64_t>(i) + 1) * src * 65536) / (2 * dst) - 32768;
    at = std::clamp<int64_t>(at, 0, static_cast<int64_t>(src - 1) * 65536);
    const int a = static_cast<int>(at >> 16);
    out[i] = {a, std::min(a + 1, src - 1), static_cast<int>((at & 0xffff) >> 8)};
  }
  return out;
}

// Bir düzlemi ölçekler; |step| hedefte pikseller arası uzaklık (NV12 renginde 2).
void ScalePlane(const uint8_t* src, int stride, int src_w, int src_h,
                uint8_t* dst, int dst_stride, int step, int w, int h) {
  if (src_w == w && src_h == h) {
    for (int row = 0; row < h; ++row) {
      const uint8_t* s = src + static_cast<ptrdiff_t>(row) * stride;
      uint8_t* d = dst + static_cast<ptrdiff_t>(row) * dst_stride;
      if (step == 1) {
        std::memcpy(d, s, w);
      } else {
        for (int x = 0; x < w; ++x) d[x * step] = s[x];
      }
    }
    return;
  }
  const std::vector<Tap> xs = Taps(src_w, w);
  const std::vector<Tap> ys = Taps(src_h, h);
  for (int row = 0; row < h; ++row) {
    const Tap& ty = ys[row];
    const uint8_t* top = src + static_cast<ptrdiff_t>(ty.a) * stride;
    const uint8_t* bottom = src + static_cast<ptrdiff_t>(ty.b) * stride;
    uint8_t* d = dst + static_cast<ptrdiff_t>(row) * dst_stride;
    for (int x = 0; x < w; ++x) {
      const Tap& t = xs[x];
      const int upper = top[t.a] * (256 - t.weight) + top[t.b] * t.weight;
      const int lower = bottom[t.a] * (256 - t.weight) + bottom[t.b] * t.weight;
      d[x * step] = static_cast<uint8_t>(
          (upper * (256 - ty.weight) + lower * ty.weight + 32768) >> 16);
    }
  }
}
}  // namespace

void FillBlack(uint8_t* dst, int stride, int width, int height) {
  for (int row = 0; row < height * 3 / 2; ++row) {
    std::memset(dst + static_cast<ptrdiff_t>(row) * stride,
                row < height ? kBlackY : kNeutralUv, width);
  }
}

void ScaleI420ToNv12(const uint8_t* y, int stride_y, const uint8_t* u,
                     int stride_u, const uint8_t* v, int stride_v, int width,
                     int height, uint8_t* dst, int dst_w, int dst_h) {
  // Sığan en büyük alan; renk düzlemi yarım çözünürlüklü olduğundan çift sayılar.
  int w = dst_w;
  int h = static_cast<int>(static_cast<int64_t>(dst_w) * height / width);
  if (h > dst_h) {
    h = dst_h;
    w = static_cast<int>(static_cast<int64_t>(dst_h) * width / height);
  }
  w = std::clamp((w + 1) & ~1, 2, dst_w);
  h = std::clamp((h + 1) & ~1, 2, dst_h);
  const int left = ((dst_w - w) / 2) & ~1;
  const int top = ((dst_h - h) / 2) & ~1;
  if (w != dst_w || h != dst_h) FillBlack(dst, dst_w, dst_w, dst_h);
  ScalePlane(y, stride_y, width, height,
             dst + static_cast<ptrdiff_t>(top) * dst_w + left, dst_w, 1, w, h);
  uint8_t* uv = dst + static_cast<ptrdiff_t>(dst_w) * dst_h +
                static_cast<ptrdiff_t>(top / 2) * dst_w + left;
  const int cw = (width + 1) / 2;
  const int ch = (height + 1) / 2;
  ScalePlane(u, stride_u, cw, ch, uv, dst_w, 2, w / 2, h / 2);
  ScalePlane(v, stride_v, cw, ch, uv + 1, dst_w, 2, w / 2, h / 2);
}
