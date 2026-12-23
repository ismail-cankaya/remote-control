// rc_camera.dll: sanal kameranın COM kaynağı (ADR-0061). Windows'un kamera hizmeti yükler;
// kaydı kurulum programı yazar (installer/remote-control.iss).
#include <windows.h>

#include <wrl/module.h>

#include <new>

#include "activate.h"
#include "camera_ids.h"

using Microsoft::WRL::InProc;
using Microsoft::WRL::Module;

namespace {
class Factory
    : public Microsoft::WRL::RuntimeClass<ClassicCom, IClassFactory> {
 public:
  STDMETHODIMP CreateInstance(IUnknown* outer, REFIID iid, void** out) override {
    if (out == nullptr) return E_POINTER;
    *out = nullptr;
    if (outer != nullptr) return CLASS_E_NOAGGREGATION;
    Microsoft::WRL::ComPtr<CameraActivate> activate;
    const HRESULT hr =
        Microsoft::WRL::MakeAndInitialize<CameraActivate>(&activate);
    return FAILED(hr) ? hr : activate.CopyTo(iid, out);
  }
  STDMETHODIMP LockServer(BOOL lock) override {
    auto& module = Module<InProc>::GetModule();
    if (lock) {
      module.IncrementObjectCount();
    } else {
      module.DecrementObjectCount();
    }
    return S_OK;
  }
};
}  // namespace

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, void*) {
  if (reason == DLL_PROCESS_ATTACH) ::DisableThreadLibraryCalls(module);
  return TRUE;
}

STDAPI DllGetClassObject(REFCLSID clsid, REFIID iid, void** out) {
  if (out == nullptr) return E_POINTER;
  *out = nullptr;
  if (clsid != kCameraClsid) return CLASS_E_CLASSNOTAVAILABLE;
  const auto factory = Microsoft::WRL::Make<Factory>();
  return factory == nullptr ? E_OUTOFMEMORY : factory.CopyTo(iid, out);
}

STDAPI DllCanUnloadNow() {
  return Module<InProc>::GetModule().GetObjectCount() == 0 ? S_OK : S_FALSE;
}
