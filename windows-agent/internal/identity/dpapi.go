package identity

import (
	"unsafe"

	"golang.org/x/sys/windows"
)

// protect, veriyi makine kapsamlı DPAPI ile şifreler: aynı makinedeki her süreç çözebilir,
// başka makineye kopyalanan dosya çözülemez. Dosyanın kendisi secdir DACL'siyle korunur.
func protect(data []byte) ([]byte, error) {
	return dpapi(data, true)
}

func unprotect(data []byte) ([]byte, error) {
	return dpapi(data, false)
}

func dpapi(data []byte, encrypt bool) ([]byte, error) {
	if len(data) == 0 {
		data = []byte{0}
	}
	in := windows.DataBlob{Size: uint32(len(data)), Data: &data[0]}
	var out windows.DataBlob
	flags := uint32(windows.CRYPTPROTECT_UI_FORBIDDEN | windows.CRYPTPROTECT_LOCAL_MACHINE)
	var err error
	if encrypt {
		err = windows.CryptProtectData(&in, nil, nil, 0, nil, flags, &out)
	} else {
		err = windows.CryptUnprotectData(&in, nil, nil, 0, nil, flags, &out)
	}
	if err != nil {
		return nil, err
	}
	defer windows.LocalFree(windows.Handle(unsafe.Pointer(out.Data)))
	return append([]byte(nil), unsafe.Slice(out.Data, out.Size)...), nil
}
