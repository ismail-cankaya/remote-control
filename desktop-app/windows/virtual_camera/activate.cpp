#include "activate.h"

#include <mfapi.h>

HRESULT CameraActivate::RuntimeClassInitialize() {
  return ::MFCreateAttributes(&attributes_, 4);
}

STDMETHODIMP CameraActivate::ActivateObject(REFIID iid, void** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  std::lock_guard<std::mutex> guard(lock_);
  if (source_ == nullptr) {
    const HRESULT hr = Microsoft::WRL::MakeAndInitialize<CameraSource>(
        &source_, attributes_.Get());
    if (FAILED(hr)) return hr;
  }
  return source_.CopyTo(iid, out);
}

STDMETHODIMP CameraActivate::ShutdownObject() {
  Microsoft::WRL::ComPtr<CameraSource> source;
  {
    std::lock_guard<std::mutex> guard(lock_);
    source = std::move(source_);
  }
  if (source != nullptr) source->Shutdown();
  return S_OK;
}

STDMETHODIMP CameraActivate::DetachObject() {
  std::lock_guard<std::mutex> guard(lock_);
  source_ = nullptr;
  return S_OK;
}
