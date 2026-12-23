// Sanal kameranın testleri: ölçekleme, kare aktarımı ve rc_camera.dll'in Media Foundation
// üzerinden okunması. DLL'i Windows'a kaydetmez, kamera eklemez.
#include <windows.h>

#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfreadwrite.h>
#include <sddl.h>
#include <wrl/client.h>

#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <thread>
#include <vector>

#include "../camera_ids.h"
#include "../frame_share.h"
#include "../nv12_scale.h"

using Microsoft::WRL::ComPtr;

namespace {
int failures = 0;
void Check(bool ok, const char* what) {
  if (!ok) {
    ++failures;
    std::printf("HATA: %s\n", what);
  }
}
void CheckHr(HRESULT hr, const char* what) {
  if (FAILED(hr)) {
    ++failures;
    std::printf("HATA: %s (0x%08lx)\n", what, static_cast<unsigned long>(hr));
  }
}
bool Near(int a, int b) { return std::abs(a - b) <= 2; }

// Tek renkli I420 kare.
struct Frame {
  int w, h;
  std::vector<uint8_t> y, u, v;
  Frame(int width, int height, uint8_t cy, uint8_t cu, uint8_t cv)
      : w(width),
        h(height),
        y(static_cast<size_t>(width) * height, cy),
        u(static_cast<size_t>((width + 1) / 2) * ((height + 1) / 2), cu),
        v(u.size(), cv) {}
  bool Send(FrameWriter& to) const {
    return to.Write(y.data(), w, u.data(), (w + 1) / 2, v.data(), (w + 1) / 2,
                    w, h);
  }
};

std::wstring ShareName(const wchar_t* scope = L"Local\\") {
  GUID id;
  ::CoCreateGuid(&id);
  wchar_t text[40];
  ::StringFromGUID2(id, text, 40);
  return std::wstring(scope) + L"RemoteControlCamera-" + text;
}

std::wstring UserSid() {
  HANDLE token = nullptr;
  ::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token);
  BYTE raw[256];
  DWORD n = 0;
  ::GetTokenInformation(token, TokenUser, raw, sizeof(raw), &n);
  ::CloseHandle(token);
  LPWSTR text = nullptr;
  ::ConvertSidToStringSidW(reinterpret_cast<TOKEN_USER*>(raw)->User.Sid, &text);
  const std::wstring out = text;
  ::LocalFree(text);
  return out;
}

void ScaleTests() {
  // Aynı boyut: düzlemler aynen, renkler U,V sırasıyla.
  Frame f(8, 4, 100, 60, 200);
  f.y[9] = 33;
  std::vector<uint8_t> out(8 * 4 * 3 / 2, 0);
  ScaleI420ToNv12(f.y.data(), 8, f.u.data(), 4, f.v.data(), 4, 8, 4, out.data(), 8, 4);
  Check(out[9] == 33 && out[0] == 100, "aynı boyutta Y aynen");
  Check(out[32] == 60 && out[33] == 200, "renk sırası U, V");

  // Dik görüntü (telefon dik): ortada, iki yanı siyah.
  Frame tall(720, 1280, 180, 90, 160);
  std::vector<uint8_t> hd(1280 * 720 * 3 / 2, 0);
  ScaleI420ToNv12(tall.y.data(), 720, tall.u.data(), 360, tall.v.data(), 360, 720,
                  1280, hd.data(), 1280, 720);
  const uint8_t* mid = hd.data() + 360 * 1280;
  Check(mid[0] == 16 && mid[1279] == 16, "yanlar siyah");
  Check(Near(mid[640], 180), "ortada görüntü");
  // 405 piksel → 406: soldan 436.
  Check(mid[430] == 16 && Near(mid[440], 180) && Near(mid[838], 180) && mid[846] == 16,
        "genişlik oranı korunur");
  const uint8_t* uv = hd.data() + 1280 * 720 + 180 * 1280;
  Check(uv[0] == 128 && Near(uv[640], 90) && Near(uv[641], 160), "renk de ortada");

  // Tek sayılı kaynak ve büyütme: bellek dışına taşmaz.
  Frame odd(639, 359, 50, 128, 128);
  std::vector<uint8_t> full(1920 * 1080 * 3 / 2 + 64, 0xEE);
  ScaleI420ToNv12(odd.y.data(), 639, odd.u.data(), 320, odd.v.data(), 320, 639, 359,
                  full.data(), 1920, 1080);
  Check(Near(full[540 * 1920 + 960], 50), "büyütülür");
  Check(full[1920 * 1080 * 3 / 2] == 0xEE, "hedefin sonu aşılmaz");
}

void ShareTests() {
  Check(ValidShareName(ShareName()) && ValidShareName(ShareName(L"Global\\")),
        "geçerli adlar");
  Check(!ValidShareName(L"Global\\Baska-0123456789abcdef0123456789abcdef") &&
            !ValidShareName(L"RemoteControlCamera-0123456789abcdef0123456789abcdef") &&
            !ValidShareName(L"Local\\RemoteControlCamera-x\\y") && !ValidShareName(L""),
        "başka adlar açılmaz");

  const std::wstring name = ShareName();
  FrameWriter writer(name);
  const Frame gray(1280, 720, 120, 128, 128);
  Check(!gray.Send(writer), "kaynak yokken yazılmaz");
  FrameReader reader;
  Check(reader.Open(name, L"S-1-bozuk") == E_INVALIDARG, "bozuk SID reddedilir");
  Check(reader.Open(name, L"S-1-1-0)(A;;GA;;;WD") == E_INVALIDARG, "izin metnine ekleme yok");
  CheckHr(reader.Open(name, UserSid()), "alan açılır");
  std::vector<uint8_t> out(1280 * 720 * 3 / 2);
  Check(!reader.Read(1280, 720, out.data(), 1280), "kare yokken okunmaz");
  reader.Want(1280, 720);
  ::Sleep(300);  // yeniden arama aralığı
  Check(gray.Send(writer), "kaynak açılınca yazılır");
  Check(::WaitForSingleObject(reader.frame_event(), 0) == WAIT_OBJECT_0, "kare haberi");
  Check(reader.Read(1280, 720, out.data(), 1280) && out[5] == 120, "kare okunur");
  Check(!reader.Read(1920, 1080, out.data(), 1920), "başka boyut okunmaz");
  ::Sleep(static_cast<DWORD>(kFrameStaleMs) + 100);
  Check(!reader.Read(1280, 720, out.data(), 1280), "bayat kare gösterilmez");

  // Uygulamanın yazdığı değerler bozuk olsa da taşma olmaz.
  HANDLE map = ::OpenFileMappingW(FILE_MAP_READ | FILE_MAP_WRITE, FALSE, name.c_str());
  auto* raw = static_cast<FrameShare*>(
      ::MapViewOfFile(map, FILE_MAP_READ | FILE_MAP_WRITE, 0, 0, sizeof(FrameShare)));
  raw->latest.store(77);
  Check(!reader.Read(1280, 720, out.data(), 1280), "geçersiz sıra");
  raw->latest.store(0);
  raw->slots[0].version.store(3);
  raw->slots[0].tick.store(::GetTickCount64());
  Check(!reader.Read(1280, 720, out.data(), 1280), "yazılmakta olan kare");
  raw->want_width.store(50000);
  Check(!gray.Send(writer), "geçersiz istek boyutu");
  raw->want_width.store(1280);
  raw->latest.store(kFrameSlots);
  Check(gray.Send(writer) && reader.Read(1280, 720, out.data(), 1280),
        "yarım kalmış yazmadan sonra düzelir");

  // Aynı anda yazma ve okuma: her okunan kare tek renktir.
  std::atomic<bool> stop{false};
  std::thread producer([&] {
    for (int i = 0; !stop; ++i) {
      Frame(1280, 720, static_cast<uint8_t>(20 + i % 200), 128, 128).Send(writer);
    }
  });
  int good = 0;
  bool torn = false;
  const uint64_t until = ::GetTickCount64() + 1500;
  while (::GetTickCount64() < until) {
    reader.Want(1280, 720);
    if (!reader.Read(1280, 720, out.data(), 1280)) continue;
    ++good;
    for (int i = 0; i < 1280 * 720; i += 997) torn = torn || out[i] != out[0];
  }
  stop = true;
  producer.join();
  Check(good > 20, "eşzamanlı okuma");
  Check(!torn, "yarım kare görünmez");
  ::UnmapViewOfFile(raw);
  ::CloseHandle(map);

  // Kaynak kapanınca yazan alanı bırakır, yeni kaynağa bağlanır.
  reader.Close();
  ::Sleep(static_cast<DWORD>(kReaderGoneMs) + 200);
  gray.Send(writer);
  FrameReader again;
  CheckHr(again.Open(name, UserSid()), "yeniden açılır");
  again.Want(1920, 1080);
  ::Sleep(300);
  std::vector<uint8_t> big(1920 * 1080 * 3 / 2);
  Check(gray.Send(writer) && again.Read(1920, 1080, big.data(), 1920) &&
            Near(big[1920 * 540 + 960], 120),
        "yeni boyutta sürer");
}

using GetClassObject = HRESULT(__stdcall*)(REFCLSID, REFIID, void**);
using CanUnload = HRESULT(__stdcall*)();

HRESULT NextFrame(IMFSourceReader* reader, std::vector<uint8_t>* out) {
  for (int i = 0; i < 10; ++i) {
    DWORD flags = 0;
    ComPtr<IMFSample> sample;
    const HRESULT hr = reader->ReadSample(
        static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 0, nullptr,
        &flags, nullptr, &sample);
    if (FAILED(hr)) return hr;
    if (sample == nullptr) continue;
    ComPtr<IMFMediaBuffer> buffer;
    sample->ConvertToContiguousBuffer(&buffer);
    BYTE* data = nullptr;
    DWORD length = 0;
    buffer->Lock(&data, nullptr, &length);
    out->assign(data, data + length);
    buffer->Unlock();
    return S_OK;
  }
  return E_FAIL;
}

void SourceTests(const std::wstring& dll) {
  HMODULE module = ::LoadLibraryW(dll.c_str());
  Check(module != nullptr, "rc_camera.dll yüklenir");
  if (module == nullptr) return;
  const auto get = reinterpret_cast<GetClassObject>(
      reinterpret_cast<void*>(::GetProcAddress(module, "DllGetClassObject")));
  const auto can = reinterpret_cast<CanUnload>(
      reinterpret_cast<void*>(::GetProcAddress(module, "DllCanUnloadNow")));
  const std::wstring name = ShareName();
  {
    ComPtr<IClassFactory> factory;
    Check(get(CLSID_NULL, IID_PPV_ARGS(&factory)) == CLASS_E_CLASSNOTAVAILABLE,
          "başka sınıf verilmez");
    CheckHr(get(kCameraClsid, IID_PPV_ARGS(&factory)), "sınıf fabrikası");
    ComPtr<IMFActivate> activate;
    CheckHr(factory->CreateInstance(nullptr, IID_PPV_ARGS(&activate)), "etkinleştirici");
    ComPtr<IMFAttributes> as_attributes;
    CheckHr(activate.As(&as_attributes), "IMFAttributes verir");
    activate->SetString(kFrameNameAttribute, name.c_str());
    activate->SetString(kFrameUserAttribute, UserSid().c_str());
    ComPtr<IMFMediaSource> source;
    CheckHr(activate->ActivateObject(IID_PPV_ARGS(&source)), "kaynak");
    if (source == nullptr) return;

    // Kamera hizmetinin istediği arayüz ve öznitelikler.
    ComPtr<IMFMediaSourceEx> ex;
    ComPtr<IMFGetService> service;
    ComPtr<IMFSampleAllocatorControl> allocator;
    ComPtr<IUnknown> ks;
    const IID ks_control = {0x28F54685, 0x06FD, 0x11D2,
                            {0xB2, 0x7A, 0x00, 0xA0, 0xC9, 0x22, 0x31, 0x96}};
    CheckHr(source.As(&ex), "IMFMediaSourceEx");
    CheckHr(source.As(&service), "IMFGetService");
    CheckHr(source.As(&allocator), "IMFSampleAllocatorControl");
    CheckHr(source->QueryInterface(ks_control, &ks), "IKsControl");
    ComPtr<IMFAttributes> a1, a2, sa;
    ex->GetSourceAttributes(&a1);
    ex->GetSourceAttributes(&a2);
    Check(a1 != nullptr && a1 == a2, "öznitelikler kopya değil");
    CheckHr(ex->GetStreamAttributes(0, &sa), "akış öznitelikleri");
    Check(FAILED(ex->GetStreamAttributes(1, sa.ReleaseAndGetAddressOf())), "tek akış var");

    ComPtr<IMFSourceReader> reader;
    CheckHr(::MFCreateSourceReaderFromMediaSource(source.Get(), nullptr, &reader),
            "kaynak okuyucu");
    if (reader == nullptr) return;
    // Akış, kamera hizmetindeki gibi seçilmeden gelir.
    CheckHr(reader->SetStreamSelection(
                static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), TRUE),
            "akış seçilir");
    std::vector<uint8_t> got;
    CheckHr(NextFrame(reader.Get(), &got), "karesiz örnek");
    Check(got.size() == 1280 * 720 * 3 / 2 && got[0] == 16 && got.back() == 128,
          "görüntü yokken siyah");

    FrameWriter writer(name);
    std::atomic<bool> stop{false};
    std::thread producer([&] {
      const Frame f(1920, 1080, 150, 100, 140);
      while (!stop) {
        f.Send(writer);
        ::Sleep(33);
      }
    });
    bool seen = false;
    for (int i = 0; i < 60 && !seen; ++i) {
      if (FAILED(NextFrame(reader.Get(), &got))) break;
      seen = Near(got[1280 * 360 + 640], 150) && Near(got[1280 * 720 + 640], 100);
    }
    Check(seen, "yazılan kare kameradan okunur");
    const uint64_t began = ::GetTickCount64();
    for (int i = 0; i < 30; ++i) NextFrame(reader.Get(), &got);
    const uint64_t took = ::GetTickCount64() - began;
    std::printf("30 kare: %llu ms\n", took);
    Check(took > 700 && took < 2000, "kare hızı gelen görüntüye uyar");

    // 1080p'ye geçiş.
    ComPtr<IMFMediaType> type;
    CheckHr(reader->GetNativeMediaType(
                static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), 1, &type),
            "ikinci tür");
    CheckHr(reader->SetCurrentMediaType(
                static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), nullptr, type.Get()),
            "1080p seçilir");
    seen = false;
    for (int i = 0; i < 60 && !seen; ++i) {
      if (FAILED(NextFrame(reader.Get(), &got))) break;
      seen = got.size() == 1920 * 1080 * 3 / 2 && Near(got[1920 * 540 + 960], 150);
    }
    Check(seen, "1080p kare gelir");
    stop = true;
    producer.join();
    // Durdurup yeniden başlatma.
    reader->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), FALSE);
    reader->SetStreamSelection(static_cast<DWORD>(MF_SOURCE_READER_FIRST_VIDEO_STREAM), TRUE);
    CheckHr(NextFrame(reader.Get(), &got), "yeniden seçilince sürer");
    CheckHr(NextFrame(reader.Get(), &got), "sürmeyi sürdürür");
    reader = nullptr;
    source->Shutdown();
    ComPtr<IMFPresentationDescriptor> pd;
    Check(source->CreatePresentationDescriptor(&pd) == MF_E_SHUTDOWN, "kapandıktan sonra");
    activate->ShutdownObject();
  }
  Check(can() == S_OK, "nesne kalmaz");
  ::FreeLibrary(module);
}
}  // namespace

int wmain() {
  ::SetConsoleOutputCP(CP_UTF8);
  ::CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  ::MFStartup(MF_VERSION);
  ScaleTests();
  ShareTests();
  wchar_t path[MAX_PATH];
  ::GetModuleFileNameW(nullptr, path, MAX_PATH);
  std::wstring dll = path;
  dll = dll.substr(0, dll.find_last_of(L'\\') + 1) + L"rc_camera.dll";
  SourceTests(dll);
  ::MFShutdown();
  ::CoUninitialize();
  std::printf(failures == 0 ? "tamam\n" : "%d hata\n", failures);
  return failures == 0 ? 0 : 1;
}
