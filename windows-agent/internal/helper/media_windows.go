//go:build windows

package helper

import (
	"errors"
	"fmt"
	"runtime"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

// Windows medya oturumları (GlobalSystemMediaTransportControlsSessionManager). WinRT
// arayüzleri vtable sırasıyla çağrılır; sıralar Windows SDK 10.0.26100 windows.media.control.h'den.

var (
	combase                    = windows.NewLazySystemDLL("combase.dll")
	procRoGetActivationFactory = combase.NewProc("RoGetActivationFactory")
	procCreateString           = combase.NewProc("WindowsCreateString")
	procDeleteString           = combase.NewProc("WindowsDeleteString")
	procStringBuffer           = combase.NewProc("WindowsGetStringRawBuffer")
	procStreamOver             = windows.NewLazySystemDLL("shcore.dll").NewProc("CreateStreamOverRandomAccessStream")

	iidMediaManagerStatics = mustGUID("{2050C4EE-11A0-57DE-AED7-C97C70338245}")
	iidAsyncInfo           = mustGUID("{00000036-0000-0000-C000-000000000046}")
	iidStream              = mustGUID("{0000000C-0000-0000-C000-000000000046}")
)

const (
	mediaManagerClass = "Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager"

	// vtable sıraları (IUnknown 0-2, IInspectable 3-5 dahil)
	unkQueryInterface = 0
	asyncStatus       = 7
	asyncCancel       = 9
	asyncGetResults   = 8
	managerRequest    = 6
	managerCurrent    = 6

	sessionApp      = 6
	sessionProps    = 7
	sessionTimeline = 8
	sessionPlayback = 9
	sessionPlay     = 10
	sessionPause    = 11
	sessionNext     = 16
	sessionPrevious = 17
	sessionSeek     = 24

	propsTitle     = 6
	propsArtist    = 9
	propsAlbum     = 10
	propsThumbnail = 15

	playbackControls = 6
	playbackStatus   = 7
	playbackRate     = 10

	controlPlay     = 6
	controlPause    = 7
	controlNext     = 12
	controlPrevious = 13
	controlSeek     = 20

	timelineStart    = 6
	timelineEnd      = 7
	timelinePosition = 10
	timelineUpdated  = 11

	refValue   = 6
	refOpen    = 6
	streamRead = 3

	statusPlaying = 4
	statusPaused  = 5

	mediaAsyncTimeout = 1500 * time.Millisecond
	// winTicks, 1601-01-01 ile 1970-01-01 arası (100 ns).
	winTicks = 116444736000000000
)

// get, tek çıktı göstericili bir yöntemi çağırır. Gösterici ancak çağrı satırında uintptr'a
// çevrilir: arada yığın taşınırsa eski adrese yazılmaz.
func (o *comObj) get(idx int, out unsafe.Pointer) error {
	r, _, _ := syscall.SyscallN(o.vtbl[idx], uintptr(unsafe.Pointer(o)), uintptr(out))
	return hresult(r)
}

func hresult(r uintptr) error {
	if int32(r) < 0 {
		return fmt.Errorf("HRESULT %#x", uint32(r))
	}
	return nil
}

func (o *comObj) query(iid *windows.GUID) (*comObj, error) {
	var out *comObj
	r, _, _ := syscall.SyscallN(o.vtbl[unkQueryInterface], uintptr(unsafe.Pointer(o)), uintptr(unsafe.Pointer(iid)), uintptr(unsafe.Pointer(&out)))
	return out, hresult(r)
}

func (o *comObj) flag(idx int) bool {
	var b byte
	return o.get(idx, unsafe.Pointer(&b)) == nil && b != 0
}

func (o *comObj) ticks(idx int) int64 {
	var v int64
	if o.get(idx, unsafe.Pointer(&v)) != nil {
		return 0
	}
	return v
}

func (o *comObj) text(idx int) string {
	var h uintptr
	if o.get(idx, unsafe.Pointer(&h)) != nil || h == 0 {
		return ""
	}
	defer procDeleteString.Call(h)
	var n uint32
	p, _, _ := procStringBuffer.Call(h, uintptr(unsafe.Pointer(&n)))
	if p == 0 || n == 0 {
		return ""
	}
	return windows.UTF16ToString(unsafe.Slice(*(**uint16)(unsafe.Pointer(&p)), n))
}

// await eşzamansız işlemi bekler; süre dolarsa iptal eder. Sonuç işlemin GetResults'ından
// out'a yazılır. op her durumda bırakılır.
func await(op *comObj, out unsafe.Pointer) error {
	defer op.release()
	info, err := op.query(&iidAsyncInfo)
	if err != nil {
		return err
	}
	defer info.release()
	deadline := time.Now().Add(mediaAsyncTimeout)
	for {
		var st int32
		if err := info.get(asyncStatus, unsafe.Pointer(&st)); err != nil {
			return err
		}
		switch st {
		case 1:
			return op.get(asyncGetResults, out)
		case 0:
			if time.Now().After(deadline) {
				_ = info.call(asyncCancel)
				return errors.New("oynatıcı zamanında yanıt vermedi")
			}
			time.Sleep(2 * time.Millisecond)
		default:
			return fmt.Errorf("işlem tamamlanmadı (durum %d)", st)
		}
	}
}

// WindowsMedia medya oturumlarına tek, kilitli bir OS iş parçacığından erişir.
type WindowsMedia struct {
	jobs    chan func()
	manager *comObj // yalnız iş parçacığında
}

func NewWindowsMedia() *WindowsMedia {
	m := &WindowsMedia{jobs: make(chan func())}
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		_ = windows.CoInitializeEx(0, windows.COINIT_MULTITHREADED)
		defer windows.CoUninitialize()
		for job := range m.jobs {
			job()
		}
		m.manager.release()
	}()
	return m
}

func (m *WindowsMedia) Close() { close(m.jobs) }

func (m *WindowsMedia) do(fn func(session *comObj) error) error {
	errc := make(chan error, 1)
	m.jobs <- func() { errc <- m.withSession(fn) }
	return <-errc
}

func (m *WindowsMedia) withSession(fn func(session *comObj) error) error {
	if m.manager == nil {
		mgr, err := requestManager()
		if err != nil {
			return fmt.Errorf("medya oturumları: %w", err)
		}
		m.manager = mgr
	}
	var s *comObj
	if err := m.manager.get(managerCurrent, unsafe.Pointer(&s)); err != nil {
		// Hizmet yeniden başlamış olabilir: sonraki istek yeni yönetici alır.
		m.manager.release()
		m.manager = nil
		return err
	}
	if s == nil {
		return ErrNoMedia
	}
	defer s.release()
	return fn(s)
}

func requestManager() (*comObj, error) {
	name, err := windows.UTF16FromString(mediaManagerClass)
	if err != nil {
		return nil, err
	}
	if err := procRoGetActivationFactory.Find(); err != nil {
		return nil, err
	}
	var hs uintptr
	r, _, _ := procCreateString.Call(uintptr(unsafe.Pointer(&name[0])), uintptr(len(name)-1), uintptr(unsafe.Pointer(&hs)))
	if err := hresult(r); err != nil {
		return nil, err
	}
	defer procDeleteString.Call(hs)
	var factory *comObj
	r, _, _ = procRoGetActivationFactory.Call(hs, uintptr(unsafe.Pointer(&iidMediaManagerStatics)), uintptr(unsafe.Pointer(&factory)))
	if err := hresult(r); err != nil {
		return nil, err
	}
	defer factory.release()
	var op, mgr *comObj
	if err := factory.get(managerRequest, unsafe.Pointer(&op)); err != nil {
		return nil, err
	}
	if err := await(op, unsafe.Pointer(&mgr)); err != nil {
		return nil, err
	}
	if mgr == nil {
		return nil, errors.New("yönetici verilmedi")
	}
	return mgr, nil
}

func (m *WindowsMedia) Now(withArt func(MediaInfo) bool) (info MediaInfo, art []byte, err error) {
	err = m.do(func(s *comObj) error {
		var op, props *comObj
		if err := s.get(sessionProps, unsafe.Pointer(&op)); err != nil {
			return err
		}
		if err := await(op, unsafe.Pointer(&props)); err != nil {
			return err
		}
		if props == nil {
			return ErrNoMedia
		}
		defer props.release()
		info = MediaInfo{
			App: s.text(sessionApp), Title: props.text(propsTitle), Artist: props.text(propsArtist),
			Album: props.text(propsAlbum), Status: "stopped",
		}
		rate := readPlayback(s, &info)
		readTimeline(s, &info, rate)
		if withArt(info) {
			art = readThumbnail(props) // kapak yoksa kart kapaksız görünür
		}
		return nil
	})
	return info, art, err
}

func readPlayback(s *comObj, info *MediaInfo) (rate float64) {
	rate = 1
	var pb *comObj
	if s.get(sessionPlayback, unsafe.Pointer(&pb)) != nil || pb == nil {
		return rate
	}
	defer pb.release()
	var st int32
	_ = pb.get(playbackStatus, unsafe.Pointer(&st))
	switch st {
	case statusPlaying:
		info.Status = "playing"
	case statusPaused:
		info.Status = "paused"
	}
	var ref *comObj
	if pb.get(playbackRate, unsafe.Pointer(&ref)) == nil && ref != nil {
		var v float64
		if ref.get(refValue, unsafe.Pointer(&v)) == nil && v > 0 {
			rate = v
		}
		ref.release()
	}
	var c *comObj
	if pb.get(playbackControls, unsafe.Pointer(&c)) == nil && c != nil {
		info.Controls = MediaControls{
			Play: c.flag(controlPlay), Pause: c.flag(controlPause), Next: c.flag(controlNext),
			Previous: c.flag(controlPrevious), Seek: c.flag(controlSeek),
		}
		c.release()
	}
	return rate
}

func readTimeline(s *comObj, info *MediaInfo, rate float64) {
	var t *comObj
	if s.get(sessionTimeline, unsafe.Pointer(&t)) != nil || t == nil {
		info.Controls.Seek = false
		return
	}
	defer t.release()
	start := t.ticks(timelineStart)
	info.Duration = max(0, time.Duration(t.ticks(timelineEnd)-start)*100)
	updated := time.Unix(0, 0)
	if v := t.ticks(timelineUpdated); v > winTicks {
		updated = time.Unix(0, (v-winTicks)*100)
	}
	info.Position = livePosition(time.Duration(t.ticks(timelinePosition)-start)*100, info.Duration, updated,
		time.Now(), rate, info.Status == "playing")
	if info.Duration == 0 { // canlı yayın ya da süresini bildirmeyen oynatıcı
		info.Position, info.Controls.Seek = 0, false
	}
}

func readThumbnail(props *comObj) []byte {
	var ref, op, ras, stream *comObj
	if props.get(propsThumbnail, unsafe.Pointer(&ref)) != nil || ref == nil {
		return nil
	}
	defer ref.release()
	if ref.get(refOpen, unsafe.Pointer(&op)) != nil || await(op, unsafe.Pointer(&ras)) != nil || ras == nil {
		return nil
	}
	defer ras.release()
	r, _, _ := procStreamOver.Call(uintptr(unsafe.Pointer(ras)), uintptr(unsafe.Pointer(&iidStream)), uintptr(unsafe.Pointer(&stream)))
	if hresult(r) != nil || stream == nil {
		return nil
	}
	defer stream.release()
	var out []byte
	buf := make([]byte, 64<<10)
	for {
		var n uint32
		r, _, _ := syscall.SyscallN(stream.vtbl[streamRead], uintptr(unsafe.Pointer(stream)), uintptr(unsafe.Pointer(&buf[0])),
			uintptr(len(buf)), uintptr(unsafe.Pointer(&n)))
		if hresult(r) != nil || len(out)+int(n) > maxArtSource {
			return nil
		}
		if n == 0 {
			return out
		}
		out = append(out, buf[:n]...)
	}
}

func (m *WindowsMedia) Control(action string, position time.Duration) error {
	return m.do(func(s *comObj) error {
		var op *comObj
		var err error
		switch action {
		case "play":
			err = s.get(sessionPlay, unsafe.Pointer(&op))
		case "pause":
			err = s.get(sessionPause, unsafe.Pointer(&op))
		case "next":
			err = s.get(sessionNext, unsafe.Pointer(&op))
		case "previous":
			err = s.get(sessionPrevious, unsafe.Pointer(&op))
		case "seek":
			var t *comObj
			if err := s.get(sessionTimeline, unsafe.Pointer(&t)); err != nil {
				return err
			}
			if t == nil {
				return ErrMediaRefused
			}
			ticks := t.ticks(timelineStart) + int64(position/100)
			t.release()
			r, _, _ := syscall.SyscallN(s.vtbl[sessionSeek], uintptr(unsafe.Pointer(s)), uintptr(ticks), uintptr(unsafe.Pointer(&op)))
			err = hresult(r)
		default:
			return fmt.Errorf("bilinmeyen işlem %q", action)
		}
		if err != nil {
			return err
		}
		if op == nil {
			return ErrMediaRefused
		}
		var ok byte
		if err := await(op, unsafe.Pointer(&ok)); err != nil {
			return err
		}
		if ok == 0 {
			return ErrMediaRefused
		}
		return nil
	})
}
