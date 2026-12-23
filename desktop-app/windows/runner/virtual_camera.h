#ifndef RUNNER_VIRTUAL_CAMERA_H_
#define RUNNER_VIRTUAL_CAMERA_H_

#include <windows.h>

#include <atomic>
#include <memory>
#include <string>

// Telefonun kamera görüntüsünü bütün uygulamalarda "Remote Control Kamera" olarak gösterir
// (ADR-0061, Windows 11). Kamera yalnız bu kullanıcıya görünür ve bu nesneyle yaşar.
class VirtualCamera {
 public:
  VirtualCamera();
  // Görüntü izini bırakır, kamerayı kaldırır.
  ~VirtualCamera();

  VirtualCamera(const VirtualCamera&) = delete;
  VirtualCamera& operator=(const VirtualCamera&) = delete;

  // Windows 11 (yapı 22000) ve sonrası.
  static bool Supported();
  // Kurulum programı kaynağı kaydetmiş ve dosyası yerinde.
  static bool Installed();

  // |track_id| uzaktaki görüntü iziyse kamerayı açmaya başlar; sonuç hazır olunca |message|
  // |window|'a gönderilir. İz yoksa false.
  bool Start(const std::string& track_id, HWND window, UINT message);
  bool started() const { return job_ != nullptr && job_->started; }
  HRESULT start_result() const { return job_->result; }

 private:
  class Sink;

  // Kamerayı tutan iş parçacığıyla ortak: Windows geç yanıt verirse nesne onu beklemez.
  struct Job {
    ~Job();
    std::wstring share_name;
    HANDLE stop = nullptr;
    HANDLE done = nullptr;
    std::atomic<bool> started{false};
    std::atomic<HRESULT> result{E_PENDING};
  };
  static void Run(const std::shared_ptr<Job>& job, HWND window, UINT message);

  std::unique_ptr<Sink> sink_;
  std::shared_ptr<Job> job_;
};

#endif  // RUNNER_VIRTUAL_CAMERA_H_
