#include "media_source.h"

#include <ksmedia.h>
#include <mfapi.h>
#include <mferror.h>
#include <propvarutil.h>

#include <iterator>

#include "camera_ids.h"
#include "nv12_scale.h"

using Microsoft::WRL::ComPtr;

#define RETURN_FAILED(expr)            \
  do {                                 \
    const HRESULT hr_ = (expr);        \
    if (FAILED(hr_)) return hr_;       \
  } while (false)

namespace {
constexpr DWORD kStreamId = 0;
constexpr int kFps = 30;
constexpr LONGLONG kFrameTime = 10'000'000 / kFps;
// Yeni kare bu sürede gelmezse eldeki (ya da siyah) yinelenir.
constexpr DWORD kRepeatMs = 50;
constexpr struct {
  int width, height;
} kSizes[] = {{1280, 720}, {1920, 1080}};

HRESULT MakeType(int width, int height, IMFMediaType** out) {
  ComPtr<IMFMediaType> t;
  RETURN_FAILED(::MFCreateMediaType(&t));
  RETURN_FAILED(t->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video));
  RETURN_FAILED(t->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_NV12));
  RETURN_FAILED(::MFSetAttributeSize(t.Get(), MF_MT_FRAME_SIZE, width, height));
  RETURN_FAILED(::MFSetAttributeRatio(t.Get(), MF_MT_FRAME_RATE, kFps, 1));
  RETURN_FAILED(::MFSetAttributeRatio(t.Get(), MF_MT_PIXEL_ASPECT_RATIO, 1, 1));
  RETURN_FAILED(t->SetUINT32(MF_MT_INTERLACE_MODE, MFVideoInterlace_Progressive));
  RETURN_FAILED(t->SetUINT32(MF_MT_ALL_SAMPLES_INDEPENDENT, TRUE));
  RETURN_FAILED(t->SetUINT32(MF_MT_FIXED_SIZE_SAMPLES, TRUE));
  RETURN_FAILED(t->SetUINT32(MF_MT_DEFAULT_STRIDE, width));
  RETURN_FAILED(t->SetUINT32(MF_MT_SAMPLE_SIZE, width * height * 3 / 2));
  RETURN_FAILED(t->SetUINT32(MF_MT_AVG_BITRATE, width * height * 12 * kFps));
  RETURN_FAILED(t->SetUINT32(MF_MT_YUV_MATRIX, MFVideoTransferMatrix_BT601));
  RETURN_FAILED(t->SetUINT32(MF_MT_VIDEO_NOMINAL_RANGE, MFNominalRange_16_235));
  *out = t.Detach();
  return S_OK;
}

std::wstring ReadString(IMFAttributes* attributes, REFGUID key) {
  wchar_t text[256] = {};
  UINT32 length = 0;
  if (attributes == nullptr ||
      FAILED(attributes->GetString(key, text, static_cast<UINT32>(std::size(text)),
                                   &length))) {
    return {};
  }
  return std::wstring(text, length);
}

// Sürücülerin bilinmeyen denetimlere verdiği yanıt: kameranın ayarı yoktur.
constexpr HRESULT kNoControl =
    static_cast<HRESULT>(0x80070000 | ERROR_SET_NOT_FOUND);
}  // namespace

// --- CameraSource ---

HRESULT CameraSource::RuntimeClassInitialize(IMFAttributes* activate) {
  RETURN_FAILED(::MFCreateAttributes(&attributes_, 4));
  if (activate != nullptr) {
    RETURN_FAILED(activate->CopyAllItems(attributes_.Get()));
  }
  ComPtr<IMFSensorProfileCollection> profiles;
  ComPtr<IMFSensorProfile> profile;
  RETURN_FAILED(::MFCreateSensorProfileCollection(&profiles));
  RETURN_FAILED(::MFCreateSensorProfile(KSCAMERAPROFILE_Legacy, 0, nullptr, &profile));
  RETURN_FAILED(profile->AddProfileFilter(kStreamId, L"((RES==;FRT<=30,1;SUT==))"));
  RETURN_FAILED(profiles->AddProfile(profile.Get()));
  RETURN_FAILED(attributes_->SetUnknown(MF_DEVICEMFT_SENSORPROFILE_COLLECTION,
                                        profiles.Get()));
  RETURN_FAILED(::MFCreateEventQueue(&queue_));
  RETURN_FAILED(Microsoft::WRL::MakeAndInitialize<CameraStream>(
      &stream_, this, ReadString(attributes_.Get(), kFrameNameAttribute),
      ReadString(attributes_.Get(), kFrameUserAttribute)));
  IMFStreamDescriptor* streams[] = {stream_->descriptor()};
  return ::MFCreatePresentationDescriptor(1, streams, &descriptor_);
}

CameraSource::~CameraSource() { Shutdown(); }

STDMETHODIMP CameraSource::BeginGetEvent(IMFAsyncCallback* callback,
                                         IUnknown* state) {
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  return queue_->BeginGetEvent(callback, state);
}

STDMETHODIMP CameraSource::EndGetEvent(IMFAsyncResult* result,
                                       IMFMediaEvent** event) {
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  return queue_->EndGetEvent(result, event);
}

STDMETHODIMP CameraSource::GetEvent(DWORD flags, IMFMediaEvent** event) {
  // Süresiz bekleyebilir: kilit tutulmaz.
  ComPtr<IMFMediaEventQueue> queue;
  {
    std::lock_guard<std::mutex> guard(lock_);
    RETURN_FAILED(Alive());
    queue = queue_;
  }
  return queue->GetEvent(flags, event);
}

STDMETHODIMP CameraSource::QueueEvent(MediaEventType type, REFGUID extended,
                                      HRESULT status, const PROPVARIANT* data) {
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  return queue_->QueueEventParamVar(type, extended, status, data);
}

STDMETHODIMP CameraSource::CreatePresentationDescriptor(
    IMFPresentationDescriptor** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  return descriptor_->Clone(out);
}

STDMETHODIMP CameraSource::GetCharacteristics(DWORD* out) {
  if (out == nullptr) return E_POINTER;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  *out = MFMEDIASOURCE_IS_LIVE;
  return S_OK;
}

STDMETHODIMP CameraSource::Pause() { return MF_E_INVALID_STATE_TRANSITION; }

STDMETHODIMP CameraSource::Shutdown() {
  ComPtr<CameraStream> stream;
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (queue_ == nullptr) return MF_E_SHUTDOWN;
    queue_->Shutdown();
    queue_ = nullptr;
    descriptor_ = nullptr;
    attributes_ = nullptr;
    stream = std::move(stream_);
  }
  if (stream != nullptr) stream->ShutdownStream();
  return S_OK;
}

STDMETHODIMP CameraSource::Start(IMFPresentationDescriptor* descriptor,
                                 const GUID* time_format,
                                 const PROPVARIANT* start) {
  if (descriptor == nullptr || start == nullptr) return E_INVALIDARG;
  if (time_format != nullptr && *time_format != GUID_NULL) {
    return MF_E_UNSUPPORTED_TIME_FORMAT;
  }
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  DWORD count = 0;
  RETURN_FAILED(descriptor->GetStreamDescriptorCount(&count));
  if (count != 1) return E_INVALIDARG;
  BOOL selected = FALSE;
  ComPtr<IMFStreamDescriptor> wanted;
  RETURN_FAILED(descriptor->GetStreamDescriptorByIndex(0, &selected, &wanted));
  DWORD id = 0;
  RETURN_FAILED(wanted->GetStreamIdentifier(&id));
  if (id != kStreamId) return MF_E_NOT_FOUND;
  BOOL was_selected = FALSE;
  ComPtr<IMFStreamDescriptor> own;
  RETURN_FAILED(descriptor_->GetStreamDescriptorByIndex(0, &was_selected, &own));

  // Alıcı akışı kaynağa sormadan da durdurabilir (SetStreamState): seçim değil durum sorulur.
  MF_STREAM_STATE state = MF_STREAM_STATE_STOPPED;
  RETURN_FAILED(stream_->GetStreamState(&state));
  if (selected) {
    ComPtr<IMFMediaTypeHandler> handler;
    ComPtr<IMFMediaType> type;
    RETURN_FAILED(wanted->GetMediaTypeHandler(&handler));
    RETURN_FAILED(handler->GetCurrentMediaType(&type));
    RETURN_FAILED(descriptor_->SelectStream(0));
    RETURN_FAILED(queue_->QueueEventParamUnk(
        state != MF_STREAM_STATE_STOPPED ? MEUpdatedStream : MENewStream,
        GUID_NULL, S_OK, static_cast<IMFMediaStream2*>(stream_.Get())));
    RETURN_FAILED(stream_->StartWith(type.Get(), true));
  } else if (was_selected) {
    RETURN_FAILED(descriptor_->DeselectStream(0));
    RETURN_FAILED(stream_->StopStream(false));
  }
  PROPVARIANT time;
  ::InitPropVariantFromInt64(::MFGetSystemTime(), &time);
  RETURN_FAILED(queue_->QueueEventParamVar(MESourceStarted, GUID_NULL, S_OK, &time));
  started_ = true;
  return S_OK;
}

STDMETHODIMP CameraSource::Stop() {
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  if (!started_) return MF_E_INVALID_STATE_TRANSITION;
  started_ = false;
  RETURN_FAILED(stream_->StopStream(true));
  RETURN_FAILED(descriptor_->DeselectStream(0));
  PROPVARIANT time;
  ::InitPropVariantFromInt64(::MFGetSystemTime(), &time);
  return queue_->QueueEventParamVar(MESourceStopped, GUID_NULL, S_OK, &time);
}

STDMETHODIMP CameraSource::GetSourceAttributes(IMFAttributes** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  // Kopya değil kendisi: kamera hizmeti buraya yazar.
  return attributes_.CopyTo(out);
}

STDMETHODIMP CameraSource::GetStreamAttributes(DWORD id, IMFAttributes** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  if (id != kStreamId) return MF_E_NOT_FOUND;
  ComPtr<IMFAttributes> a = stream_->attributes();
  return a.CopyTo(out);
}

// Kareler bellektedir; ekran kartı kullanılmaz.
STDMETHODIMP CameraSource::SetD3DManager(IUnknown*) { return E_NOTIMPL; }

STDMETHODIMP CameraSource::GetService(REFGUID, REFIID, void** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  return MF_E_UNSUPPORTED_SERVICE;
}

STDMETHODIMP CameraSource::KsProperty(PKSPROPERTY, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}
STDMETHODIMP CameraSource::KsMethod(PKSMETHOD, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}
STDMETHODIMP CameraSource::KsEvent(PKSEVENT, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}

STDMETHODIMP CameraSource::SetDefaultAllocator(DWORD stream, IUnknown* allocator) {
  if (allocator == nullptr) return E_POINTER;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  if (stream != kStreamId) return MF_E_NOT_FOUND;
  return stream_->SetAllocator(allocator);
}

STDMETHODIMP CameraSource::GetAllocatorUsage(DWORD stream, DWORD* input,
                                             MFSampleAllocatorUsage* usage) {
  if (input == nullptr || usage == nullptr) return E_POINTER;
  std::lock_guard<std::mutex> guard(lock_);
  RETURN_FAILED(Alive());
  if (stream != kStreamId) return MF_E_NOT_FOUND;
  *input = stream;
  *usage = MFSampleAllocatorUsage_UsesProvidedAllocator;
  return S_OK;
}

// --- CameraStream ---

HRESULT CameraStream::RuntimeClassInitialize(CameraSource* source,
                                             std::wstring share_name,
                                             std::wstring share_user) {
  source_ = source;
  share_name_ = std::move(share_name);
  share_user_ = std::move(share_user);
  wake_ = ::CreateEventW(nullptr, FALSE, FALSE, nullptr);
  if (wake_ == nullptr) return HRESULT_FROM_WIN32(::GetLastError());
  RETURN_FAILED(::MFCreateAttributes(&attributes_, 4));
  RETURN_FAILED(attributes_->SetGUID(MF_DEVICESTREAM_STREAM_CATEGORY,
                                     PINNAME_VIDEO_CAPTURE));
  RETURN_FAILED(attributes_->SetUINT32(MF_DEVICESTREAM_STREAM_ID, kStreamId));
  RETURN_FAILED(attributes_->SetUINT32(MF_DEVICESTREAM_FRAMESERVER_SHARED, 1));
  RETURN_FAILED(attributes_->SetUINT32(MF_DEVICESTREAM_ATTRIBUTE_FRAMESOURCE_TYPES,
                                       MFFrameSourceTypes_Color));
  RETURN_FAILED(::MFCreateEventQueue(&queue_));
  ComPtr<IMFMediaType> types[std::size(kSizes)];
  IMFMediaType* raw[std::size(kSizes)];
  for (size_t i = 0; i < std::size(kSizes); ++i) {
    RETURN_FAILED(MakeType(kSizes[i].width, kSizes[i].height, &types[i]));
    raw[i] = types[i].Get();
  }
  RETURN_FAILED(::MFCreateStreamDescriptor(
      kStreamId, static_cast<DWORD>(std::size(kSizes)), raw, &descriptor_));
  ComPtr<IMFMediaTypeHandler> handler;
  RETURN_FAILED(descriptor_->GetMediaTypeHandler(&handler));
  return handler->SetCurrentMediaType(raw[0]);
}

CameraStream::~CameraStream() {
  JoinWorker();
  if (wake_ != nullptr) ::CloseHandle(wake_);
}

void CameraStream::JoinWorker() {
  {
    std::lock_guard<std::mutex> guard(lock_);
    stop_ = true;
    requests_.clear();
  }
  if (wake_ != nullptr) ::SetEvent(wake_);
  if (worker_.joinable()) worker_.join();
}

HRESULT CameraStream::SetAllocator(IUnknown* allocator) {
  ComPtr<IMFVideoSampleAllocator> a;
  RETURN_FAILED(allocator->QueryInterface(IID_PPV_ARGS(&a)));
  std::lock_guard<std::mutex> guard(lock_);
  if (state_ != MF_STREAM_STATE_STOPPED) return MF_E_INVALIDREQUEST;
  allocator_ = std::move(a);
  return S_OK;
}

HRESULT CameraStream::StartWith(IMFMediaType* type, bool notify) {
  std::lock_guard<std::mutex> control(control_);
  UINT32 width = 0;
  UINT32 height = 0;
  GUID subtype = {};
  RETURN_FAILED(::MFGetAttributeSize(type, MF_MT_FRAME_SIZE, &width, &height));
  RETURN_FAILED(type->GetGUID(MF_MT_SUBTYPE, &subtype));
  bool known = false;
  for (const auto& s : kSizes) {
    known = known || (static_cast<UINT32>(s.width) == width &&
                      static_cast<UINT32>(s.height) == height);
  }
  if (!known || subtype != MFVideoFormat_NV12) return MF_E_INVALIDMEDIATYPE;
  JoinWorker();
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  if (allocator_ == nullptr) {
    RETURN_FAILED(::MFCreateVideoSampleAllocatorEx(IID_PPV_ARGS(&allocator_)));
  }
  if (state_ != MF_STREAM_STATE_STOPPED) allocator_->UninitializeSampleAllocator();
  state_ = MF_STREAM_STATE_STOPPED;
  RETURN_FAILED(allocator_->InitializeSampleAllocator(10, type));
  width_ = static_cast<int>(width);
  height_ = static_cast<int>(height);
  // Alan açılamazsa kamera yine çalışır, siyah görünür.
  if (reader_.frame_event() == nullptr) reader_.Open(share_name_, share_user_);
  reader_.Want(width_, height_);
  if (notify) {
    RETURN_FAILED(queue_->QueueEventParamVar(MEStreamStarted, GUID_NULL, S_OK, nullptr));
  }
  state_ = MF_STREAM_STATE_RUNNING;
  stop_ = false;
  worker_ = std::thread([this] { Run(); });
  return S_OK;
}

HRESULT CameraStream::StopStream(bool notify) {
  std::lock_guard<std::mutex> control(control_);
  JoinWorker();
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  if (state_ == MF_STREAM_STATE_STOPPED) return S_OK;
  state_ = MF_STREAM_STATE_STOPPED;
  reader_.Close();
  if (allocator_ != nullptr) allocator_->UninitializeSampleAllocator();
  if (!notify) return S_OK;
  return queue_->QueueEventParamVar(MEStreamStopped, GUID_NULL, S_OK, nullptr);
}

void CameraStream::ShutdownStream() {
  std::lock_guard<std::mutex> control(control_);
  JoinWorker();
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ != nullptr) queue_->Shutdown();
  queue_ = nullptr;
  reader_.Close();
  if (allocator_ != nullptr && state_ != MF_STREAM_STATE_STOPPED) {
    allocator_->UninitializeSampleAllocator();
  }
  state_ = MF_STREAM_STATE_STOPPED;
  allocator_ = nullptr;
  descriptor_ = nullptr;
  source_ = nullptr;
}

void CameraStream::Run() {
  while (true) {
    ComPtr<IUnknown> token;
    bool have = false;
    {
      std::lock_guard<std::mutex> guard(lock_);
      if (stop_) return;
      if (state_ == MF_STREAM_STATE_RUNNING && !requests_.empty()) {
        token = requests_.front();
        requests_.pop_front();
        have = true;
      }
    }
    if (!have) {
      ::WaitForSingleObject(wake_, INFINITE);
      continue;
    }
    // Yeni kare gelince hemen, gelmezse kRepeatMs sonra.
    if (reader_.frame_event() != nullptr) {
      ::WaitForSingleObject(reader_.frame_event(), kRepeatMs);
    } else {
      ::Sleep(kRepeatMs);
    }
    if (Deliver(token.Get()) == MF_E_SAMPLEALLOCATOR_EMPTY) {
      // Alıcı örnekleri geri vermedi: istek kaybolmaz.
      std::lock_guard<std::mutex> guard(lock_);
      if (stop_) return;
      requests_.push_front(std::move(token));
    }
  }
}

HRESULT CameraStream::Deliver(IUnknown* token) {
  ComPtr<IMFVideoSampleAllocator> allocator;
  int width;
  int height;
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (stop_) return S_OK;
    allocator = allocator_;
    width = width_;
    height = height_;
  }
  ComPtr<IMFSample> sample;
  RETURN_FAILED(allocator->AllocateSample(&sample));
  ComPtr<IMFMediaBuffer> buffer;
  RETURN_FAILED(sample->GetBufferByIndex(0, &buffer));
  ComPtr<IMF2DBuffer2> image;
  RETURN_FAILED(buffer.As(&image));
  BYTE* scan = nullptr;
  BYTE* start = nullptr;
  LONG pitch = 0;
  DWORD length = 0;
  RETURN_FAILED(image->Lock2DSize(MF2DBuffer_LockFlags_Write, &scan, &pitch,
                                  &start, &length));
  const bool fits =
      pitch >= width &&
      static_cast<ULONGLONG>(pitch) * height * 3 / 2 <= length;
  reader_.Want(width, height);
  if (fits && !reader_.Read(width, height, scan, pitch)) {
    FillBlack(scan, pitch, width, height);
  }
  image->Unlock2D();
  if (!fits) return E_UNEXPECTED;
  RETURN_FAILED(sample->SetSampleTime(::MFGetSystemTime()));
  RETURN_FAILED(sample->SetSampleDuration(kFrameTime));
  if (token != nullptr) {
    RETURN_FAILED(sample->SetUnknown(MFSampleExtension_Token, token));
  }
  std::lock_guard<std::mutex> guard(lock_);
  if (stop_ || queue_ == nullptr) return S_OK;
  return queue_->QueueEventParamUnk(MEMediaSample, GUID_NULL, S_OK, sample.Get());
}

STDMETHODIMP CameraStream::BeginGetEvent(IMFAsyncCallback* callback,
                                         IUnknown* state) {
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  return queue_->BeginGetEvent(callback, state);
}

STDMETHODIMP CameraStream::EndGetEvent(IMFAsyncResult* result,
                                       IMFMediaEvent** event) {
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  return queue_->EndGetEvent(result, event);
}

STDMETHODIMP CameraStream::GetEvent(DWORD flags, IMFMediaEvent** event) {
  ComPtr<IMFMediaEventQueue> queue;
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (queue_ == nullptr) return MF_E_SHUTDOWN;
    queue = queue_;
  }
  return queue->GetEvent(flags, event);
}

STDMETHODIMP CameraStream::QueueEvent(MediaEventType type, REFGUID extended,
                                      HRESULT status, const PROPVARIANT* data) {
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  return queue_->QueueEventParamVar(type, extended, status, data);
}

STDMETHODIMP CameraStream::GetMediaSource(IMFMediaSource** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  if (source_ == nullptr) return MF_E_SHUTDOWN;
  ComPtr<IMFMediaSource> s = source_;
  return s.CopyTo(out);
}

STDMETHODIMP CameraStream::GetStreamDescriptor(IMFStreamDescriptor** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  if (descriptor_ == nullptr) return MF_E_SHUTDOWN;
  return descriptor_.CopyTo(out);
}

STDMETHODIMP CameraStream::RequestSample(IUnknown* token) {
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (queue_ == nullptr) return MF_E_SHUTDOWN;
    if (state_ != MF_STREAM_STATE_RUNNING) return MF_E_INVALIDREQUEST;
    requests_.push_back(token);
  }
  ::SetEvent(wake_);
  return S_OK;
}

STDMETHODIMP CameraStream::SetStreamState(MF_STREAM_STATE state) {
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (queue_ == nullptr) return MF_E_SHUTDOWN;
    if (state == state_) return S_OK;
    if (state == MF_STREAM_STATE_PAUSED) {
      if (state_ != MF_STREAM_STATE_RUNNING) return MF_E_INVALID_STATE_TRANSITION;
      state_ = state;
      return S_OK;
    }
    if (state == MF_STREAM_STATE_RUNNING && state_ == MF_STREAM_STATE_PAUSED) {
      state_ = state;
      ::SetEvent(wake_);
      return S_OK;
    }
  }
  if (state == MF_STREAM_STATE_STOPPED) return StopStream(false);
  if (state != MF_STREAM_STATE_RUNNING) return MF_E_INVALID_STATE_TRANSITION;
  // Durmuşken yeniden: seçili türle.
  ComPtr<IMFMediaTypeHandler> handler;
  ComPtr<IMFMediaType> type;
  {
    std::lock_guard<std::mutex> guard(lock_);
    if (descriptor_ == nullptr) return MF_E_SHUTDOWN;
    RETURN_FAILED(descriptor_->GetMediaTypeHandler(&handler));
  }
  RETURN_FAILED(handler->GetCurrentMediaType(&type));
  return StartWith(type.Get(), false);
}

STDMETHODIMP CameraStream::GetStreamState(MF_STREAM_STATE* state) {
  if (state == nullptr) return E_POINTER;
  std::lock_guard<std::mutex> guard(lock_);
  if (queue_ == nullptr) return MF_E_SHUTDOWN;
  *state = state_;
  return S_OK;
}

STDMETHODIMP CameraStream::KsProperty(PKSPROPERTY, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}
STDMETHODIMP CameraStream::KsMethod(PKSMETHOD, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}
STDMETHODIMP CameraStream::KsEvent(PKSEVENT, ULONG, void*, ULONG, ULONG*) {
  return kNoControl;
}
