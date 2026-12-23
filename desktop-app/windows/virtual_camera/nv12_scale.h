#ifndef VIRTUAL_CAMERA_NV12_SCALE_H_
#define VIRTUAL_CAMERA_NV12_SCALE_H_

#include <cstdint>

// I420 kareyi oranını bozmadan |dst_w|×|dst_h| NV12'ye sığdırır (satır aralığı = dst_w); kalan
// yer siyahtır. Hedef boyutları çift olmalı.
void ScaleI420ToNv12(const uint8_t* y, int stride_y, const uint8_t* u,
                     int stride_u, const uint8_t* v, int stride_v, int width,
                     int height, uint8_t* dst, int dst_w, int dst_h);

// NV12 siyahı.
void FillBlack(uint8_t* dst, int stride, int width, int height);

#endif  // VIRTUAL_CAMERA_NV12_SCALE_H_
