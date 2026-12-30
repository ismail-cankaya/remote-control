#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <thread>
#include <utility>
#include <variant>
#include <vector>

#include "bluetooth_tunnel.h"
#include "flutter/generated_plugin_registrant.h"
#include "log_export.h"

namespace {

// Dışa aktarma bitti; wparam LogExportResult. keyboard_hook.h iletileriyle çakışmaz.
constexpr UINT kLogExportDoneMessage = WM_APP + 40;
// Pano işi bitti; sonuç clipboard_job_'dadır.
constexpr UINT kClipboardDoneMessage = WM_APP + 41;
// Kol sürücüsü kurulumu bitti; wparam çıkış kodu (int).
constexpr UINT kPadSetupDoneMessage = WM_APP + 42;
// Bluetooth bağlantısı açıldı ya da açılamadı; sonuç tunnel_jobs_'dadır.
constexpr UINT kTunnelDoneMessage = WM_APP + 43;
// Sanal kamera açıldı ya da açılamadı; sonuç camera_'dadır.
constexpr UINT kCameraStartedMessage = WM_APP + 44;
// Güvenlik ağı kurulumu bitti; wparam çıkış kodu (int).
constexpr UINT kPluginSetupDoneMessage = WM_APP + 45;
constexpr UINT kUpdateDoneMessage = WM_APP + 46;
// Gizli açılışta Dart bu sürede simgeyi açmazsa pencere görünür: uygulama erişilmez kalmaz.
constexpr UINT_PTR kHiddenStartTimer = 1;
constexpr UINT kHiddenStartMs = 30000;

std::wstring WideFromUtf8(const std::string& text) {
  if (text.empty()) return L"";
  const int size = static_cast<int>(text.size());
  const int length = ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                           text.data(), size, nullptr, 0);
  if (length <= 0) return L"";
  std::wstring wide(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text.data(), size,
                        wide.data(), length);
  return wide;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_hidden, std::string chat,
                             std::string call)
    : project_(project),
      hidden_(start_hidden),
      chat_(std::move(chat)),
      call_(std::move(call)) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  shell_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rc/desktop_shell",
          &flutter::StandardMethodCodec::GetInstance());
  shell_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        OnShellCall(call, std::move(result));
      });

  clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rc/clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  clipboard_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        OnClipboardCall(call, std::move(result));
      });

  tunnel_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rc/bttunnel",
          &flutter::StandardMethodCodec::GetInstance());
  tunnel_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        OnTunnelCall(call, std::move(result));
      });

  camera_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rc/virtual_camera",
          &flutter::StandardMethodCodec::GetInstance());
  camera_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        OnCameraCall(call, std::move(result));
      });

  tray_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "rc/tray",
          &flutter::StandardMethodCodec::GetInstance());
  tray_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        OnTrayCall(call, std::move(result));
      });
  tray_.Create({
      [this] { OpenWindow(); },
      [this] {
        // Simge kalkınca WM_CLOSE pencereyi gizlemez, uygulamayı bitirir.
        tray_.SetActive(false);
        ::PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
      },
      [this](const std::string& tag) { SendTray("clicked", tag); },
      [this](const std::string& client) {
        chat_ = client;
        SendTray("chat", "");
      },
      [this](const std::string& ticket) {
        call_ = ticket;
        SendTray("call", "");
      },
      [this] { SendTray("ask", ""); },
      [this] { SendTray("child", ""); },
      [this] { SendTray("status", ""); },
      [this](const std::string& id) { SendTray("give", id); },
  });
  if (hidden_) {
    ::SetTimer(GetHandle(), kHiddenStartTimer, kHiddenStartMs, nullptr);
  }

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OpenWindow() {
  const HWND window = GetHandle();
  if (window == nullptr) return;
  hidden_ = false;
  ::KillTimer(window, kHiddenStartTimer);
  // SW_SHOW: ekranı kaplayan pencere öyle geri gelir.
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
}

void FlutterWindow::SendTray(const char* method, const std::string& tag) {
  if (!tray_channel_) return;
  tray_channel_->InvokeMethod(method,
                              std::make_unique<flutter::EncodableValue>(tag));
}

void FlutterWindow::OnTrayCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const auto arg = [args](const char* name) -> const EncodableValue* {
    if (args == nullptr) return nullptr;
    const auto it = args->find(EncodableValue(name));
    return it == args->end() ? nullptr : &it->second;
  };
  const auto text = [&arg](const char* name) -> std::string {
    const EncodableValue* v = arg(name);
    const auto* s = v == nullptr ? nullptr : std::get_if<std::string>(v);
    return s == nullptr ? std::string() : *s;
  };
  const EncodableValue* on_value = arg("on");
  const bool* on = on_value == nullptr ? nullptr : std::get_if<bool>(on_value);

  if (call.method_name() == "setActive" && on != nullptr) {
    tray_.SetActive(*on);
    if (tray_.active()) {
      ::KillTimer(GetHandle(), kHiddenStartTimer);
    } else if (hidden_) {
      OpenWindow();
    }
    result->Success();
  } else if (call.method_name() == "setLanguage") {
    tray_.SetEnglish(text("language") == "en");
    result->Success();
  } else if (call.method_name() == "setStatus") {
    tray_.SetStatus(WideFromUtf8(text("text")));
    const EncodableValue* ask = arg("ask");
    const bool* can_ask = ask == nullptr ? nullptr : std::get_if<bool>(ask);
    tray_.SetCanAsk(can_ask != nullptr && *can_ask);
    const EncodableValue* child = arg("child");
    const bool* child_on =
        child == nullptr ? nullptr : std::get_if<bool>(child);
    tray_.SetChild(child_on != nullptr, child_on != nullptr && *child_on);
    std::vector<Tray::Person> people;
    const EncodableValue* list_value = arg("people");
    if (const auto* list =
            list_value == nullptr
                ? nullptr
                : std::get_if<flutter::EncodableList>(list_value)) {
      // Sırayla kimlik ve ad.
      for (size_t i = 0; i + 1 < list->size(); i += 2) {
        const auto* id = std::get_if<std::string>(&(*list)[i]);
        const auto* name = std::get_if<std::string>(&(*list)[i + 1]);
        if (id != nullptr && name != nullptr) {
          people.push_back({*id, WideFromUtf8(*name)});
        }
      }
    }
    tray_.SetPeople(std::move(people));
    result->Success();
  } else if (call.method_name() == "notify") {
    result->Success(EncodableValue(tray_.Notify(
        WideFromUtf8(text("title")), WideFromUtf8(text("body")), text("tag"))));
  } else if (call.method_name() == "clear") {
    tray_.ClearNotification(text("tag"));
    result->Success();
  } else if (call.method_name() == "takeChat") {
    // Bir kez verilir: arayüz geç kurulsa da istek kaybolmaz, yinelenmez.
    result->Success(chat_.empty() ? EncodableValue() : EncodableValue(chat_));
    chat_.clear();
  } else if (call.method_name() == "takeCall") {
    result->Success(call_.empty() ? EncodableValue() : EncodableValue(call_));
    call_.clear();
  } else if (call.method_name() == "autoStart") {
    result->Success(EncodableValue(AutoStartEnabled()));
  } else if (call.method_name() == "setAutoStart" && on != nullptr) {
    if (SetAutoStart(*on)) {
      result->Success();
    } else {
      result->Error("failed");
    }
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::OnShellCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  using flutter::EncodableList;
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const auto arg = [args](const char* name) -> const EncodableValue* {
    if (args == nullptr) return nullptr;
    const auto it = args->find(EncodableValue(name));
    return it == args->end() ? nullptr : &it->second;
  };

  if (call.method_name() == "startCapture") {
    const EncodableValue* codes = arg("codes");
    const auto* list =
        codes == nullptr ? nullptr : std::get_if<EncodableList>(codes);
    if (list == nullptr) {
      result->Error("bad_args", "codes gerekli");
      return;
    }
    std::vector<uint16_t> keys;
    for (const EncodableValue& v : *list) {
      if (const auto* code = std::get_if<int32_t>(&v)) {
        keys.push_back(static_cast<uint16_t>(*code));
      }
    }
    // Pencere bu arada arkaya düştüyse WM_ACTIVATE kaçmış olur: başlatma.
    capturing_ = ::GetForegroundWindow() == GetHandle() &&
                 keyboard_hook_.Start(GetHandle(), std::move(keys));
    result->Success(EncodableValue(capturing_));
  } else if (call.method_name() == "stopCapture") {
    capturing_ = false;
    keyboard_hook_.Stop();
    result->Success();
  } else if (call.method_name() == "setFullscreen") {
    const EncodableValue* on = arg("on");
    const bool* value = on == nullptr ? nullptr : std::get_if<bool>(on);
    if (value == nullptr) {
      result->Error("bad_args", "on gerekli");
      return;
    }
    SetFullscreen(*value);
    result->Success();
  } else if (call.method_name() == "canExportLogs") {
    result->Success(EncodableValue(!FindService().empty()));
  } else if (call.method_name() == "exportLogs") {
    const EncodableValue* path = arg("path");
    const auto* value =
        path == nullptr ? nullptr : std::get_if<std::string>(path);
    if (value == nullptr) {
      result->Error("bad_args", "path gerekli");
      return;
    }
    ExportLogs(*value, std::move(result));
  } else if (call.method_name() == "installGamepadDriver") {
    InstallGamepadDriver(std::move(result));
  } else if (call.method_name() == "installNetworkGuard") {
    SetUpPlugin(L"install-network-guard", std::move(result));
  } else if (call.method_name() == "uninstallNetworkGuard") {
    SetUpPlugin(L"uninstall-network-guard", std::move(result));
  } else if (call.method_name() == "installDigitalBalance") {
    SetUpPlugin(L"install-digital-balance", std::move(result));
  } else if (call.method_name() == "uninstallDigitalBalance") {
    SetUpPlugin(L"uninstall-digital-balance", std::move(result));
  } else if (call.method_name() == "installUpdate") {
    InstallUpdate(std::move(result));
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::ExportLogs(
    const std::string& path,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto reply = [&result](LogExportResult r) {
    result->Success(flutter::EncodableValue(LogExportResultName(r)));
  };
  const std::wstring service = FindService();
  if (service.empty()) {
    reply(LogExportResult::kUnavailable);
    return;
  }
  const std::wstring target = WideFromUtf8(path);
  if (target.empty() || log_export_result_) {
    reply(LogExportResult::kFailed);
    return;
  }
  log_export_result_ = std::move(result);
  // İş parçacığı bu nesneye dokunmaz: pencere bu arada kapanırsa ileti boşa gider.
  std::thread([window = GetHandle(), service, target] {
    const LogExportResult r = RunLogExport(window, service, target);
    ::PostMessageW(window, kLogExportDoneMessage, static_cast<WPARAM>(r), 0);
  }).detach();
}

void FlutterWindow::InstallGamepadDriver(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::wstring service = FindService();
  if (service.empty() || pad_setup_result_) {
    result->Success(flutter::EncodableValue(kElevationFailed));
    return;
  }
  pad_setup_result_ = std::move(result);
  std::thread([window = GetHandle(), service] {
    const int code =
        RunServiceElevated(window, service, L"install-gamepad-driver");
    ::PostMessageW(window, kPadSetupDoneMessage, static_cast<WPARAM>(code), 0);
  }).detach();
}

void FlutterWindow::SetUpPlugin(
    const wchar_t* command,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::wstring service = FindService();
  if (service.empty() || plugin_setup_result_) {
    result->Success(flutter::EncodableValue(kElevationFailed));
    return;
  }
  plugin_setup_result_ = std::move(result);
  std::thread([window = GetHandle(), service, command] {
    const int code = RunServiceElevated(window, service, command);
    ::PostMessageW(window, kPluginSetupDoneMessage, static_cast<WPARAM>(code),
                   0);
  }).detach();
}

void FlutterWindow::InstallUpdate(
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::wstring service = FindService();
  if (service.empty() || update_result_) {
    result->Success(flutter::EncodableValue(kElevationFailed));
    return;
  }
  update_result_ = std::move(result);
  std::thread([window = GetHandle(), service] {
    const int code = RunServiceElevated(window, service, L"install-update");
    ::PostMessageW(window, kUpdateDoneMessage, static_cast<WPARAM>(code), 0);
  }).detach();
}

void FlutterWindow::OnClipboardCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const auto arg = [args](const char* name) -> const EncodableValue* {
    if (args == nullptr) return nullptr;
    const auto it = args->find(EncodableValue(name));
    return it == args->end() ? nullptr : &it->second;
  };
  const auto flag = [&arg](const char* name) {
    const EncodableValue* v = arg(name);
    const bool* value = v == nullptr ? nullptr : std::get_if<bool>(v);
    return value != nullptr && *value;
  };
  const bool image = call.method_name() == "readImage";
  const bool read = image || call.method_name() == "read";
  if (!read && call.method_name() != "write") {
    result->NotImplemented();
    return;
  }
  std::string text;
  if (!read) {
    const EncodableValue* v = arg("text");
    const auto* value = v == nullptr ? nullptr : std::get_if<std::string>(v);
    if (value == nullptr || value->empty()) {
      result->Error("bad_args", "text gerekli");
      return;
    }
    text = *value;
  }
  if (clipboard_result_) {
    result->Error("busy");
    return;
  }
  clipboard_result_ = std::move(result);
  const bool sensitive = flag(read ? "allowSensitive" : "sensitive");
  clipboard_job_ = std::make_shared<ClipboardJob>();
  // İş parçacığı bu nesneye dokunmaz: pencere bu arada kapanırsa ileti boşa gider.
  std::thread([window = GetHandle(), job = clipboard_job_, read, image, sensitive,
               text = std::move(text)] {
    if (image) {
      job->result = ReadClipboardImage();
    } else if (read) {
      job->result = ReadClipboardText(sensitive);
    } else {
      job->result.status = WriteClipboardText(text, sensitive);
    }
    job->done = true;
    ::PostMessageW(window, kClipboardDoneMessage, 0, 0);
  }).detach();
}

void FlutterWindow::OnTunnelCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  using flutter::EncodableList;
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  if (call.method_name() == "phones") {
    EncodableList phones;
    for (const std::string& a : PairedPhones()) phones.push_back(EncodableValue(a));
    result->Success(EncodableValue(phones));
    return;
  }
  if (call.method_name() != "open") {
    result->NotImplemented();
    return;
  }
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const std::string* address = nullptr;
  if (args != nullptr) {
    const auto it = args->find(EncodableValue("address"));
    if (it != args->end()) address = std::get_if<std::string>(&it->second);
  }
  if (address == nullptr) {
    result->Error("bad_args", "address gerekli");
    return;
  }
  const auto job = std::make_shared<TunnelJob>();
  job->result = std::move(result);
  tunnel_jobs_.push_back(job);
  std::thread([window = GetHandle(), job, address = *address] {
    job->port = OpenBluetoothTunnel(address);
    ::PostMessageW(window, kTunnelDoneMessage, 0, 0);
  }).detach();
}

void FlutterWindow::FinishTunnels() {
  for (auto it = tunnel_jobs_.begin(); it != tunnel_jobs_.end();) {
    const int port = (*it)->port;
    if (port < 0) {
      ++it;
      continue;
    }
    const auto result = std::move((*it)->result);
    it = tunnel_jobs_.erase(it);
    if (port > 0) {
      result->Success(flutter::EncodableValue(port));
    } else {
      result->Error("unreachable");
    }
  }
}

void FlutterWindow::OnCameraCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  using flutter::EncodableMap;
  using flutter::EncodableValue;
  if (call.method_name() == "status") {
    result->Success(EncodableValue(EncodableMap{
        {EncodableValue("supported"), EncodableValue(VirtualCamera::Supported())},
        {EncodableValue("installed"), EncodableValue(VirtualCamera::Installed())},
    }));
    return;
  }
  if (call.method_name() == "stop") {
    if (camera_result_) {
      const auto waiting = std::move(camera_result_);
      waiting->Error("cancelled");
    }
    camera_ = nullptr;
    result->Success();
    return;
  }
  if (call.method_name() != "start") {
    result->NotImplemented();
    return;
  }
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  const std::string* track = nullptr;
  if (args != nullptr) {
    const auto it = args->find(EncodableValue("trackId"));
    if (it != args->end()) track = std::get_if<std::string>(&it->second);
  }
  if (track == nullptr) {
    result->Error("bad_args", "trackId gerekli");
    return;
  }
  if (camera_result_) {
    const auto waiting = std::move(camera_result_);
    waiting->Error("cancelled");
  }
  camera_ = nullptr;
  camera_ = std::make_unique<VirtualCamera>();
  if (!camera_->Start(*track, GetHandle(), kCameraStartedMessage)) {
    camera_ = nullptr;
    result->Error("no_track");
    return;
  }
  camera_result_ = std::move(result);
}

void FlutterWindow::FinishCameraStart() {
  if (!camera_result_ || !camera_ || !camera_->started()) return;
  const auto result = std::move(camera_result_);
  const HRESULT hr = camera_->start_result();
  if (SUCCEEDED(hr)) {
    result->Success();
    return;
  }
  camera_ = nullptr;
  char code[16];
  ::sprintf_s(code, "0x%08lX", static_cast<unsigned long>(hr));
  result->Error(hr == E_ACCESSDENIED ? "denied" : "failed", code);
}

void FlutterWindow::DeactivateCapture() {
  if (!capturing_) return;
  capturing_ = false;
  keyboard_hook_.Stop();
  if (shell_channel_) shell_channel_->InvokeMethod("deactivated", nullptr);
}

void FlutterWindow::OnDestroy() {
  capturing_ = false;
  keyboard_hook_.Stop();
  log_export_result_ = nullptr;
  pad_setup_result_ = nullptr;
  plugin_setup_result_ = nullptr;
  update_result_ = nullptr;
  shell_channel_ = nullptr;
  clipboard_result_ = nullptr;
  clipboard_channel_ = nullptr;
  // Süren iş yalnız port yazar; yanıtı arayüzle birlikte bırakılır.
  for (const auto& job : tunnel_jobs_) job->result = nullptr;
  tunnel_jobs_.clear();
  tunnel_channel_ = nullptr;
  // Görüntü izi motorla birlikte gider: kamera önce kapanır.
  camera_result_ = nullptr;
  camera_channel_ = nullptr;
  camera_ = nullptr;
  tray_channel_ = nullptr;
  tray_.Destroy();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  switch (message) {
    case WM_ACTIVATE:
      if (LOWORD(wparam) == WA_INACTIVE) DeactivateCapture();
      break;
    case WM_CLOSE:
      if (!tray_.active()) break;
      // Bildirimler sürsün: uygulama kapanmaz, saat yanına iner. Tam ekran önce biter; sonradan
      // bitirilirse pencere yeniden görünürdü.
      SetFullscreen(false);
      hidden_ = true;
      ::ShowWindow(hwnd, SW_HIDE);
      SendTray("hidden", "");
      return 0;
    case WM_ENDSESSION:
      if (wparam == FALSE) break;
      tray_.SetActive(false);
      // Kurulum programı dosyaları değiştirebilsin diye kapanmamızı istiyor.
      if ((lparam & ENDSESSION_CLOSEAPP) != 0) {
        ::DestroyWindow(hwnd);
        return 0;
      }
      break;
    case WM_TIMER:
      if (wparam != kHiddenStartTimer) break;
      OpenWindow();
      return 0;
    case kLogExportDoneMessage:
      if (log_export_result_) {
        const auto result = std::move(log_export_result_);
        result->Success(flutter::EncodableValue(
            LogExportResultName(static_cast<LogExportResult>(wparam))));
      }
      return 0;
    case kPadSetupDoneMessage:
      if (pad_setup_result_) {
        const auto result = std::move(pad_setup_result_);
        result->Success(flutter::EncodableValue(static_cast<int>(wparam)));
      }
      return 0;
    case kPluginSetupDoneMessage:
      if (plugin_setup_result_) {
        const auto result = std::move(plugin_setup_result_);
        result->Success(flutter::EncodableValue(static_cast<int>(wparam)));
      }
      return 0;
    case kUpdateDoneMessage:
      if (update_result_) {
        const auto result = std::move(update_result_);
        result->Success(flutter::EncodableValue(static_cast<int>(wparam)));
      }
      return 0;
    case kCameraStartedMessage:
      FinishCameraStart();
      return 0;
    case kTunnelDoneMessage:
      FinishTunnels();
      return 0;
    case kClipboardDoneMessage: {
      using flutter::EncodableMap;
      using flutter::EncodableValue;
      // Başka bir programın gönderdiği ileti iş bitmeden bir şey yapmaz.
      if (!clipboard_result_ || !clipboard_job_ || !clipboard_job_->done) {
        return 0;
      }
      const auto job = std::move(clipboard_job_);
      const ClipboardResult* done = &job->result;
      const auto result = std::move(clipboard_result_);
      switch (done->status) {
        case ClipboardStatus::kOk:
          if (!job->result.image.empty()) {
            result->Success(EncodableValue(EncodableMap{
                {EncodableValue(done->png ? "png" : "bmp"),
                 EncodableValue(std::move(job->result.image))},
            }));
            break;
          }
          result->Success(EncodableValue(EncodableMap{
              {EncodableValue("text"), EncodableValue(done->text)},
              {EncodableValue("sensitive"), EncodableValue(done->sensitive)},
          }));
          break;
        case ClipboardStatus::kEmpty:
          result->Success(EncodableValue(
              EncodableMap{{EncodableValue("empty"), EncodableValue(true)}}));
          break;
        case ClipboardStatus::kSensitive:
          result->Success(EncodableValue(EncodableMap{
              {EncodableValue("sensitive"), EncodableValue(true)}}));
          break;
        case ClipboardStatus::kBusy:
          result->Error("busy");
          break;
        case ClipboardStatus::kTooLarge:
          result->Error("too_large");
          break;
        case ClipboardStatus::kFailed:
          result->Error("failed");
          break;
      }
      return 0;
    }
    case KeyboardHook::kDesktopSwitchMessage:
      DeactivateCapture();
      return 0;
    case KeyboardHook::kKeyMessage:
      if (capturing_ && shell_channel_) {
        shell_channel_->InvokeMethod(
            "key",
            std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
                {flutter::EncodableValue("code"),
                 flutter::EncodableValue(static_cast<int32_t>(wparam))},
                {flutter::EncodableValue("down"),
                 flutter::EncodableValue(lparam != 0)},
            }));
      }
      return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
