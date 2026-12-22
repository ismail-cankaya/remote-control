package gamepad

import (
	"context"
	"errors"
	"fmt"
	"runtime"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

// ViGEmBus'ın kullanıcı kipi arayüzü (MIT lisanslı ViGEmClient BusShared.h'teki tanımlar).
var vigemInterface = windows.GUID{Data1: 0x96E42B22, Data2: 0xF5E9, Data3: 0x42F8, Data4: [8]byte{0xB0, 0x43, 0xED, 0x0F, 0x93, 0x2F, 0x01, 0x4F}}

const (
	vigemVersion    = 1
	vigemMaxTargets = 16
	vigemTimeout    = 5 * time.Second

	fileRead  = 1
	fileWrite = 2
)

func vigemIoctl(fn, access uint32) uint32 {
	const busExtender = 0x2A // FILE_DEVICE_BUS_EXTENDER, METHOD_BUFFERED
	return busExtender<<16 | access<<14 | (0x801+fn)<<2
}

var (
	ioctlPlugin       = vigemIoctl(0x000, fileWrite)
	ioctlUnplug       = vigemIoctl(0x001, fileWrite)
	ioctlCheckVersion = vigemIoctl(0x002, fileWrite)
	ioctlWaitReady    = vigemIoctl(0x003, fileWrite)
	ioctlNotification = vigemIoctl(0x200, fileRead|fileWrite)
	ioctlSubmit       = vigemIoctl(0x201, fileWrite)
	ioctlUserIndex    = vigemIoctl(0x206, fileRead|fileWrite)
)

type (
	vigemSerial struct{ Size, Value uint32 }
	vigemPlugin struct {
		Size, Serial, TargetType uint32
		Vendor, Product          uint16
	}
	vigemSubmit struct {
		Size, Serial   uint32
		Buttons        uint16
		LT, RT         uint8
		LX, LY, RX, RY int16
	}
	vigemNotify struct {
		Size, Serial      uint32
		Large, Small, Led uint8
	}
	vigemIndex struct{ Size, Serial, Index uint32 }
)

// ViGEm, bakımı bitmiş ama yaygın ViGEmBus sürücüsüdür; yedek yol (ADR-0040 §5).
type ViGEm struct{}

func (ViGEm) Name() string { return "vigem" }

func (ViGEm) Probe(context.Context) error {
	h, err := vigemOpen()
	if err != nil {
		return err
	}
	return windows.CloseHandle(h)
}

func vigemOpen() (windows.Handle, error) {
	paths, err := windows.CM_Get_Device_Interface_List("", &vigemInterface, windows.CM_GET_DEVICE_INTERFACE_LIST_PRESENT)
	if err != nil || len(paths) == 0 || paths[0] == "" {
		return 0, ErrDriverMissing
	}
	name, err := windows.UTF16PtrFromString(paths[0])
	if err != nil {
		return 0, err
	}
	h, err := windows.CreateFile(name, windows.GENERIC_READ|windows.GENERIC_WRITE, windows.FILE_SHARE_READ|windows.FILE_SHARE_WRITE,
		nil, windows.OPEN_EXISTING, windows.FILE_ATTRIBUTE_NORMAL|windows.FILE_FLAG_OVERLAPPED, 0)
	if err != nil {
		return 0, fmt.Errorf("gamepad: ViGEmBus açılamadı: %w", err)
	}
	v := vigemSerial{Size: 8, Value: vigemVersion}
	if err := vigemCall(h, ioctlCheckVersion, &v, false, vigemTimeout); err != nil {
		windows.CloseHandle(h)
		return 0, fmt.Errorf("gamepad: ViGEmBus sürümü uyumsuz: %w", err)
	}
	return h, nil
}

// vigemCall isteği bekler; süre dolarsa (0: sınırsız) iptal eder. Sürücü tampona iş bitene kadar
// yazabildiği için iptalden sonra da tamamlanması beklenir.
func vigemCall[T any](h windows.Handle, code uint32, v *T, out bool, timeout time.Duration) error {
	ev, err := windows.CreateEvent(nil, 1, 0, nil)
	if err != nil {
		return err
	}
	defer windows.CloseHandle(ev)
	ov := &windows.Overlapped{HEvent: ev}
	// İş sürerken tamponlar yerinde kalmalı: yığın büyürse sürücü yanlış belleğe yazardı.
	var pin runtime.Pinner
	defer pin.Unpin()
	pin.Pin(v)
	pin.Pin(ov)
	size := uint32(unsafe.Sizeof(*v))
	in := (*byte)(unsafe.Pointer(v))
	var outBuf *byte
	var outSize, done uint32
	if out {
		outBuf, outSize = in, size
	}
	err = windows.DeviceIoControl(h, code, in, size, outBuf, outSize, &done, ov)
	if err == nil || !errors.Is(err, windows.ERROR_IO_PENDING) {
		return err
	}
	if timeout > 0 {
		if s, _ := windows.WaitForSingleObject(ev, uint32(timeout.Milliseconds())); s == uint32(windows.WAIT_TIMEOUT) {
			_ = windows.CancelIoEx(h, ov)
		}
	}
	return windows.GetOverlappedResult(h, ov, &done, true)
}

func (ViGEm) Open(ctx context.Context) (Pad, error) {
	h, err := vigemOpen()
	if err != nil {
		return nil, err
	}
	p := &vigemPad{h: h, rumble: make(chan Rumble, 1), done: make(chan struct{})}
	err = errors.New("gamepad: ViGEmBus'ta boş yer yok")
	for serial := uint32(1); serial <= vigemMaxTargets && ctx.Err() == nil; serial++ {
		req := vigemPlugin{Serial: serial, Vendor: 0x045E, Product: 0x028E} // TargetType 0: Xbox 360
		req.Size = uint32(unsafe.Sizeof(req))
		if e := vigemCall(h, ioctlPlugin, &req, false, vigemTimeout); e == nil {
			p.serial = serial
			break
		} else {
			err = fmt.Errorf("gamepad: ViGEmBus kolu takamadı: %w", e)
		}
	}
	if p.serial == 0 {
		windows.CloseHandle(h)
		return nil, errors.Join(ctx.Err(), err)
	}
	wait := vigemSerial{Size: 8, Value: p.serial}
	// 1.17 öncesi sürücü bu isteği tanımaz; kol yine de takılıdır.
	if e := vigemCall(h, ioctlWaitReady, &wait, false, vigemTimeout); e != nil && !errors.Is(e, windows.ERROR_INVALID_PARAMETER) {
		p.unplug()
		windows.CloseHandle(h)
		return nil, fmt.Errorf("gamepad: ViGEmBus kolu hazır olmadı: %w", e)
	}
	idx := vigemIndex{Size: 12, Serial: p.serial}
	if vigemCall(h, ioctlUserIndex, &idx, true, vigemTimeout) == nil && idx.Index < MaxPads {
		p.player = int(idx.Index) + 1
	}
	go p.notify()
	return p, nil
}

type vigemPad struct {
	h      windows.Handle
	serial uint32
	player int
	rumble chan Rumble
	done   chan struct{} // notify bitti

	mu     sync.Mutex
	closed bool
}

func (p *vigemPad) Player() int           { return p.player }
func (p *vigemPad) Rumble() <-chan Rumble { return p.rumble }

func (p *vigemPad) notify() {
	defer close(p.done)
	defer close(p.rumble)
	for {
		n := vigemNotify{Serial: p.serial}
		n.Size = uint32(unsafe.Sizeof(n))
		if err := vigemCall(p.h, ioctlNotification, &n, true, 0); err != nil {
			return // kol çıkarıldı ya da sürücü kaldırıldı
		}
		offerRumble(p.rumble, Rumble{Large: n.Large, Small: n.Small})
	}
}

func (p *vigemPad) Submit(r Report) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.closed {
		return errors.New("gamepad: kol kapalı")
	}
	req := vigemSubmit{Serial: p.serial, Buttons: r.Buttons, LT: r.LT, RT: r.RT, LX: r.LX, LY: r.LY, RX: r.RX, RY: r.RY}
	req.Size = uint32(unsafe.Sizeof(req))
	return vigemCall(p.h, ioctlSubmit, &req, false, time.Second)
}

func (p *vigemPad) unplug() error {
	req := vigemSerial{Size: 8, Value: p.serial}
	return vigemCall(p.h, ioctlUnplug, &req, false, vigemTimeout)
}

// Close kolu çıkarır; bekleyen titreşim isteği bitmeden tutamaç kapanmaz.
func (p *vigemPad) Close() error {
	p.mu.Lock()
	if p.closed {
		p.mu.Unlock()
		return nil
	}
	p.closed = true
	err := p.unplug()
	p.mu.Unlock()
	for waiting := true; waiting; {
		_ = windows.CancelIoEx(p.h, nil)
		select {
		case <-p.done:
			waiting = false
		case <-time.After(50 * time.Millisecond): // istek iptalden hemen sonra yenilenmiş olabilir
		}
	}
	return errors.Join(err, windows.CloseHandle(p.h))
}
