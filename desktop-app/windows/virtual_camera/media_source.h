#ifndef VIRTUAL_CAMERA_MEDIA_SOURCE_H_
#define VIRTUAL_CAMERA_MEDIA_SOURCE_H_

#include <windows.h>

#include <ks.h>
#include <ksmedia.h>
#include <ksproxy.h>
#include <mferror.h>
#include <mfidl.h>
#include <mfobjects.h>
#include <wrl/client.h>
#include <wrl/implements.h>

#include <deque>
#include <mutex>
#include <string>
#include <thread>

#include "frame_share.h"

// Windows'un kamera hizmetinin yüklediği kaynak (ADR-0061): tek görüntü akışı, NV12, 1280×720
// ya da 1920×1080. Kareler [FrameReader]'dan gelir; uygulama göndermiyorsa siyah verilir.
class CameraStream;

using ClassicCom =
    Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>;

class CameraSource
    : public Microsoft::WRL::RuntimeClass<
          ClassicCom,
          Microsoft::WRL::ChainInterfaces<IMFMediaSourceEx, IMFMediaSource,
                                          IMFMediaEventGenerator>,
          IMFGetService, IKsControl, IMFSampleAllocatorControl> {
 public:
  // |activate|: uygulamanın özniteliklerini taşıyan etkinleştirici.
  HRESULT RuntimeClassInitialize(IMFAttributes* activate);
  ~CameraSource() override;

  // IMFMediaEventGenerator
  STDMETHODIMP BeginGetEvent(IMFAsyncCallback* callback, IUnknown* state) override;
  STDMETHODIMP EndGetEvent(IMFAsyncResult* result, IMFMediaEvent** event) override;
  STDMETHODIMP GetEvent(DWORD flags, IMFMediaEvent** event) override;
  STDMETHODIMP QueueEvent(MediaEventType type, REFGUID extended, HRESULT status,
                          const PROPVARIANT* data) override;
  // IMFMediaSource
  STDMETHODIMP CreatePresentationDescriptor(IMFPresentationDescriptor** out) override;
  STDMETHODIMP GetCharacteristics(DWORD* out) override;
  STDMETHODIMP Pause() override;
  STDMETHODIMP Shutdown() override;
  STDMETHODIMP Start(IMFPresentationDescriptor* descriptor, const GUID* time_format,
                     const PROPVARIANT* start) override;
  STDMETHODIMP Stop() override;
  // IMFMediaSourceEx
  STDMETHODIMP GetSourceAttributes(IMFAttributes** out) override;
  STDMETHODIMP GetStreamAttributes(DWORD id, IMFAttributes** out) override;
  STDMETHODIMP SetD3DManager(IUnknown* manager) override;
  // IMFGetService
  STDMETHODIMP GetService(REFGUID service, REFIID iid, void** out) override;
  // IKsControl
  STDMETHODIMP KsProperty(PKSPROPERTY property, ULONG length, void* data,
                          ULONG data_length, ULONG* returned) override;
  STDMETHODIMP KsMethod(PKSMETHOD method, ULONG length, void* data,
                        ULONG data_length, ULONG* returned) override;
  STDMETHODIMP KsEvent(PKSEVENT event, ULONG length, void* data,
                       ULONG data_length, ULONG* returned) override;
  // IMFSampleAllocatorControl
  STDMETHODIMP SetDefaultAllocator(DWORD stream, IUnknown* allocator) override;
  STDMETHODIMP GetAllocatorUsage(DWORD stream, DWORD* input,
                                 MFSampleAllocatorUsage* usage) override;

 private:
  HRESULT Alive() const { return queue_ == nullptr ? MF_E_SHUTDOWN : S_OK; }

  std::mutex lock_;
  Microsoft::WRL::ComPtr<IMFMediaEventQueue> queue_;
  Microsoft::WRL::ComPtr<IMFAttributes> attributes_;
  Microsoft::WRL::ComPtr<IMFPresentationDescriptor> descriptor_;
  Microsoft::WRL::ComPtr<CameraStream> stream_;
  bool started_ = false;
};

class CameraStream
    : public Microsoft::WRL::RuntimeClass<
          ClassicCom,
          Microsoft::WRL::ChainInterfaces<IMFMediaStream2, IMFMediaStream,
                                          IMFMediaEventGenerator>,
          IKsControl> {
 public:
  HRESULT RuntimeClassInitialize(CameraSource* source, std::wstring share_name,
                                 std::wstring share_user);
  ~CameraStream() override;

  IMFAttributes* attributes() const { return attributes_.Get(); }
  IMFStreamDescriptor* descriptor() const { return descriptor_.Get(); }
  HRESULT SetAllocator(IUnknown* allocator);
  // |notify|: kaynağın kendi başlatma ve durdurmasında MEStreamStarted/Stopped gönderilir;
  // alıcının SetStreamState ile yaptığı değişiklikte gönderilmez.
  HRESULT StartWith(IMFMediaType* type, bool notify);
  HRESULT StopStream(bool notify);
  void ShutdownStream();

  // IMFMediaEventGenerator
  STDMETHODIMP BeginGetEvent(IMFAsyncCallback* callback, IUnknown* state) override;
  STDMETHODIMP EndGetEvent(IMFAsyncResult* result, IMFMediaEvent** event) override;
  STDMETHODIMP GetEvent(DWORD flags, IMFMediaEvent** event) override;
  STDMETHODIMP QueueEvent(MediaEventType type, REFGUID extended, HRESULT status,
                          const PROPVARIANT* data) override;
  // IMFMediaStream
  STDMETHODIMP GetMediaSource(IMFMediaSource** out) override;
  STDMETHODIMP GetStreamDescriptor(IMFStreamDescriptor** out) override;
  STDMETHODIMP RequestSample(IUnknown* token) override;
  // IMFMediaStream2
  STDMETHODIMP SetStreamState(MF_STREAM_STATE state) override;
  STDMETHODIMP GetStreamState(MF_STREAM_STATE* state) override;
  // IKsControl
  STDMETHODIMP KsProperty(PKSPROPERTY property, ULONG length, void* data,
                          ULONG data_length, ULONG* returned) override;
  STDMETHODIMP KsMethod(PKSMETHOD method, ULONG length, void* data,
                        ULONG data_length, ULONG* returned) override;
  STDMETHODIMP KsEvent(PKSEVENT event, ULONG length, void* data,
                       ULONG data_length, ULONG* returned) override;

 private:
  // Kare iş parçacığı: istek geldikçe yeni kareyi bekler ve örnek gönderir.
  void Run();
  void JoinWorker();
  HRESULT Deliver(IUnknown* token);

  std::mutex lock_;
  Microsoft::WRL::ComPtr<IMFMediaEventQueue> queue_;
  Microsoft::WRL::ComPtr<IMFAttributes> attributes_;
  Microsoft::WRL::ComPtr<IMFStreamDescriptor> descriptor_;
  Microsoft::WRL::ComPtr<IMFVideoSampleAllocator> allocator_;
  CameraSource* source_ = nullptr;  // sahibi; ShutdownStream'de bırakılır
  MF_STREAM_STATE state_ = MF_STREAM_STATE_STOPPED;
  int width_ = 0;
  int height_ = 0;
  // Boş işaretçi de geçerli bir istektir.
  std::deque<Microsoft::WRL::ComPtr<IUnknown>> requests_;

  // Yalnız kare iş parçacığı (ve o yokken başlatan) dokunur.
  FrameReader reader_;
  std::wstring share_name_, share_user_;

  // Başlatma ve durdurma sırayla: iş parçacığı |lock_| dışında beklenir.
  std::mutex control_;
  std::thread worker_;
  HANDLE wake_ = nullptr;  // istek geldi ya da bitir
  bool stop_ = false;
};

#endif  // VIRTUAL_CAMERA_MEDIA_SOURCE_H_
