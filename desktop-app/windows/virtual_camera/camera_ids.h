#ifndef VIRTUAL_CAMERA_CAMERA_IDS_H_
#define VIRTUAL_CAMERA_CAMERA_IDS_H_

#include <guiddef.h>

// Sanal kameranın COM kaynağı (rc_camera.dll). Aynı kimlik installer/remote-control.iss
// dosyasında HKLM'ye yazılır.
inline constexpr GUID kCameraClsid = {
    0x5f0d7c1e, 0x2b64, 0x4c0a, {0x9c, 0x3e, 0x71, 0x8a, 0xd4, 0x26, 0xb9, 0x53}};
inline constexpr wchar_t kCameraClsidText[] =
    L"{5F0D7C1E-2B64-4C0A-9C3E-718AD426B953}";

// Uygulamanın IMFVirtualCamera'ya koyduğu, Windows'un kaynağa ilettiği öznitelikler: kare
// alanının adı ve onu yazabilecek kullanıcı (SID).
inline constexpr GUID kFrameNameAttribute = {
    0x0b6b7f52, 0x8f0e, 0x4a37, {0xa1, 0x5b, 0x3d, 0x0c, 0x5e, 0x92, 0x77, 0x10}};
inline constexpr GUID kFrameUserAttribute = {
    0x0b6b7f53, 0x8f0e, 0x4a37, {0xa1, 0x5b, 0x3d, 0x0c, 0x5e, 0x92, 0x77, 0x10}};

#endif  // VIRTUAL_CAMERA_CAMERA_IDS_H_
