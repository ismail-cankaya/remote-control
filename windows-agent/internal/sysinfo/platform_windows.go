//go:build windows

package sysinfo

import (
	"unsafe"

	"golang.org/x/sys/windows"
)

var procGetSystemPowerStatus = windows.NewLazySystemDLL("kernel32.dll").NewProc("GetSystemPowerStatus")

type systemPowerStatus struct {
	ACLineStatus        byte
	BatteryFlag         byte
	BatteryLifePercent  byte
	SystemStatusFlag    byte
	BatteryLifeTime     uint32
	BatteryFullLifeTime uint32
}

const (
	batteryFlagCharging  = 8
	batteryFlagNoBattery = 128
	batteryFlagUnknown   = 255
)

// battery pil yoksa veya durumu bilinmiyorsa nil döndürür.
func battery() *Battery {
	var s systemPowerStatus
	if r, _, _ := procGetSystemPowerStatus.Call(uintptr(unsafe.Pointer(&s))); r == 0 {
		return nil
	}
	if s.BatteryFlag == batteryFlagUnknown || s.BatteryFlag&batteryFlagNoBattery != 0 || s.BatteryLifePercent > 100 {
		return nil
	}
	return &Battery{Percent: int(s.BatteryLifePercent), Charging: s.BatteryFlag&batteryFlagCharging != 0}
}

func volumeLabel(mount string) string {
	root, err := windows.UTF16PtrFromString(mount + `\`)
	if err != nil {
		return ""
	}
	buf := make([]uint16, windows.MAX_PATH+1)
	if err := windows.GetVolumeInformation(root, &buf[0], uint32(len(buf)), nil, nil, nil, nil, 0); err != nil {
		return ""
	}
	return windows.UTF16ToString(buf)
}
