package support

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"
)

// party, olayları biriktiren sahte uçtur.
type party struct {
	name   string
	mu     sync.Mutex
	events []string // "ad:ayrıntı"
	on     func(name string, data any)
}

func (p *party) Name() string { return p.name }
func (p *party) SendEvent(name string, data any) {
	b, _ := json.Marshal(data)
	var m map[string]any
	_ = json.Unmarshal(b, &m)
	d := ""
	for _, k := range []string{"state", "reason"} {
		if v, ok := m[k].(string); ok {
			d = v
		}
	}
	p.mu.Lock()
	p.events = append(p.events, name+":"+d)
	on := p.on
	p.mu.Unlock()
	if on != nil {
		on(name, data)
	}
}

func (p *party) has(e string) bool {
	p.mu.Lock()
	defer p.mu.Unlock()
	return slices.Contains(p.events, e)
}

// desk, oturum yardımcısının sahtesidir: soru, gösterge ve uygulamanın açılışı.
type desk struct {
	mu        sync.Mutex
	calls     []string
	shown     bool // gösterge ekranda
	media     []string
	ticket    string
	prompting func() bool
	leaked    bool // soru açıkken uzaktan giriş kesik değildi

	answer       chan string // "yes", "audio" (yalnız ses), "no", "timeout", "locked"
	dismissed    chan struct{}
	lost         chan string // watch'ın döneceği neden
	dead         chan struct{}
	indicatorErr error
	openErr      error
	locked       bool
	seconds      []int // göstergenin gösterdiği kalan süreler
	coming       []string
	onOpen       func(ticket string)
	onKill       func()
}

func newDesk() *desk {
	return &desk{answer: make(chan string, 1), dismissed: make(chan struct{}, 1), lost: make(chan string, 1), dead: make(chan struct{})}
}

var errDead = errors.New("yardımcı öldü")

func (d *desk) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	b, _ := json.Marshal(params)
	var p struct {
		Active  bool     `json:"active"`
		Started bool     `json:"started"`
		Media   []string `json:"media"`
		Ticket  string   `json:"ticket"`
		Seconds int      `json:"seconds"`
		Coming  []string `json:"coming"`
	}
	_ = json.Unmarshal(b, &p)
	select {
	case <-d.dead:
		return nil, errDead
	default:
	}
	d.mu.Lock()
	d.calls = append(d.calls, method)
	d.mu.Unlock()
	ok := json.RawMessage(`{}`)
	switch method {
	case "support.confirm":
		if d.prompting != nil && !d.prompting() {
			d.leaked = true
		}
		select {
		case a := <-d.answer:
			switch a {
			case "yes":
				b, _ := json.Marshal(map[string]any{"approved": true, "media": p.Media})
				return b, nil
			case "audio":
				return json.RawMessage(`{"approved":true,"media":["pcMic","adminMic"]}`), nil
			}
			return json.RawMessage(`{"approved":false,"reason":"` + a + `"}`), nil
		case <-d.dismissed:
			return json.RawMessage(`{"approved":false}`), nil
		case <-d.dead:
			return nil, errDead
		}
	case "support.ready":
		return json.Marshal(map[string]bool{"locked": d.locked})
	case "support.dismiss":
		d.dismissed <- struct{}{}
	case "support.indicator":
		if p.Active && d.indicatorErr != nil {
			return nil, d.indicatorErr
		}
		d.mu.Lock()
		d.shown, d.media = p.Active, p.Media
		if p.Active {
			d.seconds = append(d.seconds, p.Seconds)
			if p.Seconds == 5 {
				d.coming = p.Coming
			}
		}
		d.mu.Unlock()
	case "support.open":
		if d.openErr != nil {
			return nil, d.openErr
		}
		d.mu.Lock()
		d.ticket = p.Ticket
		f := d.onOpen
		d.mu.Unlock()
		if f != nil {
			go f(p.Ticket)
		}
	case "support.kill":
		if d.onKill != nil {
			d.onKill()
		}
	case "support.watch":
		select {
		case r := <-d.lost:
			return json.RawMessage(`{"reason":"` + r + `"}`), nil
		case <-d.dead:
			return nil, errDead
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(20 * time.Millisecond):
			return json.RawMessage(`{"reason":""}`), nil
		}
	}
	return ok, nil
}

func (d *desk) visible() bool {
	select {
	case <-d.dead:
		return false
	default:
	}
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.shown
}

func (d *desk) called(method string) bool {
	d.mu.Lock()
	defer d.mu.Unlock()
	return slices.Contains(d.calls, method)
}

// app, masaüstü uygulamasının sahtesidir. Mikrofonu ve kamerayı gerçek uygulama gibi yalnız Join'in
// döndürdüğü listeye göre açar ve bittiğini duyunca kapatır.
type app struct {
	*party
	m    *Manager
	d    *desk
	hung bool

	amu      sync.Mutex
	id       string
	mic      bool
	unshown  bool // gösterge ekranda değilken ortam açıldı
	joinErr  error
	joinDone chan struct{}
}

func newApp(m *Manager, d *desk) *app {
	a := &app{party: &party{name: "PC"}, m: m, d: d, joinDone: make(chan struct{})}
	a.on = func(name string, data any) {
		if name == "support.ended" && !a.hung {
			a.amu.Lock()
			a.mic = false
			a.amu.Unlock()
			m.Left(a, a.id)
		}
	}
	d.onOpen = a.open
	return a
}

func (a *app) open(ticket string) {
	defer close(a.joinDone)
	j, err := a.m.Join(a, ticket)
	a.amu.Lock()
	defer a.amu.Unlock()
	a.joinErr = err
	if err != nil {
		return
	}
	a.id = j.CallID
	if slices.Contains(j.Media, PCMic) || slices.Contains(j.Media, PCCam) {
		a.mic, a.unshown = true, !a.d.visible()
	}
}

func (a *app) micOpen() bool { a.amu.Lock(); defer a.amu.Unlock(); return a.mic }

type record struct {
	mu  sync.Mutex
	all []string
}

func (r *record) add(_ Party, action, result, detail string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.all = append(r.all, action+" "+result+" "+detail)
}

func (r *record) has(s string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()
	return slices.Contains(r.all, s)
}

func setup(t *testing.T, tweak func(*Options)) (*Manager, *desk, *party, *record) {
	t.Helper()
	d, rec := newDesk(), &record{}
	o := Options{Helper: func() Caller { return d }, Record: rec.add,
		JoinTimeout: time.Second, ConnectTimeout: time.Second, LeaveTimeout: 50 * time.Millisecond, Cooldown: time.Hour}
	if tweak != nil {
		tweak(&o)
	}
	m := New(o)
	d.prompting = m.Prompting
	t.Cleanup(func() { m.Stop() })
	return m, d, &party{name: "Telefon"}, rec
}

func eventually(t *testing.T, what string, ok func() bool) {
	t.Helper()
	for deadline := time.Now().Add(5 * time.Second); time.Now().Before(deadline); time.Sleep(2 * time.Millisecond) {
		if ok() {
			return
		}
	}
	t.Fatalf("olmadı: %s", what)
}

const duplex = "v=0\r\no=- 1 1 IN IP4 127.0.0.1\r\ns=-\r\nt=0 0\r\nm=audio 9 UDP/TLS/RTP/SAVPF 111\r\nc=IN IP4 0.0.0.0\r\na=mid:0\r\na=sendrecv\r\n"

func with(dir string) string { return strings.Replace(duplex, "sendrecv", dir, 1) }

// establish görüşmeyi etkin duruma getirir.
func establish(t *testing.T, m *Manager, d *desk, phone *party, media ...Medium) (*app, string) {
	t.Helper()
	a := newApp(m, d)
	id, err := m.Request(phone, "c1", media, false)
	if err != nil {
		t.Fatal(err)
	}
	d.answer <- "yes"
	<-a.joinDone
	if a.joinErr != nil {
		t.Fatal(a.joinErr)
	}
	if err := m.Connected(a, id); err != nil {
		t.Fatal(err)
	}
	eventually(t, "etkin", func() bool { return phone.has("support.state:active") })
	return a, id
}

func TestCall(t *testing.T) {
	m, d, phone, rec := setup(t, nil)
	a, id := establish(t, m, d, phone, PCMic, AdminMic)
	if a.unshown || !a.micOpen() || d.leaked {
		t.Fatalf("gösterge önce açılmalı: %+v leaked=%v", a.unshown, d.leaked)
	}
	if m.Prompting() {
		t.Fatal("soru kapandı")
	}
	if err := m.Answer(phone, id, duplex); !errors.Is(err, ErrNoCall) {
		t.Fatalf("tekliften önce cevap: %v", err)
	}
	if err := m.Offer(a, id, duplex); err != nil {
		t.Fatal(err)
	}
	if err := m.Answer(phone, id, duplex); err != nil {
		t.Fatal(err)
	}
	if !phone.has("support.offer:") || !a.has("support.answer:") {
		t.Fatal("sinyal iletilmedi")
	}
	if _, err := m.Request(&party{name: "Öteki"}, "c2", []Medium{PCMic}, false); !errors.Is(err, ErrBusy) {
		t.Fatalf("ikinci görüşme: %v", err)
	}
	if err := m.End(phone, id, ""); err != nil {
		t.Fatal(err)
	}
	eventually(t, "bitti", func() bool { return !m.Active() })
	if a.micOpen() || d.visible() || !phone.has("support.ended:admin_ended") {
		t.Fatal("kapanmadı")
	}
	if !rec.has("support.accept allowed pcMic,adminMic") || !rec.has("support.end allowed admin_ended") {
		t.Fatalf("günlük: %v", rec.all)
	}
}

func TestNotAccepted(t *testing.T) {
	for _, reason := range []string{"no", "timeout", "locked"} {
		t.Run(reason, func(t *testing.T) {
			m, d, phone, _ := setup(t, nil)
			newApp(m, d)
			if _, err := m.Request(phone, "c1", []Medium{PCMic}, false); err != nil {
				t.Fatal(err)
			}
			d.answer <- reason
			eventually(t, "bitti", func() bool { return !m.Active() })
			want := map[string]string{"no": ReasonRejected, "timeout": ReasonTimeout, "locked": ReasonLocked}[reason]
			if !phone.has("support.ended:" + want) {
				t.Fatalf("olaylar: %v", phone.events)
			}
			if d.called("support.indicator") || d.called("support.open") {
				t.Fatal("kabul edilmeden uygulama açılmamalı")
			}
			_, err := m.Request(phone, "c1", []Medium{PCMic}, false)
			var wait *CooldownError
			if got := errors.As(err, &wait); got != (reason != "locked") {
				t.Fatalf("bekleme: %v", err)
			}
		})
	}
}

// Gösterge olmadan mikrofonun ya da kameranın açılabildiği hiçbir yol yok: göstergenin açılamadığı ya da
// kaybolduğu her durumda görüşme biter ve ortam kapanır.
func TestNoMediaWithoutIndicator(t *testing.T) {
	for _, md := range []Medium{PCMic, PCCam} {
		t.Run(string(md), func(t *testing.T) { testIndicatorFirst(t, md) })
	}
}

func testIndicatorFirst(t *testing.T, md Medium) {
	t.Run("gösterge açılamıyor", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		a := newApp(m, d)
		d.indicatorErr = errors.New("pencere açılamadı")
		id, _ := m.Request(phone, "c1", []Medium{md}, false)
		d.answer <- "yes"
		eventually(t, "bitti", func() bool { return !m.Active() })
		if d.called("support.open") || a.micOpen() || !phone.has("support.ended:"+ReasonIndicatorFailed) {
			t.Fatalf("ortam açılmamalı: %v", d.calls)
		}
		if err := m.Offer(a, id, duplex); !errors.Is(err, ErrNoCall) {
			t.Fatalf("biten görüşme: %v", err)
		}
	})
	t.Run("soru açılamıyor", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		a := newApp(m, d)
		_, _ = m.Request(phone, "c1", []Medium{md}, false)
		close(d.dead)
		eventually(t, "bitti", func() bool { return !m.Active() })
		if a.micOpen() || !phone.has("support.ended:"+ReasonIndicatorFailed) {
			t.Fatal("ortam açılmamalı")
		}
	})
	for _, reason := range []string{ReasonIndicatorLost, ReasonUserEnded, ReasonLocked} {
		t.Run(reason, func(t *testing.T) {
			m, d, phone, _ := setup(t, nil)
			a, _ := establish(t, m, d, phone, md)
			d.lost <- reason
			eventually(t, "bitti", func() bool { return !m.Active() })
			if a.micOpen() || !a.has("support.ended:"+reason) || !phone.has("support.ended:"+reason) {
				t.Fatal("ortam kapanmalı")
			}
		})
	}
	t.Run("yardımcı kapandı", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		a, _ := establish(t, m, d, phone, md)
		close(d.dead)
		eventually(t, "bitti", func() bool { return !m.Active() })
		if a.micOpen() || !phone.has("support.ended:"+ReasonIndicatorLost) {
			t.Fatal("ortam kapanmalı")
		}
	})
	t.Run("bilet tahmin edilemez ve bir kez geçer", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		stranger := &party{name: "Yabancı"}
		if _, err := m.Join(stranger, ""); !errors.Is(err, ErrNoCall) {
			t.Fatal(err)
		}
		_, _ = m.Request(phone, "c1", []Medium{md}, false)
		if _, err := m.Join(stranger, ""); !errors.Is(err, ErrNoCall) {
			t.Fatal(err)
		}
		a := newApp(m, d)
		d.answer <- "yes"
		<-a.joinDone
		if _, err := m.Join(stranger, d.ticket); !errors.Is(err, ErrNoCall) {
			t.Fatal("bilet ikinci kez geçti")
		}
	})
	t.Run("kapanmayan uygulama", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		a, id := establish(t, m, d, phone, md)
		a.hung = true
		shownAtKill := make(chan bool, 1)
		d.onKill = func() {
			shownAtKill <- d.visible()
			m.ConnClosed(a) // süreç kapandı
		}
		_ = m.End(phone, id, "")
		if !<-shownAtKill {
			t.Fatal("ortam kapanmadan gösterge kalkmamalı")
		}
		eventually(t, "bitti", func() bool { return !m.Active() && !d.visible() })
	})
}

func TestCancelWhileAsking(t *testing.T) {
	m, d, phone, _ := setup(t, nil)
	id, _ := m.Request(phone, "c1", []Medium{PCMic}, false)
	eventually(t, "soru", func() bool { return d.called("support.confirm") })
	if !m.Prompting() {
		t.Fatal("soru açık")
	}
	m.ConnClosed(phone)
	eventually(t, "bitti", func() bool { return !m.Active() })
	if m.Prompting() || d.called("support.indicator") {
		t.Fatal("vazgeçilen istek sürmemeli")
	}
	if err := m.End(phone, id, ""); !errors.Is(err, ErrNoCall) {
		t.Fatal(err)
	}
	if _, err := m.Request(phone, "c1", []Medium{PCMic}, false); err != nil {
		t.Fatalf("vazgeçen beklemez: %v", err)
	}
	m.ConnClosed(phone)
}

func TestCloseMedium(t *testing.T) {
	m, d, phone, _ := setup(t, nil)
	a, id := establish(t, m, d, phone, PCMic, AdminMic)
	if err := m.Close(phone, id, PCMic, false); err != nil {
		t.Fatal(err)
	}
	if !a.has("support.media:") || !phone.has("support.media:") {
		t.Fatal("bildirilmedi")
	}
	d.mu.Lock()
	media := slices.Clone(d.media)
	d.mu.Unlock()
	if !slices.Equal(media, []string{"adminMic"}) {
		t.Fatalf("gösterge: %v", media)
	}
	if err := m.Offer(a, id, duplex); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatalf("kapatılan ortam yeniden açılamaz: %v", err)
	}
	if err := m.Close(a, id, AdminMic, false); err != nil {
		t.Fatal(err)
	}
	eventually(t, "son ortamla biter", func() bool { return phone.has("support.ended:user_ended") && !m.Active() })
}

// Bilgisayardaki kişi sesi kabul edip görüntüyü reddedebilir; reddedilen ortam hiçbir uçta açılmaz.
func TestPartialAcceptance(t *testing.T) {
	m, d, phone, rec := setup(t, nil)
	a := newApp(m, d)
	id, err := m.Request(phone, "c1", []Medium{PCMic, PCCam, AdminCam}, false)
	if err != nil {
		t.Fatal(err)
	}
	d.answer <- "audio"
	<-a.joinDone
	d.mu.Lock()
	media := slices.Clone(d.media)
	d.mu.Unlock()
	if !slices.Equal(media, []string{"pcMic"}) || !rec.has("support.accept allowed pcMic") {
		t.Fatalf("yalnız kabul edilen açılmalı: %v %v", media, rec.all)
	}
	if err := m.Offer(a, id, with("sendonly")+videoLine("sendonly")); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatalf("reddedilen kamera teklif edilemez: %v", err)
	}
	if err := m.Offer(a, id, with("sendonly")); err != nil {
		t.Fatal(err)
	}
	if err := m.Answer(phone, id, with("recvonly")+videoLine("sendonly")); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatalf("reddedilen görüntü gönderilemez: %v", err)
	}
	m.ConnClosed(phone)
}

func TestAcceptedButNothingRequested(t *testing.T) {
	m, d, phone, _ := setup(t, nil)
	_, _ = m.Request(phone, "c1", []Medium{PCCam}, false)
	d.answer <- "audio" // istenmeyen ortam kabul edilmiş sayılmaz
	eventually(t, "ret", func() bool { return phone.has("support.ended:rejected") && !m.Active() })
	if d.called("support.indicator") {
		t.Fatal("gösterge açılmamalı")
	}
}

// Açılamayan kamera sesi bitirmez; tek ortamsa görüşme nedeniyle biter.
func TestFailedMedium(t *testing.T) {
	m, d, phone, rec := setup(t, nil)
	a, id := establish(t, m, d, phone, PCMic, PCCam)
	failed := make(chan any, 1)
	phone.on = func(name string, data any) {
		if name == "support.media" {
			failed <- data.(map[string]any)["failed"]
		}
	}
	if err := m.Close(a, id, PCCam, true); err != nil {
		t.Fatal(err)
	}
	if got := <-failed; got != PCCam || !m.Active() || !rec.has("support.close failed pcCam") {
		t.Fatal(got, rec.all)
	}
	if err := m.Close(a, id, PCMic, true); err != nil {
		t.Fatal(err)
	}
	eventually(t, "bitti", func() bool { return phone.has("support.ended:media_failed") && !m.Active() })
}

func TestFailures(t *testing.T) {
	t.Run("uygulama yok", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		d.openErr = errors.New("dosya yok")
		_, _ = m.Request(phone, "c1", []Medium{AdminMic}, false)
		d.answer <- "yes"
		eventually(t, "bitti", func() bool { return phone.has("support.ended:no_app") && !m.Active() && !d.visible() })
	})
	t.Run("uygulama katılmıyor", func(t *testing.T) {
		m, d, phone, _ := setup(t, func(o *Options) { o.JoinTimeout = 50 * time.Millisecond })
		_, _ = m.Request(phone, "c1", []Medium{AdminMic}, false)
		d.answer <- "yes"
		eventually(t, "bitti", func() bool { return phone.has("support.ended:no_app") && !m.Active() })
	})
	t.Run("bağlanamıyor", func(t *testing.T) {
		m, d, phone, _ := setup(t, func(o *Options) { o.ConnectTimeout = 50 * time.Millisecond })
		newApp(m, d)
		_, _ = m.Request(phone, "c1", []Medium{AdminMic}, false)
		d.answer <- "yes"
		eventually(t, "bitti", func() bool { return phone.has("support.ended:connect_failed") && !m.Active() })
	})
	t.Run("uygulama kapandı", func(t *testing.T) {
		m, d, phone, _ := setup(t, nil)
		a, _ := establish(t, m, d, phone, PCMic)
		m.ConnClosed(a)
		eventually(t, "bitti", func() bool { return phone.has("support.ended:app_closed") && !m.Active() })
	})
	t.Run("oturum yok", func(t *testing.T) {
		m, _, phone, _ := setup(t, func(o *Options) { o.Helper = func() Caller { return nil } })
		if _, err := m.Request(phone, "c1", []Medium{PCMic}, false); !errors.Is(err, ErrNoSession) {
			t.Fatal(err)
		}
	})
}

func videoLine(dir string) string {
	return "m=video 9 UDP/TLS/RTP/SAVPF 96\r\nc=IN IP4 0.0.0.0\r\na=mid:1\r\na=" + dir + "\r\n"
}

func TestCheckSDP(t *testing.T) {
	video := duplex + videoLine("recvonly")
	for _, c := range []struct {
		name  string
		sdp   string
		pc    bool
		media []Medium
		want  error
	}{
		{"iki yön", duplex, true, []Medium{PCMic, AdminMic}, nil},
		{"yalnız al", with("sendonly"), true, []Medium{PCMic}, nil},
		{"yalnız al, cevap", with("recvonly"), false, []Medium{PCMic}, nil},
		{"yalnız gönder", with("recvonly"), true, []Medium{AdminMic}, nil},
		{"mikrofon izinsiz", duplex, true, []Medium{AdminMic}, ErrMediaNotAllowed},
		{"yönetici sesi izinsiz", duplex, false, []Medium{PCMic}, ErrMediaNotAllowed},
		{"yön yazılmamış", strings.Replace(duplex, "a=sendrecv\r\n", "", 1), true, []Medium{PCMic}, ErrMediaNotAllowed},
		{"etkisiz", with("inactive"), true, []Medium{PCMic}, nil},
		{"görüntü izinsiz", video, true, []Medium{PCMic, AdminMic}, ErrMediaNotAllowed},
		{"yönetici görüntüsü", video, true, []Medium{PCMic, AdminMic, AdminCam}, nil},
		{"yanlış kamera", video, true, []Medium{PCMic, AdminMic, PCCam}, ErrMediaNotAllowed},
		{"dört ortam", duplex + videoLine("sendrecv"), true, all, nil},
		{"veri kanalı", duplex + strings.Replace(videoLine("sendrecv"), "video", "application", 1), true, all, ErrMediaNotAllowed},
		{"bozuk", "x", true, []Medium{PCMic}, ErrBadSDP},
		{"boş", "", true, []Medium{PCMic}, ErrBadSDP},
		{"büyük", duplex + strings.Repeat("a=x\r\n", maxSDP), true, []Medium{PCMic, AdminMic}, ErrBadSDP},
	} {
		if err := checkSDP(c.sdp, c.pc, c.media); !errors.Is(err, c.want) {
			t.Errorf("%s: %v", c.name, err)
		}
	}
}

func TestParseMedia(t *testing.T) {
	got, err := ParseMedia([]string{"adminCam", "adminMic", "pcCam", "pcMic"})
	if err != nil || !slices.Equal(got, all) {
		t.Fatalf("%v %v", got, err)
	}
	for _, bad := range [][]string{nil, {"x"}, {"pcMic", "x"}, {"pcMic", "pcMic"}} {
		if _, err := ParseMedia(bad); err == nil {
			t.Errorf("%v geçti", bad)
		}
	}
}

// Görüşmeye eklenen her ortam yeniden sorulur; kabul ve gösterge olmadan açılamaz.
func TestAddMedium(t *testing.T) {
	var watched []bool
	m, d, phone, rec := setup(t, func(o *Options) { o.Watched = func(on bool) { watched = append(watched, on) } })
	a, id := establish(t, m, d, phone, PCMic)
	added := make(chan any, 2)
	a.party.mu.Lock()
	ended := a.on
	a.on = func(name string, data any) {
		if name == "support.media" {
			added <- data.(map[string]any)["added"]
			if !d.visible() {
				t.Error("gösterge kapalı")
			}
			return
		}
		ended(name, data)
	}
	a.party.mu.Unlock()
	video := with("sendonly") + videoLine("sendonly")

	if err := m.Add(a, id, []Medium{PCCam}, false); !errors.Is(err, ErrNoCall) {
		t.Fatalf("yalnız yönetici ister: %v", err)
	}
	if err := m.Add(phone, id, []Medium{PCMic, PCCam}, false); !errors.Is(err, ErrBadMedia) {
		t.Fatalf("açık ortam eklenemez: %v", err)
	}
	if err := m.Add(phone, id, []Medium{AdminMic, PCCam}, false); err != nil {
		t.Fatal(err)
	}
	eventually(t, "soru", m.Prompting)
	if err := m.Add(phone, id, []Medium{AdminCam}, false); !errors.Is(err, ErrBusy) {
		t.Fatalf("aynı anda tek soru: %v", err)
	}
	if err := m.Offer(a, id, video); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatalf("kabulden önce açılamaz: %v", err)
	}
	d.answer <- "yes"
	if got := (<-added).([]Medium); !slices.Equal(got, []Medium{AdminMic, PCCam}) {
		t.Fatal(got)
	}
	d.mu.Lock()
	media, leaked := slices.Clone(d.media), d.leaked
	d.mu.Unlock()
	if !slices.Equal(media, []string{"pcMic", "adminMic", "pcCam"}) || leaked || m.Prompting() {
		t.Fatalf("gösterge: %v leaked=%v", media, leaked)
	}
	if err := m.Offer(a, id, video); err != nil {
		t.Fatal(err)
	}
	if !rec.has("support.accept allowed adminMic,pcCam") {
		t.Fatal(rec.all)
	}
	// Kapatılan ortam da ancak yeniden sorularak açılır.
	_ = m.Close(phone, id, PCCam, false)
	<-added
	if err := m.Offer(a, id, video); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatal(err)
	}
	if err := m.Add(phone, id, []Medium{PCCam}, false); err != nil {
		t.Fatal(err)
	}
	d.answer <- "yes"
	<-added
	_ = m.End(phone, id, "")
	eventually(t, "bitti", func() bool { return !m.Active() })
	if !slices.Equal(watched, []bool{true, false}) {
		t.Fatalf("ekran göstergesi: %v", watched)
	}
}

func TestAddDeclined(t *testing.T) {
	m, d, phone, rec := setup(t, nil)
	a, id := establish(t, m, d, phone, PCMic)
	_ = m.Add(phone, id, []Medium{PCCam}, false)
	d.answer <- "no"
	eventually(t, "ret", func() bool { return phone.has("support.addDeclined:rejected") })
	if !m.Active() || a.has("support.media:") || !rec.has("support.add denied rejected") {
		t.Fatalf("ret görüşmeyi bitirmemeli: %v", rec.all)
	}
	if err := m.Offer(a, id, with("sendonly")+videoLine("sendonly")); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatal(err)
	}
	var wait *CooldownError
	if err := m.Add(phone, id, []Medium{PCCam}, false); !errors.As(err, &wait) {
		t.Fatalf("hemen yeniden sorulamaz: %v", err)
	}
}

func TestAddNeedsIndicator(t *testing.T) {
	m, d, phone, _ := setup(t, nil)
	a, id := establish(t, m, d, phone, PCMic)
	d.indicatorErr = errors.New("açılamadı")
	_ = m.Add(phone, id, []Medium{PCCam}, false)
	d.answer <- "yes"
	eventually(t, "bitti", func() bool { return phone.has("support.ended:indicator_lost") && !m.Active() })
	if a.has("support.media:") {
		t.Fatal("göstergesiz ortam açıldı")
	}
}

// Soru açıkken görüşme biterse soru kapanır; ayrıca ret bildirilmez.
func TestEndWhileAdding(t *testing.T) {
	m, d, phone, _ := setup(t, nil)
	_, id := establish(t, m, d, phone, PCMic)
	_ = m.Add(phone, id, []Medium{PCCam}, false)
	eventually(t, "soru", m.Prompting)
	_ = m.End(phone, id, "")
	eventually(t, "bitti", func() bool { return !m.Active() && !m.Prompting() })
	if !d.called("support.dismiss") || phone.has("support.addDeclined:rejected") {
		t.Fatal("soru kapanmalı")
	}
}

// Sormadan başlayan görüşme: soru yok; şerit ve Bitir geri sayım boyunca görünür, bilet ve
// mikrofon ancak sonra gelir.
func TestDirectCall(t *testing.T) {
	m, d, phone, rec := setup(t, func(o *Options) { o.Second = 10 * time.Millisecond })
	a := newApp(m, d)
	id, err := m.Request(phone, "c1", []Medium{PCMic}, true)
	if err != nil {
		t.Fatal(err)
	}
	<-a.joinDone
	d.mu.Lock()
	seconds := slices.Clone(d.seconds)
	d.mu.Unlock()
	if a.joinErr != nil || a.unshown || !slices.Equal(seconds, []int{5, 4, 3, 2, 1, 0}) {
		t.Fatalf("%v, gösterge %v", a.joinErr, seconds)
	}
	if d.called("support.confirm") || !d.called("support.notify") {
		t.Fatal(d.calls)
	}
	if !rec.has("support.direct allowed pcMic") {
		t.Fatalf("günlükte sorulmadığı yazmalı: %v", rec.all)
	}
	_ = m.Connected(a, id)
	eventually(t, "etkin", func() bool { return phone.has("support.state:active") })
}

func TestDirectCallStopsBeforeMedia(t *testing.T) {
	for _, reason := range []string{ReasonUserEnded, ReasonLocked, ReasonIndicatorLost} {
		t.Run(reason, func(t *testing.T) {
			m, d, phone, _ := setup(t, func(o *Options) { o.Second = time.Hour })
			a := newApp(m, d)
			_, _ = m.Request(phone, "c1", []Medium{PCMic, PCCam}, true)
			eventually(t, "geri sayım", d.visible)
			d.lost <- reason
			eventually(t, "bitti", func() bool { return !m.Active() })
			if d.called("support.open") || a.micOpen() || d.visible() || !phone.has("support.ended:"+reason) {
				t.Fatalf("geri sayımda biten görüşme açılmamalı: %v", d.calls)
			}
			_, err := m.Request(phone, "c1", []Medium{PCMic}, true)
			var wait *CooldownError
			if got := errors.As(err, &wait); got != (reason == ReasonUserEnded) {
				t.Fatalf("Bitir'den sonra beklenmeli: %v", err)
			}
		})
	}
	for name, c := range map[string]struct {
		set  func(*desk)
		want string
	}{
		"kilitli":                 {func(d *desk) { d.locked = true }, ReasonLocked},
		"gösterge açılamıyor":     {func(d *desk) { d.indicatorErr = errors.New("x") }, ReasonIndicatorFailed},
		"yardımcı yanıt vermiyor": {func(d *desk) { close(d.dead) }, ReasonIndicatorFailed},
	} {
		t.Run(name, func(t *testing.T) {
			m, d, phone, _ := setup(t, nil)
			newApp(m, d)
			c.set(d)
			_, _ = m.Request(phone, "c1", []Medium{PCMic}, true)
			eventually(t, "bitti", func() bool { return !m.Active() })
			if d.called("support.open") || !phone.has("support.ended:"+c.want) {
				t.Fatalf("%v %v", d.calls, phone.events)
			}
		})
	}
}

// Sormadan ekleme: geri sayım bitene dek ortam ne teklif edilebilir ne de göstergede açık görünür.
func TestAddDirect(t *testing.T) {
	m, d, phone, rec := setup(t, func(o *Options) { o.Second = 30 * time.Millisecond })
	a, id := establish(t, m, d, phone, PCMic)
	video := with("sendonly") + videoLine("sendonly")
	if err := m.Add(phone, id, []Medium{PCCam}, true); err != nil {
		t.Fatal(err)
	}
	eventually(t, "geri sayım", func() bool { d.mu.Lock(); defer d.mu.Unlock(); return slices.Equal(d.coming, []string{"pcCam"}) })
	d.mu.Lock()
	media := slices.Clone(d.media)
	d.mu.Unlock()
	if slices.Contains(media, "pcCam") || a.has("support.media:") {
		t.Fatalf("kamera erken: %v", media)
	}
	if err := m.Offer(a, id, video); !errors.Is(err, ErrMediaNotAllowed) {
		t.Fatalf("geri sayımda açılamaz: %v", err)
	}
	eventually(t, "eklendi", func() bool { return a.has("support.media:") })
	d.mu.Lock()
	media = slices.Clone(d.media)
	d.mu.Unlock()
	if !slices.Equal(media, []string{"pcMic", "pcCam"}) || !rec.has("support.addDirect allowed pcCam") {
		t.Fatalf("%v %v", media, rec.all)
	}
	if err := m.Offer(a, id, video); err != nil {
		t.Fatal(err)
	}
	if !m.Active() {
		t.Fatal("görüşme sürmeli")
	}
}

func TestEndWhileAddingDirect(t *testing.T) {
	m, d, phone, _ := setup(t, func(o *Options) { o.Second = time.Hour })
	a, id := establish(t, m, d, phone, PCMic)
	_ = m.Add(phone, id, []Medium{PCCam}, true)
	eventually(t, "geri sayım", func() bool { d.mu.Lock(); defer d.mu.Unlock(); return len(d.coming) > 0 })
	d.lost <- ReasonUserEnded
	eventually(t, "bitti", func() bool { return !m.Active() })
	if a.has("support.media:") || !phone.has("support.ended:user_ended") {
		t.Fatal("kamera açılmamalı")
	}
}
