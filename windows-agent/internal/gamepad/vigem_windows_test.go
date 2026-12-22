package gamepad

import (
	"context"
	"errors"
	"testing"
	"unsafe"
)

func TestVigemLayout(t *testing.T) {
	for name, got := range map[string][2]uintptr{
		"plugin": {unsafe.Sizeof(vigemPlugin{}), 16},
		"submit": {unsafe.Sizeof(vigemSubmit{}), 20},
		"notify": {unsafe.Sizeof(vigemNotify{}), 12},
		"index":  {unsafe.Sizeof(vigemIndex{}), 12},
	} {
		if got[0] != got[1] {
			t.Errorf("%s boyutu %d, beklenen %d", name, got[0], got[1])
		}
	}
	// CTL_CODE(FILE_DEVICE_BUS_EXTENDER, 0x801, METHOD_BUFFERED, FILE_WRITE_DATA)
	if ioctlPlugin != 0x2AA004 {
		t.Errorf("ioctlPlugin = %#x", ioctlPlugin)
	}
}

func TestVigemProbeWithoutDriver(t *testing.T) {
	err := ViGEm{}.Probe(context.Background())
	if err == nil {
		t.Skip("bu PC'de ViGEmBus kurulu")
	}
	if !errors.Is(err, ErrDriverMissing) {
		t.Fatal(err)
	}
}
