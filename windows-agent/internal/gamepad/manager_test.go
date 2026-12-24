package gamepad

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/pion/webrtc/v4"
)

type fakePad struct {
	slow    time.Duration
	mu      sync.Mutex
	reports []Report
	closed  int
	err     error
	rumble  chan Rumble
}

func (p *fakePad) Submit(r Report) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.err != nil {
		return p.err
	}
	p.reports = append(p.reports, r)
	return nil
}
func (p *fakePad) Player() int           { return 2 }
func (p *fakePad) Rumble() <-chan Rumble { return p.rumble }
func (p *fakePad) Close() error {
	time.Sleep(p.slow)
	p.mu.Lock()
	defer p.mu.Unlock()
	p.closed++
	return nil
}
func (p *fakePad) last() (Report, int) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if len(p.reports) == 0 {
		return Report{}, 0
	}
	return p.reports[len(p.reports)-1], len(p.reports)
}
func (p *fakePad) isClosed() bool { p.mu.Lock(); defer p.mu.Unlock(); return p.closed > 0 }

type fakeBackend struct {
	name     string
	probe    error
	open     error
	slow     time.Duration // Close bu kadar sürer
	block    chan struct{} // doluysa Open bağlam bitene kadar bekler
	mu       sync.Mutex
	pads     []*fakePad
	openings int
}

func (b *fakeBackend) Name() string                { return b.name }
func (b *fakeBackend) Probe(context.Context) error { return b.probe }
func (b *fakeBackend) Open(ctx context.Context) (Pad, error) {
	if b.block != nil {
		close(b.block)
		<-ctx.Done()
		return nil, ctx.Err()
	}
	b.mu.Lock()
	defer b.mu.Unlock()
	b.openings++
	if b.open != nil {
		return nil, b.open
	}
	p := &fakePad{rumble: make(chan Rumble, 1), slow: b.slow}
	b.pads = append(b.pads, p)
	return p, nil
}

type fakeOwner struct {
	id     string
	mu     sync.Mutex
	events []map[string]string
}

func (o *fakeOwner) Name() string     { return "Telefon" }
func (o *fakeOwner) ClientID() string { return o.id }
func (o *fakeOwner) SendEvent(name string, data any) {
	o.mu.Lock()
	defer o.mu.Unlock()
	if name == "gamepad.stopped" {
		o.events = append(o.events, data.(map[string]string))
	}
}
func (o *fakeOwner) reason() string {
	o.mu.Lock()
	defer o.mu.Unlock()
	if len(o.events) == 0 {
		return ""
	}
	return o.events[len(o.events)-1]["reason"]
}

func eventually(t *testing.T, what string, ok func() bool) {
	t.Helper()
	for end := time.Now().Add(5 * time.Second); time.Now().Before(end); time.Sleep(5 * time.Millisecond) {
		if ok() {
			return
		}
	}
	t.Fatalf("olmadı: %s", what)
}

func encodeReport(seq uint32, r Report) []byte {
	b := make([]byte, reportLen)
	b[0], b[1] = wireVersion, typeReport
	le := binary.LittleEndian
	le.PutUint32(b[2:], seq)
	le.PutUint16(b[6:], r.Buttons)
	b[8], b[9] = r.LT, r.RT
	le.PutUint16(b[10:], uint16(r.LX))
	le.PutUint16(b[12:], uint16(r.LY))
	le.PutUint16(b[14:], uint16(r.RX))
	le.PutUint16(b[16:], uint16(r.RY))
	return b
}

// phone, kumandanın WebRTC ucudur.
type phone struct {
	pc *webrtc.PeerConnection
	dc chan *webrtc.DataChannel
	in chan []byte
}

func connectPhone(t *testing.T, m *Manager, o Owner, res StartResult) (*phone, *webrtc.DataChannel) {
	t.Helper()
	pc, err := webrtc.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { pc.Close() })
	ph := &phone{pc: pc, dc: make(chan *webrtc.DataChannel, 1), in: make(chan []byte, 64)}
	pc.OnDataChannel(func(dc *webrtc.DataChannel) {
		dc.OnMessage(func(m webrtc.DataChannelMessage) {
			select {
			case ph.in <- m.Data:
			default:
			}
		})
		dc.OnOpen(func() { ph.dc <- dc })
	})
	if err := pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeOffer, SDP: res.SDP}); err != nil {
		t.Fatal(err)
	}
	ans, err := pc.CreateAnswer(nil)
	if err != nil {
		t.Fatal(err)
	}
	done := webrtc.GatheringCompletePromise(pc)
	if err := pc.SetLocalDescription(ans); err != nil {
		t.Fatal(err)
	}
	<-done
	if err := m.Answer(o, res.GamepadID, pc.LocalDescription().SDP); err != nil {
		t.Fatal(err)
	}
	select {
	case dc := <-ph.dc:
		return ph, dc
	case <-time.After(10 * time.Second):
		t.Fatal("DataChannel açılmadı")
		return nil, nil
	}
}

func TestOverWebRTC(t *testing.T) {
	b := &fakeBackend{name: "viiper"}
	m := NewManager(Deps{Backends: []Backend{b}, Silence: 200 * time.Millisecond, RumbleRepeat: 20 * time.Millisecond})
	defer m.StopAll()
	o := &fakeOwner{id: "a"}
	res, err := m.Start(context.Background(), o)
	if err != nil {
		t.Fatal(err)
	}
	if res.Player == nil || *res.Player != 2 {
		t.Fatalf("oyuncu: %v", res.Player)
	}
	ph, dc := connectPhone(t, m, o, res)
	if dc.Label() != "gamepad" || dc.Ordered() || dc.MaxRetransmits() == nil || *dc.MaxRetransmits() != 0 {
		t.Fatal("kanal sırasız ve yeniden göndermesiz olmalı")
	}
	p := b.pads[0]
	want := Report{Buttons: ButtonA, RT: 200, LX: 1234}
	_ = dc.Send(encodeReport(5, want))
	eventually(t, "durum sürücüye yazılmalı", func() bool { r, _ := p.last(); return r == want })
	eventually(t, "sessizlikte düğmeler bırakılmalı", func() bool { r, n := p.last(); return n > 1 && r == Report{} })
	_ = dc.Send(encodeReport(4, want)) // eski
	_ = dc.Send([]byte{1, 1, 3})       // bozuk
	_ = dc.Send(encodeReport(6, Report{Buttons: ButtonB}))
	eventually(t, "kol sessizlikten sonra sürmeli", func() bool { r, _ := p.last(); return r.Buttons == ButtonB })
	p.mu.Lock()
	n := 0
	for _, r := range p.reports {
		if r == want {
			n++
		}
	}
	p.mu.Unlock()
	if n != 1 {
		t.Fatalf("eski paket işlendi (%d)", n)
	}

	p.rumble <- Rumble{10, 20}
	for i := range 3 { // yinelenir
		select {
		case b := <-ph.in:
			if string(b) != string([]byte{1, 2, 10, 20}) {
				t.Fatalf("titreşim %v", b)
			}
		case <-time.After(2 * time.Second):
			t.Fatalf("titreşim %d gelmedi", i)
		}
	}
	p.rumble <- Rumble{}
	eventually(t, "titreşim durmalı", func() bool {
		b := <-ph.in
		return b[2] == 0 && b[3] == 0
	})

	if err := m.Stop(o, res.GamepadID); err != nil {
		t.Fatal(err)
	}
	if !p.isClosed() || m.Status(context.Background(), "").InUse != 0 {
		t.Fatal("kol çıkarılmadı")
	}
	eventually(t, "olay", func() bool { return o.reason() == "client" })
}

func TestPhoneGoneRemovesPad(t *testing.T) {
	b := &fakeBackend{name: "viiper"}
	m := NewManager(Deps{Backends: []Backend{b}})
	defer m.StopAll()
	o := &fakeOwner{id: "a"}
	res, err := m.Start(context.Background(), o)
	if err != nil {
		t.Fatal(err)
	}
	connectPhone(t, m, o, res)
	other := &fakeOwner{id: "a"}
	m.ConnClosed(other) // aynı kumandanın eski bağlantısı yeni kolu kapatmaz
	if b.pads[0].isClosed() {
		t.Fatal("başka bağlantı kolu kapattı")
	}
	m.ConnClosed(o)
	if !b.pads[0].isClosed() || o.reason() != "" {
		t.Fatal("bağlantı kapanınca kol sessizce çıkmalı")
	}
}

func TestLimitReplaceAndRevoke(t *testing.T) {
	b := &fakeBackend{name: "vigem"}
	m := NewManager(Deps{Backends: []Backend{b}})
	defer m.StopAll()
	ctx := context.Background()
	for i := range MaxPads {
		if _, err := m.Start(ctx, &fakeOwner{id: strconv.Itoa(i)}); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := m.Start(ctx, &fakeOwner{id: "x"}); !errors.Is(err, ErrLimit) {
		t.Fatalf("beşinci kol: %v", err)
	}
	// Yeniden bağlanan kumanda kendi yerini alır.
	if _, err := m.Start(ctx, &fakeOwner{id: "0"}); err != nil {
		t.Fatal(err)
	}
	if !b.pads[0].isClosed() || m.Status(ctx, "x").InUse != MaxPads || m.Status(ctx, "0").InUse != MaxPads-1 {
		t.Fatal("eski kol çıkarılmadı")
	}
	m.RevokeClient("1", "")
	if !b.pads[1].isClosed() {
		t.Fatal("iptal edilen kumandanın kolu kaldı")
	}
	if err := m.Stop(&fakeOwner{id: "2"}, "3"); !errors.Is(err, ErrNotActive) {
		t.Fatal("başka bağlantı kolu durdurabildi")
	}
}

func TestBackendChoice(t *testing.T) {
	ctx := context.Background()
	broken := errors.New("bozuk")
	for _, tc := range []struct {
		name            string
		first, second   error
		driver, backend string
		problem         string
	}{
		{"ikisi de hazır", nil, nil, "ready", "viiper", ""},
		{"yedek", ErrDriverMissing, nil, "ready", "vigem", ""},
		{"bozuksa yedek", broken, nil, "ready", "vigem", ""},
		{"hiçbiri", ErrDriverMissing, ErrDriverMissing, "missing", "", ""},
		{"ağa açık", ErrExposed, ErrDriverMissing, "error", "", "exposed"},
		{"oturum yok", ErrNoSession, ErrDriverMissing, "error", "", "no_session"},
		{"arıza", broken, ErrDriverMissing, "error", "", "failed"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			m := NewManager(Deps{Backends: []Backend{&fakeBackend{name: "viiper", probe: tc.first}, &fakeBackend{name: "vigem", probe: tc.second}}})
			s := m.Status(ctx, "")
			str := func(p *string) string {
				if p == nil {
					return ""
				}
				return *p
			}
			if s.Driver != tc.driver || str(s.Backend) != tc.backend || str(s.Problem) != tc.problem {
				t.Fatalf("%+v %s %s", s, str(s.Backend), str(s.Problem))
			}
			_, err := m.Start(ctx, &fakeOwner{id: "a"})
			if (err == nil) != (tc.driver == "ready") {
				t.Fatalf("Start: %v", err)
			}
			if err != nil && m.Status(ctx, "").InUse != 0 {
				t.Fatal("başarısız kol yer tuttu")
			}
			m.StopAll()
		})
	}
}

// Hazır görünen VIIPER kolu takamazsa (usbip-win2 yok) yedek sürücü denenir.
func TestOpenFallsBack(t *testing.T) {
	broken := errors.New("409")
	second := &fakeBackend{name: "vigem"}
	m := NewManager(Deps{Backends: []Backend{&fakeBackend{name: "viiper", open: broken}, second}})
	defer m.StopAll()
	if _, err := m.Start(context.Background(), &fakeOwner{id: "a"}); err != nil || second.openings != 1 {
		t.Fatalf("yedek denenmedi: %v", err)
	}
	second.open = ErrDriverMissing
	if _, err := m.Start(context.Background(), &fakeOwner{id: "b"}); !errors.Is(err, broken) {
		t.Fatalf("anlamlı hata: %v", err)
	}
}

// Sürücü eski kolu yavaş bırakırken aynı kumanda yeniden açarsa bekler, "dolu" demez.
func TestStartWaitsForClosingPad(t *testing.T) {
	b := &fakeBackend{name: "viiper", slow: 200 * time.Millisecond}
	m := NewManager(Deps{Backends: []Backend{b}})
	defer m.StopAll()
	o := &fakeOwner{id: "a"}
	res, err := m.Start(context.Background(), o)
	if err != nil {
		t.Fatal(err)
	}
	go m.Stop(o, res.GamepadID)
	time.Sleep(50 * time.Millisecond)
	if _, err := m.Start(context.Background(), o); err != nil {
		t.Fatal(err)
	}
	if !b.pads[0].isClosed() {
		t.Fatal("eski kol kapanmadan yenisi açıldı")
	}
}

func TestDriverFailureStopsPad(t *testing.T) {
	b := &fakeBackend{name: "viiper"}
	m := NewManager(Deps{Backends: []Backend{b}})
	defer m.StopAll()
	o := &fakeOwner{id: "a"}
	if _, err := m.Start(context.Background(), o); err != nil {
		t.Fatal(err)
	}
	close(b.pads[0].rumble) // sunucu kapandı
	eventually(t, "kol çıkmalı", func() bool { return b.pads[0].isClosed() && o.reason() == "driver" })

	o2 := &fakeOwner{id: "b"}
	if _, err := m.Start(context.Background(), o2); err != nil {
		t.Fatal(err)
	}
	p := b.pads[1]
	p.mu.Lock()
	p.err = errors.New("yok")
	p.mu.Unlock()
	m.mu.Lock()
	a := m.pads["b"]
	m.mu.Unlock()
	a.onMessage(encodeReport(1, Report{Buttons: ButtonA}))
	eventually(t, "yazma hatasında kol çıkmalı", func() bool { return p.isClosed() && o2.reason() == "driver" })
}

func TestRevokeWhileOpening(t *testing.T) {
	b := &fakeBackend{name: "viiper", block: make(chan struct{})}
	m := NewManager(Deps{Backends: []Backend{b}})
	errc := make(chan error, 1)
	go func() { _, err := m.Start(context.Background(), &fakeOwner{id: "a"}); errc <- err }()
	<-b.block
	m.RevokeClient("a", "")
	select {
	case err := <-errc:
		if err == nil {
			t.Fatal("iptal edilen kumandaya kol açıldı")
		}
	case <-time.After(2 * time.Second):
		t.Fatal("açılış iptal edilmedi")
	}
	if m.Status(context.Background(), "").InUse != 0 {
		t.Fatal("yer kaldı")
	}
}

func TestNoAnswerStopsPad(t *testing.T) {
	b := &fakeBackend{name: "viiper"}
	m := NewManager(Deps{Backends: []Backend{b}, AnswerTimeout: 50 * time.Millisecond})
	o := &fakeOwner{id: "a"}
	res, err := m.Start(context.Background(), o)
	if err != nil {
		t.Fatal(err)
	}
	if err := m.Answer(o, res.GamepadID, "bozuk"); !errors.Is(err, ErrBadSDP) {
		t.Fatal(err)
	}
	eventually(t, "cevapsız kol çıkmalı", func() bool { return b.pads[0].isClosed() && o.reason() == "ice" })
}

func TestSequenceWraps(t *testing.T) {
	for _, tc := range []struct {
		seq, last uint32
		want      bool
	}{{1, 0, true}, {0, 0, false}, {0, 1, false}, {0, 0xFFFFFFFF, true}, {0xFFFFFFFF, 0, false}} {
		if newer(tc.seq, tc.last) != tc.want {
			t.Errorf("newer(%d, %d) != %v", tc.seq, tc.last, tc.want)
		}
	}
}

// TestVectors, rc_core ile ortak ikili vektörleri okur (protocol/vectors/gamepad).
func TestVectors(t *testing.T) {
	dir := filepath.Join("..", "..", "..", "protocol", "vectors", "gamepad.json")
	raw, err := os.ReadFile(dir)
	if err != nil {
		t.Fatal(err)
	}
	var v struct {
		Reports []struct {
			Hex     string `json:"hex"`
			Seq     uint32 `json:"seq"`
			Buttons uint16 `json:"buttons"`
			LT, RT  uint8
			LX, LY  int16
			RX, RY  int16
		} `json:"reports"`
		Invalid []struct {
			Hex string `json:"hex"`
		} `json:"invalid"`
		Rumble []struct {
			Hex          string `json:"hex"`
			Large, Small uint8
		} `json:"rumble"`
	}
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatal(err)
	}
	if len(v.Reports) != 3 || len(v.Invalid) != 5 || len(v.Rumble) != 2 {
		t.Fatalf("vektör sayısı: %d %d %d", len(v.Reports), len(v.Invalid), len(v.Rumble))
	}
	for _, r := range v.Reports {
		seq, got, ok := parseReport(unhex(t, r.Hex))
		if want := (Report{r.Buttons, r.LT, r.RT, r.LX, r.LY, r.RX, r.RY}); !ok || seq != r.Seq || got != want {
			t.Errorf("%s: %v %d %+v", r.Hex, ok, seq, got)
		}
	}
	for _, r := range v.Invalid {
		if _, _, ok := parseReport(unhex(t, r.Hex)); ok {
			t.Errorf("geçersiz kabul edildi: %s", r.Hex)
		}
	}
	for _, r := range v.Rumble {
		if got := encodeRumble(Rumble{r.Large, r.Small}); string(got) != string(unhex(t, r.Hex)) {
			t.Errorf("titreşim %x, beklenen %s", got, r.Hex)
		}
	}
}

func unhex(t *testing.T, s string) []byte {
	t.Helper()
	b := make([]byte, len(s)/2)
	for i := range b {
		n, err := strconv.ParseUint(s[2*i:2*i+2], 16, 8)
		if err != nil {
			t.Fatal(err)
		}
		b[i] = byte(n)
	}
	return b
}

// Bilgisayarda onay sorusu açıkken kol boşta görünür: kolu fareye çeviren bir programla soru
// uzaktan onaylanamasın.
func TestBlockedWhilePrompting(t *testing.T) {
	b := &fakeBackend{name: "viiper"}
	var blocked atomic.Bool
	m := NewManager(Deps{Backends: []Backend{b}, Blocked: blocked.Load})
	defer m.StopAll()
	o := &fakeOwner{id: "a"}
	res, err := m.Start(context.Background(), o)
	if err != nil {
		t.Fatal(err)
	}
	_, dc := connectPhone(t, m, o, res)
	p := b.pads[0]
	_ = dc.Send(encodeReport(1, Report{Buttons: ButtonA}))
	eventually(t, "basıldı", func() bool { r, _ := p.last(); return r.Buttons == ButtonA })
	blocked.Store(true)
	_ = dc.Send(encodeReport(2, Report{Buttons: ButtonA, LX: 500}))
	eventually(t, "bırakıldı", func() bool { r, _ := p.last(); return r == Report{} })
	blocked.Store(false)
	_ = dc.Send(encodeReport(3, Report{Buttons: ButtonB}))
	eventually(t, "sürdü", func() bool { r, _ := p.last(); return r.Buttons == ButtonB })
}
