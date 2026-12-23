#include "virtual_camera.h"

// mfvirtualcamera.h yalnız Windows 11 hedefinde tanımlar; işlev çalışırken aranır.
#include <mfapi.h>
#include <mfidl.h>
#include <mfvirtualcamera.h>
#include <sddl.h>
#include <wrl/client.h>

#include <thread>
#include <vector>

#include "../virtual_camera/camera_ids.h"
#include "../virtual_camera/frame_share.h"
#include "flutter_webrtc.h"
#include "flutter_webrtc/flutter_web_r_t_c_plugin.h"

using Microsoft::WRL::ComPtr;

namespace {
// Windows adın sonuna kendi ekini koyar ("Windows Virtual Camera").
constexpr wchar_t kCameraName[] = L"Remote Control Kamera";
constexpr DWORD kFirstBuild = 22000;
// Kapanışta arayüz en çok bu kadar bekler; kamera arkada kalkmayı sürdürür.
constexpr DWORD kCloseWaitMs = 1000;

using CreateVirtualCamera = decltype(&::MFCreateVirtualCamera);

// Windows 10'da işlev yoktur: bağlanırken değil çalışırken aranır, uygulama orada da açılır.
CreateVirtualCamera FindCreate() {
  static const HMODULE module = ::LoadLibraryExW(
      L"mfsensorgroup.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (module == nullptr) return nullptr;
  return reinterpret_cast<CreateVirtualCamera>(reinterpret_cast<void*>(
      ::GetProcAddress(module, "MFCreateVirtualCamera")));
}

DWORD WindowsBuild() {
  // GetVersionEx uyumluluk değerini döndürür; ntdll gerçeği verir.
  using RtlGetVersion = LONG(WINAPI*)(OSVERSIONINFOW*);
  const HMODULE ntdll = ::GetModuleHandleW(L"ntdll.dll");
  const auto get = ntdll == nullptr
                       ? nullptr
                       : reinterpret_cast<RtlGetVersion>(reinterpret_cast<void*>(
                             ::GetProcAddress(ntdll, "RtlGetVersion")));
  OSVERSIONINFOW info = {sizeof(info)};
  return get != nullptr && get(&info) == 0 ? info.dwBuildNumber : 0;
}

std::wstring CurrentUserSid() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) return {};
  DWORD size = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &size);
  std::vector<BYTE> raw(size);
  std::wstring out;
  LPWSTR text = nullptr;
  if (size > 0 &&
      ::GetTokenInformation(token, TokenUser, raw.data(), size, &size) &&
      ::ConvertSidToStringSidW(
          reinterpret_cast<const TOKEN_USER*>(raw.data())->User.Sid, &text)) {
    out = text;
    ::LocalFree(text);
  }
  ::CloseHandle(token);
  return out;
}

std::wstring NewShareName() {
  GUID id;
  wchar_t text[40];
  if (FAILED(::CoCreateGuid(&id)) || ::StringFromGUID2(id, text, 40) == 0) {
    return {};
  }
  return std::wstring(L"Global\\RemoteControlCamera-") + text;
}
}  // namespace

// Çözülen kareleri kameraya yazar. OnFrame çözücünün iş parçacığındadır; RemoveRenderer süren
// çağrının bitmesini bekler.
class VirtualCamera::Sink
    : public libwebrtc::RTCVideoRenderer<
          libwebrtc::scoped_refptr<libwebrtc::RTCVideoFrame>> {
 public:
  Sink(libwebrtc::scoped_refptr<libwebrtc::RTCMediaTrack> track,
       const std::wstring& share_name)
      : track_(track), writer_(share_name) {
    video()->AddRenderer(this);
  }
  ~Sink() override { video()->RemoveRenderer(this); }

  void OnFrame(
      libwebrtc::scoped_refptr<libwebrtc::RTCVideoFrame> frame) override {
    writer_.Write(frame->DataY(), frame->StrideY(), frame->DataU(),
                  frame->StrideU(), frame->DataV(), frame->StrideV(),
                  frame->width(), frame->height());
  }

 private:
  libwebrtc::RTCVideoTrack* video() const {
    return static_cast<libwebrtc::RTCVideoTrack*>(track_.get());
  }
  libwebrtc::scoped_refptr<libwebrtc::RTCMediaTrack> track_;
  FrameWriter writer_;
};

VirtualCamera::VirtualCamera() = default;

VirtualCamera::~VirtualCamera() {
  sink_ = nullptr;
  if (job_ == nullptr) return;
  ::SetEvent(job_->stop);
  ::WaitForSingleObject(job_->done, kCloseWaitMs);
}

VirtualCamera::Job::~Job() {
  if (stop != nullptr) ::CloseHandle(stop);
  if (done != nullptr) ::CloseHandle(done);
}

bool VirtualCamera::Supported() {
  return WindowsBuild() >= kFirstBuild && FindCreate() != nullptr;
}

bool VirtualCamera::Installed() {
  const std::wstring key = std::wstring(L"Software\\Classes\\CLSID\\") +
                           kCameraClsidText + L"\\InprocServer32";
  wchar_t path[MAX_PATH] = {};
  DWORD size = sizeof(path);
  // Yalnız HKLM: kamera hizmeti kullanıcı kaydını görmez.
  if (::RegGetValueW(HKEY_LOCAL_MACHINE, key.c_str(), nullptr, RRF_RT_REG_SZ,
                     nullptr, path, &size) != ERROR_SUCCESS) {
    return false;
  }
  return ::GetFileAttributesW(path) != INVALID_FILE_ATTRIBUTES;
}

bool VirtualCamera::Start(const std::string& track_id, HWND window,
                          UINT message) {
  auto* webrtc = FlutterWebRTCPluginSharedInstance();
  if (webrtc == nullptr) return false;
  const auto track = webrtc->MediaTrackForId(track_id);
  if (track == nullptr || track->kind().std_string() != "video") return false;
  auto job = std::make_shared<Job>();
  job->share_name = NewShareName();
  job->stop = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  job->done = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (job->share_name.empty() || job->stop == nullptr || job->done == nullptr) {
    return false;
  }
  job_ = job;
  sink_ = std::make_unique<Sink>(track, job->share_name);
  std::thread([job, window, message] { Run(job, window, message); }).detach();
  return true;
}

void VirtualCamera::Run(const std::shared_ptr<Job>& job, HWND window,
                        UINT message) {
  const HRESULT com = ::CoInitializeEx(nullptr, COINIT_MULTITHREADED);
  HRESULT hr = ::MFStartup(MF_VERSION, MFSTARTUP_LITE);
  const bool media = SUCCEEDED(hr);
  {
    ComPtr<IMFVirtualCamera> camera;
    const auto create = FindCreate();
    const std::wstring sid = CurrentUserSid();
    if (SUCCEEDED(hr) && (create == nullptr || sid.empty())) hr = E_NOTIMPL;
    if (SUCCEEDED(hr)) {
      hr = create(MFVirtualCameraType_SoftwareCameraSource,
                  MFVirtualCameraLifetime_Session,
                  MFVirtualCameraAccess_CurrentUser, kCameraName,
                  kCameraClsidText, nullptr, 0, &camera);
    }
    if (SUCCEEDED(hr)) {
      hr = camera->SetString(kFrameNameAttribute, job->share_name.c_str());
    }
    if (SUCCEEDED(hr)) hr = camera->SetString(kFrameUserAttribute, sid.c_str());
    if (SUCCEEDED(hr)) hr = camera->Start(nullptr);
    job->result = hr;
    job->started = true;
    ::PostMessageW(window, message, 0, 0);
    if (SUCCEEDED(hr)) ::WaitForSingleObject(job->stop, INFINITE);
    // Oturum ömürlü kamera burada kalkar.
    if (camera != nullptr) camera->Shutdown();
  }
  if (media) ::MFShutdown();
  if (SUCCEEDED(com)) ::CoUninitialize();
  ::SetEvent(job->done);
}
