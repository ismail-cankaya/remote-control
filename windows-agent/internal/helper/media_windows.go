//go:build windows

package helper

import (
	"context"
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
	artReadTimeout    = 5 * time.Second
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
	if op == nil {
		return errors.New("işlem başlamadı")
	}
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

// WindowsMedia medya oturumlarına erişir. Kapak ayrı iş parçacığında okunur: akışı oynatıcı
// verir ve okuması süresiz takılabilir.
type WindowsMedia struct{ main, art *mediaThread }

func NewWindowsMedia() *WindowsMedia {
	return &WindowsMedia{main: newMediaThread(), art: newMediaThread()}
}

// Close, süren kapak okumasını beklemez.
func (m *WindowsMedia) Close() {
	close(m.main.done)
	close(m.art.done)
}

// mediaThread, COM çağrılarının yapıldığı tek, kilitli OS iş parçacığıdır.
type mediaThread struct {
	jobs    chan func()
	done    chan struct{}
	manager *comObj // yalnız iş parçacığında
}

func newMediaThread() *mediaThread {
	m := &mediaThread{jobs: make(chan func()), done: make(chan struct{})}
	go func() {
		runtime.LockOSThread()
		defer runtime.UnlockOSThread()
		_ = windows.CoInitializeEx(0, windows.COINIT_MULTITHREADED)
		defer windows.CoUninitialize()
		for {
			select {
			case job := <-m.jobs:
				job()
			case <-m.done:
				m.manager.release()
				return
			}
		}
	}()
	return m
}

var errMediaClosed = errors.New("medya oturumları kapandı")

// onSession fn'i iş parçacığında çalıştırır. Sıradayken ctx biterse fn hiç çalışmaz.
func onSession[T any](ctx context.Context, m *mediaThread, fn func(session *comObj) (T, error)) (T, error) {
	type result struct {
		v   T
		err error
	}
	var zero T
	out := make(chan result, 1)
	job := func() {
		var r result
		r.err = m.withSession(func(s *comObj) (err error) {
			if err = ctx.Err(); err == nil { // yöneticiyi beklerken süre dolmuş olabilir
				r.v, err = fn(s)
			}
			return err
		})
		out <- r
	}
	select {
	case m.jobs <- job:
	case <-ctx.Done():
		return zero, ctx.Err()
	case <-m.done:
		return zero, errMediaClosed
	}
	select {
	case r := <-out:
		return r.v, r.err
	case <-ctx.Done():
		return zero, ctx.Err()
	}
}

func (m *mediaThread) withSession(fn func(session *comObj) error) error {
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

func (m *WindowsMedia) Now(ctx context.Context) (MediaInfo, error) {
	return onSession(ctx, m.main, func(s *comObj) (MediaInfo, error) {
		info, props, err := readProps(s)
		if err != nil {
			return info, err
		}
		props.release()
		rate := readPlayback(s, &info)
		readTimeline(s, &info, rate)
		return info, nil
	})
}

func (m *WindowsMedia) Art() (MediaInfo, []byte, error) {
	type art struct {
		info MediaInfo
		raw  []byte
	}
	a, err := onSession(context.Background(), m.art, func(s *comObj) (art, error) {
		info, props, err := readProps(s)
		if err != nil {
			return art{}, err
		}
		defer props.release()
		raw, err := readThumbnail(props)
		return art{info, raw}, err
	})
	return a.info, a.raw, err
}

// readProps başarılıysa props'u çağıran bırakır.
func readProps(s *comObj) (info MediaInfo, props *comObj, err error) {
	var op *comObj
	if err := s.get(sessionProps, unsafe.Pointer(&op)); err != nil {
		return info, nil, err
	}
	if err := await(op, unsafe.Pointer(&props)); err != nil {
		return info, nil, err
	}
	if props == nil {
		return info, nil, ErrNoMedia
	}
	return MediaInfo{
		App: s.text(sessionApp), Title: props.text(propsTitle), Artist: props.text(propsArtist),
		Album: props.text(propsAlbum), Status: "stopped",
	}, props, nil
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

// readThumbnail: kapak yoksa nil, nil.
func readThumbnail(props *comObj) ([]byte, error) {
	var ref, op, ras, stream *comObj
	if err := props.get(propsThumbnail, unsafe.Pointer(&ref)); err != nil || ref == nil {
		return nil, err
	}
	defer ref.release()
	if err := ref.get(refOpen, unsafe.Pointer(&op)); err != nil {
		return nil, err
	}
	if err := await(op, unsafe.Pointer(&ras)); err != nil || ras == nil {
		return nil, err
	}
	defer ras.release()
	r, _, _ := procStreamOver.Call(uintptr(unsafe.Pointer(ras)), uintptr(unsafe.Pointer(&iidStream)), uintptr(unsafe.Pointer(&stream)))
	if err := hresult(r); err != nil || stream == nil {
		return nil, err
	}
	defer stream.release()
	var out []byte
	buf := make([]byte, 64<<10)
	deadline := time.Now().Add(artReadTimeout)
	for {
		var n uint32
		r, _, _ := syscall.SyscallN(stream.vtbl[streamRead], uintptr(unsafe.Pointer(stream)), uintptr(unsafe.Pointer(&buf[0])),
			uintptr(len(buf)), uintptr(unsafe.Pointer(&n)))
		if err := hresult(r); err != nil {
			return nil, err
		}
		if n == 0 {
			return out, nil
		}
		if len(out)+int(n) > maxArtSource {
			return nil, nil // çok büyük kapak yok sayılır
		}
		if time.Now().After(deadline) {
			return nil, errors.New("kapak zamanında okunamadı")
		}
		out = append(out, buf[:n]...)
	}
}

func (m *WindowsMedia) Control(ctx context.Context, action string, position time.Duration) error {
	_, err := onSession(ctx, m.main, func(s *comObj) (struct{}, error) {
		return struct{}{}, controlSession(s, action, position)
	})
	return err
}

func controlSession(s *comObj, action string, position time.Duration) error {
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
	var ok byte
	if err := await(op, unsafe.Pointer(&ok)); err != nil {
		return err
	}
	if ok == 0 {
		return ErrMediaRefused
	}
	return nil
}
