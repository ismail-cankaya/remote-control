package bluetooth

import (
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	bthprops       = windows.NewLazySystemDLL("bthprops.cpl")
	procFindRadio  = bthprops.NewProc("BluetoothFindFirstRadio")
	procCloseRadio = bthprops.NewProc("BluetoothFindRadioClose")
)

// RadioOn, açık bir Bluetooth radyosu var mı. Bluetooth'suz Windows'ta kitaplık da olmayabilir.
func RadioOn() bool {
	if procFindRadio.Find() != nil || procCloseRadio.Find() != nil {
		return false
	}
	size := uint32(4) // BLUETOOTH_FIND_RADIO_PARAMS
	var radio windows.Handle
	f, _, _ := procFindRadio.Call(uintptr(unsafe.Pointer(&size)), uintptr(unsafe.Pointer(&radio)))
	if f == 0 {
		return false
	}
	_ = windows.CloseHandle(radio)
	_, _, _ = procCloseRadio.Call(f)
	return true
}
