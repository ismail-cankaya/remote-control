#ifndef VIRTUAL_CAMERA_ACTIVATE_H_
#define VIRTUAL_CAMERA_ACTIVATE_H_

#include <windows.h>

#include <mfidl.h>
#include <mfobjects.h>
#include <wrl/client.h>
#include <wrl/implements.h>

#include <mutex>

#include "media_source.h"

// COM'un verdiği nesne: kamera hizmeti özniteliklerini yazar, sonra kaynağı ister.
class CameraActivate
    : public Microsoft::WRL::RuntimeClass<
          ClassicCom,
          Microsoft::WRL::ChainInterfaces<IMFActivate, IMFAttributes>> {
 public:
  HRESULT RuntimeClassInitialize();

  // IMFActivate
  STDMETHODIMP ActivateObject(REFIID iid, void** out) override;
  STDMETHODIMP ShutdownObject() override;
  STDMETHODIMP DetachObject() override;

  // IMFAttributes: hepsi |attributes_|'a iletilir.
  STDMETHODIMP GetItem(REFGUID k, PROPVARIANT* v) override { return attributes_->GetItem(k, v); }
  STDMETHODIMP GetItemType(REFGUID k, MF_ATTRIBUTE_TYPE* t) override { return attributes_->GetItemType(k, t); }
  STDMETHODIMP CompareItem(REFGUID k, REFPROPVARIANT v, BOOL* r) override { return attributes_->CompareItem(k, v, r); }
  STDMETHODIMP Compare(IMFAttributes* o, MF_ATTRIBUTES_MATCH_TYPE t, BOOL* r) override { return attributes_->Compare(o, t, r); }
  STDMETHODIMP GetUINT32(REFGUID k, UINT32* v) override { return attributes_->GetUINT32(k, v); }
  STDMETHODIMP GetUINT64(REFGUID k, UINT64* v) override { return attributes_->GetUINT64(k, v); }
  STDMETHODIMP GetDouble(REFGUID k, double* v) override { return attributes_->GetDouble(k, v); }
  STDMETHODIMP GetGUID(REFGUID k, GUID* v) override { return attributes_->GetGUID(k, v); }
  STDMETHODIMP GetStringLength(REFGUID k, UINT32* n) override { return attributes_->GetStringLength(k, n); }
  STDMETHODIMP GetString(REFGUID k, LPWSTR v, UINT32 size, UINT32* n) override { return attributes_->GetString(k, v, size, n); }
  STDMETHODIMP GetAllocatedString(REFGUID k, LPWSTR* v, UINT32* n) override { return attributes_->GetAllocatedString(k, v, n); }
  STDMETHODIMP GetBlobSize(REFGUID k, UINT32* n) override { return attributes_->GetBlobSize(k, n); }
  STDMETHODIMP GetBlob(REFGUID k, UINT8* v, UINT32 size, UINT32* n) override { return attributes_->GetBlob(k, v, size, n); }
  STDMETHODIMP GetAllocatedBlob(REFGUID k, UINT8** v, UINT32* n) override { return attributes_->GetAllocatedBlob(k, v, n); }
  STDMETHODIMP GetUnknown(REFGUID k, REFIID iid, void** v) override { return attributes_->GetUnknown(k, iid, v); }
  STDMETHODIMP SetItem(REFGUID k, REFPROPVARIANT v) override { return attributes_->SetItem(k, v); }
  STDMETHODIMP DeleteItem(REFGUID k) override { return attributes_->DeleteItem(k); }
  STDMETHODIMP DeleteAllItems() override { return attributes_->DeleteAllItems(); }
  STDMETHODIMP SetUINT32(REFGUID k, UINT32 v) override { return attributes_->SetUINT32(k, v); }
  STDMETHODIMP SetUINT64(REFGUID k, UINT64 v) override { return attributes_->SetUINT64(k, v); }
  STDMETHODIMP SetDouble(REFGUID k, double v) override { return attributes_->SetDouble(k, v); }
  STDMETHODIMP SetGUID(REFGUID k, REFGUID v) override { return attributes_->SetGUID(k, v); }
  STDMETHODIMP SetString(REFGUID k, LPCWSTR v) override { return attributes_->SetString(k, v); }
  STDMETHODIMP SetBlob(REFGUID k, const UINT8* v, UINT32 n) override { return attributes_->SetBlob(k, v, n); }
  STDMETHODIMP SetUnknown(REFGUID k, IUnknown* v) override { return attributes_->SetUnknown(k, v); }
  STDMETHODIMP LockStore() override { return attributes_->LockStore(); }
  STDMETHODIMP UnlockStore() override { return attributes_->UnlockStore(); }
  STDMETHODIMP GetCount(UINT32* n) override { return attributes_->GetCount(n); }
  STDMETHODIMP GetItemByIndex(UINT32 i, GUID* k, PROPVARIANT* v) override { return attributes_->GetItemByIndex(i, k, v); }
  STDMETHODIMP CopyAllItems(IMFAttributes* o) override { return attributes_->CopyAllItems(o); }

 private:
  std::mutex lock_;
  Microsoft::WRL::ComPtr<IMFAttributes> attributes_;
  Microsoft::WRL::ComPtr<CameraSource> source_;
};

#endif  // VIRTUAL_CAMERA_ACTIVATE_H_
