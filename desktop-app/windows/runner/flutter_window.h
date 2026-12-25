#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <memory>
#include <string>
#include <vector>

#include "clipboard.h"
#include "keyboard_hook.h"
#include "tray.h"
#include "virtual_camera.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // |start_hidden|: "Windows açılınca başlat"; pencere yansıtma açıksa görünmez.
  explicit FlutterWindow(const flutter::DartProject& project,
                         bool start_hidden = false, std::string chat = "",
                         std::string call = "");
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // `rc/desktop_shell` kanalı (rc_ui DesktopShell, ADR-0035).
  void OnShellCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Yakalama etkinse bitirir ve Dart'a bildirir.
  void DeactivateCapture();

  // `rc/clipboard` kanalı (rc_ui LocalClipboard, ADR-0038). İş ayrı iş parçacığındadır:
  // panonun sahibi yanıt vermezse arayüz durmaz.
  void OnClipboardCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // `rc/bttunnel` kanalı (rc_ui BluetoothTunnel, ADR-0042). Bağlanma ayrı iş parçacığındadır.
  void OnTunnelCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void FinishTunnels();
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      tunnel_channel_;

  // Süren bağlanmalar; port iş parçacığında yazılır, -1: sürüyor.
  struct TunnelJob {
    std::atomic<int> port{-1};
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  };
  std::vector<std::shared_ptr<TunnelJob>> tunnel_jobs_;

  // `rc/virtual_camera` kanalı (rc_ui VirtualCamera, ADR-0061). Kameranın açılması ayrı iş
  // parçacığındadır.
  void OnCameraCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void FinishCameraStart();
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      camera_channel_;
  std::unique_ptr<VirtualCamera> camera_;
  // Yanıt bekleyen açılış; aynı anda en çok bir tane.
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      camera_result_;

  // `rc/tray` kanalı (rc_ui DesktopTray, ADR-0039).
  void OnTrayCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void OpenWindow();
  void SendTray(const char* method, const std::string& tag);

  Tray tray_;
  // Pencere gizli (gizli açıldı ya da kapatılıp saat yanına indi).
  bool hidden_;
  std::string chat_;  // bildirimden istenen, arayüzün henüz almadığı konuşma
  std::string call_;  // kabul edilen görüşmenin, arayüzün henüz almadığı bileti
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      tray_channel_;

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      shell_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      clipboard_channel_;

  // Yanıt bekleyen pano işi; aynı anda en çok bir tane.
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      clipboard_result_;

  // Süren işin sonucu; iş parçacığıyla ortak. İleti yalnız "bak" der, veri taşımaz.
  struct ClipboardJob {
    std::atomic<bool> done{false};
    ClipboardResult result;
  };
  std::shared_ptr<ClipboardJob> clipboard_job_;
  KeyboardHook keyboard_hook_;
  bool capturing_ = false;

  // Günlüğü ayrı iş parçacığında dışa aktarır: UAC sorusu arayüzü durdurmaz.
  void ExportLogs(
      const std::string& path,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Yanıt bekleyen dışa aktarma; aynı anda en çok bir tane.
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      log_export_result_;

  // Oyun kolu sürücüsünü yönetici onayıyla kurar (ADR-0044); sonuç çıkış kodudur.
  void InstallGamepadDriver(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      pad_setup_result_;

  // Güvenlik ağını yönetici onayıyla kurar, günceller ya da kaldırır (ADR-0088, 0089).
  // [command] rc-service komutudur ve kalıcı bir metindir; sonuç çıkış kodudur.
  void SetUpNetworkGuard(
      const wchar_t* command,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      guard_setup_result_;

  // Uygulama güncellemesi (ADR-0094): rc-service indirir, denetler ve kurulum paketini başlatır.
  void InstallUpdate(
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
      update_result_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
