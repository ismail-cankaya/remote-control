//go:build windows

package screenhelper_test

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/screen"
	"remotecontrol/windows-agent/internal/screen/capture"
	"remotecontrol/windows-agent/internal/screenhelper"
)

// Servisin yöneticisi, gerçek ekran yardımcısı ve gerçek WebRTC alıcısı birlikte. Yalnız Windows'a
// dokunan uçlar (yakalama, masaüstü, giriş) sahtedir.

type desk struct {
	mu     sync.Mutex
	name   string
	secure bool
}

func (d *desk) Current() (string, bool) { d.mu.Lock(); defer d.mu.Unlock(); return d.name, d.secure }
func (d *desk) set(n string, s bool)    { d.mu.Lock(); d.name, d.secure = n, s; d.mu.Unlock() }

type noGate struct{}

func (noGate) ForegroundElevated() bool { return false }
func (noGate) CursorElevated() bool     { return false }

type noInput struct{}

func (noInput) Move(int, int) error                  { return nil }
func (noInput) MoveBy(int, int) error                { return nil }
func (noInput) Button(string, bool) error            { return nil }
func (noInput) Wheel(int, int) error                 { return nil }
func (noInput) Key(uint16, uint16, bool, bool) error { return nil }
func (noInput) Text(string) error                    { return nil }

// video, asleep sürdükçe ekranı kapalı sayar; sonra 30 fps kare yazar.
type video struct{ refusals int }

func (v *video) Run(ctx context.Context, _ capture.Source, _ capture.Quality, _ string, out io.Writer, started func(string)) (string, error) {
	if v.refusals > 0 {
		v.refusals--
		return "", capture.ErrCapture
	}
	head := []byte{0, 0, 0, 1, 0x67, 0x42, 0xe0, 0x1f, 0xda, 0x01, 0x40, 0x16, 0xe8, 0, 0, 0, 1, 0x68, 0xce, 0x3c, 0x80,
		0, 0, 0, 1, 0x65, 0x88, 0x84, 0x00, 0x33, 0xff}
	t := time.NewTicker(screen.FrameDuration)
	defer t.Stop()
	for i := 0; ; i++ {
		f := []byte{0, 0, 0, 1, 0x41, 0x9a, 0x02, byte(i), 0x11}
		if i%30 == 0 {
			f = head
		}
		if _, err := out.Write(f); err != nil {
			return "h264_nvenc", err
		}
		if i == 0 {
			started("h264_nvenc")
		}
		select {
		case <-ctx.Done():
			return "h264_nvenc", nil
		case <-t.C:
		}
	}
}

type launcher struct {
	desk     *desk
	refusals int
}

type proc struct {
	h      *screenhelper.Helper
	cancel context.CancelFunc
	done   chan struct{}
}

func (p *proc) PID() uint32 { return 1 }
func (p *proc) Wait() error { <-p.done; return nil }
func (p *proc) Kill() error { p.cancel(); return nil }
func (p *proc) Close() error {
	p.cancel()
	return nil
}
func (p *proc) Notify(method string, params any) error {
	_, err := p.Call(nil, method, params)
	return err
}
func (p *proc) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	b, _ := json.Marshal(params)
	type answer struct {
		raw json.RawMessage
		err error
	}
	ch := make(chan answer, 1)
	go func() {
		res, perr := p.h.Handle(context.Background(), method, b)
		if perr != nil {
			ch <- answer{err: errors.New(perr.Message)}
			return
		}
		raw, err := json.Marshal(res)
		ch <- answer{raw, err}
	}()
	if ctx == nil {
		ctx = context.Background()
	}
	select {
	case a := <-ch:
		return a.raw, a.err
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

type media struct {
	*ipc.MediaReader
	c io.Closer
}

func (m media) Close() error { return m.c.Close() }

func (l *launcher) LaunchScreen(context.Context, uint32) (*screen.Launched, error) {
	r, w, err := os.Pipe()
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithCancel(context.Background())
	p := &proc{cancel: cancel, done: make(chan struct{})}
	p.h = screenhelper.New(screenhelper.Deps{
		Capture: &video{refusals: l.refusals}, Desktops: l.desk, Gate: noGate{}, Injector: noInput{}, Media: ipc.NewMediaWriter(w),
		Monitors: func() ([]screenhelper.Monitor, error) {
			return []screenhelper.Monitor{{Width: 1920, Height: 1080, Primary: true}}, nil
		},
		SwitchDesktop: func(string) error { return nil },
		Poll:          20 * time.Millisecond, Retry: 50 * time.Millisecond,
	})
	go func() {
		_ = p.h.Run(ctx)
		w.Close()
		close(p.done)
	}()
	return &screen.Launched{Control: p, Media: media{ipc.NewMediaReader(r), r}, Proc: p}, nil
}

type owner struct {
	mu       sync.Mutex
	elevated bool
	events   []string
}

func (o *owner) Name() string { return "Telefon" }
func (o *owner) SendEvent(name string, data any) {
	b, _ := json.Marshal(data)
	o.mu.Lock()
	o.events = append(o.events, name+" "+string(b))
	o.mu.Unlock()
}
func (o *owner) Elevate(context.Context, *string) error {
	o.mu.Lock()
	o.elevated = true
	o.mu.Unlock()
	return nil
}
func (o *owner) Elevated() bool { o.mu.Lock(); defer o.mu.Unlock(); return o.elevated }
func (o *owner) Touch()         {}
func (o *owner) ViewOnly() bool { return false }
func (o *owner) saw(prefix string) bool {
	o.mu.Lock()
	defer o.mu.Unlock()
	for _, e := range o.events {
		if strings.HasPrefix(e, prefix) {
			return true
		}
	}
	return false
}

// watch kumanda gibi bağlanır; her RTP paketinde kanala yazar.
func watch(t *testing.T, m *screen.Manager, o *owner, hide bool) <-chan struct{} {
	t.Helper()
	res, err := m.Start(context.Background(), o, 0, capture.Medium, hide)
	if err != nil {
		t.Fatal(err)
	}
	pc, err := webrtc.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = m.Stop(o); _ = pc.Close() })
	got := make(chan struct{}, 1)
	pc.OnTrack(func(tr *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		for {
			if _, _, err := tr.ReadRTP(); err != nil {
				return
			}
			select {
			case got <- struct{}{}:
			default:
			}
		}
	})
	if err := pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeOffer, SDP: res.SDP}); err != nil {
		t.Fatal(err)
	}
	ans, err := pc.CreateAnswer(nil)
	if err != nil {
		t.Fatal(err)
	}
	gathered := webrtc.GatheringCompletePromise(pc)
	if err := pc.SetLocalDescription(ans); err != nil {
		t.Fatal(err)
	}
	<-gathered
	if err := m.Answer(o, pc.LocalDescription().SDP); err != nil {
		t.Fatal(err)
	}
	return got
}

func TestStreamDeliversVideo(t *testing.T) {
	for _, c := range []struct {
		name             string
		locked, elevated bool
		hide             bool
		refusals         int
	}{
		{name: "normal"},
		{name: "yönetici modu açık", elevated: true},
		{name: "yönetici modu açık, göstergesiz", elevated: true, hide: true},
		{name: "kilitli, yönetici modu açık", locked: true, elevated: true},
		{name: "kilitli, göstergesiz", locked: true, elevated: true, hide: true},
		{name: "ekran kapalı, yönetici modu açık", elevated: true, refusals: 3},
		{name: "kilitli ve ekran kapalı", locked: true, elevated: true, refusals: 3},
	} {
		t.Run(c.name, func(t *testing.T) {
			d := &desk{name: "Default"}
			if c.locked {
				d.set("Winlogon", true)
			}
			m := screen.NewManager(screen.ManagerDeps{
				Launcher: &launcher{desk: d, refusals: c.refusals}, Available: func() bool { return true },
				ConsoleSession: func() (uint32, bool) { return 1, true }, UserHelper: func() screen.UserHelper { return nil },
				AllowHiddenIndicator: func() bool { return true },
			})
			o := &owner{elevated: c.elevated}
			got := watch(t, m, o, c.hide)
			wait := func(when string) {
				t.Helper()
				select {
				case <-got:
				case <-time.After(10 * time.Second):
					t.Fatalf("%s: görüntü gelmedi", when)
				}
			}
			wait("başlangıç")
			if o.saw("screen.elevationRequired") {
				t.Fatal("Yönetici Modu açıkken parola istendi")
			}
			if c.locked { // kilit açılınca görüntü sürer
				d.set("Default", false)
				time.Sleep(200 * time.Millisecond)
				for len(got) > 0 {
					<-got
				}
				wait("kilit açıldıktan sonra")
			}
		})
	}
}

// Kilitli bilgisayarda yetki yayın sürerken gelirse görüntü başlar.
func TestLockedStreamStartsAfterElevation(t *testing.T) {
	d := &desk{name: "Winlogon", secure: true}
	m := screen.NewManager(screen.ManagerDeps{
		Launcher: &launcher{desk: d}, Available: func() bool { return true },
		ConsoleSession: func() (uint32, bool) { return 1, true }, UserHelper: func() screen.UserHelper { return nil },
	})
	o := &owner{}
	got := watch(t, m, o, false)
	for i := 0; !o.saw("screen.elevationRequired"); i++ {
		if i > 100 {
			t.Fatal("parola istenmedi")
		}
		time.Sleep(20 * time.Millisecond)
	}
	select {
	case <-got:
		t.Fatal("onaysız kilit ekranı görüntüsü gitti")
	default:
	}
	if err := m.Elevate(context.Background(), o, nil); err != nil {
		t.Fatal(err)
	}
	select {
	case <-got:
	case <-time.After(10 * time.Second):
		t.Fatal("onaydan sonra görüntü gelmedi")
	}
}
