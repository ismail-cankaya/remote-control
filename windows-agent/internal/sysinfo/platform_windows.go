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
	return &Battery{Percent: int(s.BatteryLifePercent), Charging: s.BatteryFlag&batteryFlagCharging != 0, OnAC: s.ACLineStatus == 1}
}

// Power anlık pil durumudur; pil yoksa nil.
func Power() *Battery { return battery() }

// FixedDisks yalnız sabit disklerdir: takılan bellekler, CD ve bağlı görüntüler "dolu" uyarısı vermesin.
func FixedDisks() []Disk {
	var out []Disk
	mask, err := windows.GetLogicalDrives()
	if err != nil {
		return nil
	}
	for i := range 26 {
		if mask&(1<<i) == 0 {
			continue
		}
		mount := string(rune('A'+i)) + ":"
		root, _ := windows.UTF16PtrFromString(mount + `\`)
		if windows.GetDriveType(root) != windows.DRIVE_FIXED {
			continue
		}
		var free, total uint64
		if windows.GetDiskFreeSpaceEx(root, nil, &total, &free) != nil || total == 0 {
			continue
		}
		out = append(out, Disk{Mount: mount, Label: volumeLabel(mount), TotalBytes: total, FreeBytes: free})
	}
	return out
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
