//go:build windows

package sas

import (
	"errors"
	"fmt"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

const (
	policyKey   = `SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System`
	policyValue = "SoftwareSASGeneration"
	// policyDefault: değer yokken Windows yalnız erişilebilirlik uygulamalarına izin verir.
	policyDefault = 2
)

// RegistryPolicy, HKLM'deki gerçek ilkedir. Yazmak yönetici/SYSTEM yetkisi ister.
type RegistryPolicy struct{}

// Get ilkeyi okur; değer yoksa Windows'un varsayılanını döner.
func (RegistryPolicy) Get() (uint32, error) {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE, policyKey, registry.QUERY_VALUE)
	if err != nil {
		return 0, fmt.Errorf("SAS ilkesi açılamadı: %w", err)
	}
	defer k.Close()
	v, _, err := k.GetIntegerValue(policyValue)
	if errors.Is(err, registry.ErrNotExist) {
		return policyDefault, nil
	}
	if err != nil {
		return 0, fmt.Errorf("SAS ilkesi okunamadı: %w", err)
	}
	return uint32(v), nil
}

// Set ilkeyi yazar; varsayılana dönüşte değeri siler.
func (RegistryPolicy) Set(v uint32) error {
	k, err := registry.OpenKey(registry.LOCAL_MACHINE, policyKey, registry.SET_VALUE)
	if err != nil {
		return fmt.Errorf("SAS ilkesi açılamadı: %w", err)
	}
	defer k.Close()
	if v == policyDefault {
		if err := k.DeleteValue(policyValue); err != nil && !errors.Is(err, registry.ErrNotExist) {
			return fmt.Errorf("SAS ilkesi silinemedi: %w", err)
		}
		return nil
	}
	if err := k.SetDWordValue(policyValue, v); err != nil {
		return fmt.Errorf("SAS ilkesi yazılamadı: %w", err)
	}
	return nil
}

var procSendSAS = windows.NewLazySystemDLL("sas.dll").NewProc("SendSAS")

// Send konsol oturumuna Ctrl+Alt+Del gönderir; yalnız SYSTEM servisinden çalışır. Windows
// sonuç bildirmez: ilke kapalıysa sessizce hiçbir şey olmaz.
func Send() error {
	if err := procSendSAS.Find(); err != nil {
		return fmt.Errorf("SendSAS: %w", err)
	}
	_, _, _ = procSendSAS.Call(0) // AsUser = FALSE
	return nil
}
