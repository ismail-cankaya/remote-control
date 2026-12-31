package sharedtime

import (
	"context"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
)

const today = "2026-12-31"

// pc sahte bilgisayardır: motoru yalnız kendi süresini ve öbüründen gelenleri tutar.
type pc struct {
	*Service
	t    *testing.T
	db   *db.DB
	srv  *httptest.Server
	self Peer
	now  time.Time

	mu    sync.Mutex
	used  int
	peers []digitalbalance.Use
	found string
	finds int
}

func newPC(t *testing.T, name string) *pc {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	p := &pc{t: t, db: d, now: time.Unix(1_800_000_000, 0)}
	p.srv = httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { p.ServeHTTP(w, r) }))
	t.Cleanup(p.srv.Close)
	host, port, _ := net.SplitHostPort(p.srv.Listener.Addr().String())
	n, _ := strconv.Atoi(port)
	sum := sha256.Sum256(p.srv.Certificate().Raw)
	p.self = Peer{ID: name, Name: strings.ToUpper(name), Host: host, Port: n, Fingerprint: hex.EncodeToString(sum[:])}
	p.open()
	return p
}

func (p *pc) open() {
	p.t.Helper()
	var err error
	p.Service, err = Open(Options{DB: p.db, Now: func() time.Time { return p.now },
		Self:  func() (Peer, error) { return p.self, nil },
		Known: func(sid string) bool { return sid == "kid" },
		Find: func(context.Context, string) (string, int, error) {
			p.finds++
			host, port, err := net.SplitHostPort(p.found)
			n, _ := strconv.Atoi(port)
			return host, n, err
		},
		Exchange: func(_ context.Context, peers []digitalbalance.Use) ([]digitalbalance.Use, error) {
			p.mu.Lock()
			defer p.mu.Unlock()
			p.peers = peers
			if len(peers) == 0 {
				return nil, nil
			}
			return []digitalbalance.Use{{SID: "kid", Day: today, UsedSeconds: p.used}}, nil
		}})
	if err != nil {
		p.t.Fatal(err)
	}
}

func (p *pc) away() int {
	p.mu.Lock()
	defer p.mu.Unlock()
	n := 0
	for _, u := range p.peers {
		n += u.UsedSeconds
	}
	return n
}

func link(p Peer) Link {
	return Link{ID: strings.Repeat("a", 32), SID: "kid", Key: base64.StdEncoding.EncodeToString(make([]byte, 32)), Peer: p}
}

func pair(t *testing.T) (a, b *pc) {
	t.Helper()
	a, b = newPC(t, "a"), newPC(t, "b")
	for p, o := range map[*pc]*pc{a: b, b: a} {
		if err := p.Add(link(o.self)); err != nil {
			t.Fatal(err)
		}
	}
	return a, b
}

func TestBothSidesLearn(t *testing.T) {
	a, b := pair(t)
	a.used, b.used = 600, 1200
	a.round(t.Context()) // tek yön yeter
	if a.away() != 1200 || b.away() != 600 {
		t.Fatalf("a %d, b %d", a.away(), b.away())
	}
	if a.Links()[0].Seen.IsZero() || b.Links()[0].Seen.IsZero() {
		t.Fatal("son görülme yazılmadı")
	}
	// Öbür bilgisayar kapanınca ve bu ajan yeniden başlayınca son süre durur.
	b.srv.Close()
	a.open()
	a.round(t.Context())
	if a.away() != 1200 {
		t.Fatalf("son süre unutuldu: %d", a.away())
	}
}

func TestRemoveReachesPeer(t *testing.T) {
	a, b := pair(t)
	if err := a.Remove(strings.Repeat("a", 32)); err != nil {
		t.Fatal(err)
	}
	for end := time.Now().Add(5 * time.Second); len(b.Links()) > 0; time.Sleep(10 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatal("öbür taraf öğrenmedi")
		}
	}
	// Haber ulaşmadıysa ilk bildirimde öğrenir.
	if err := b.Add(link(a.self)); err != nil {
		t.Fatal(err)
	}
	b.round(t.Context())
	if len(b.Links()) != 1 {
		t.Fatal("öbür tarafta henüz kurulmamış bağ düştü")
	}
	if err := a.Add(link(b.self)); err != nil {
		t.Fatal(err)
	}
	b.round(t.Context())
	if _, err := a.drop(strings.Repeat("a", 32)); err != nil { // haber gitmeden
		t.Fatal(err)
	}
	b.round(t.Context())
	if len(b.Links()) != 0 {
		t.Fatal("kalkmış bağ duruyor")
	}
	if err := a.Remove("yok"); err != ErrNone {
		t.Fatal(err)
	}
}

func TestStrangers(t *testing.T) {
	a, b := pair(t)
	b.used = 1200
	good := link(b.self)
	bad := good
	bad.Key = base64.StdEncoding.EncodeToString([]byte(strings.Repeat("x", 32)))
	if _, err := post(t.Context(), bad, report{ID: good.ID, Day: today, Used: 9}); err == nil {
		t.Fatal("yanlış anahtar geçti")
	}
	if _, err := post(t.Context(), bad, report{ID: good.ID, Gone: true}); err == nil || len(b.Links()) != 1 {
		t.Fatal("yanlış anahtar bağı kaldırdı")
	}
	for _, r := range []report{{ID: good.ID, Day: "dün"}, {ID: good.ID, Day: today, Used: -1}, {ID: good.ID, Day: today, Used: maxDay + 1}, {ID: "x", Day: today}} {
		if _, err := post(t.Context(), good, r); err == nil {
			t.Errorf("geçersiz bildirim geçti: %+v", r)
		}
	}
	if b.away() != 0 {
		t.Fatal("yabancının süresi sayıldı")
	}
	// Adreste başka bilgisayar varsa anahtar gönderilmez.
	other := good
	other.Peer.Fingerprint = strings.Repeat("0", 64)
	if _, err := post(t.Context(), other, report{ID: good.ID, Day: today, Used: 9}); !errors.Is(err, errOther) || b.away() != 0 {
		t.Fatalf("sertifika denetlenmedi: %v", err)
	}
	// Adresi değişen bilgisayar ağda aranır.
	c := newPC(t, "c")
	c.srv.Close()
	a.links[0].Peer.Host, a.links[0].Peer.Port = c.self.Host, c.self.Port
	a.found = b.srv.Listener.Addr().String()
	a.round(t.Context())
	if a.away() != 1200 || a.Links()[0].Peer.Port != b.self.Port {
		t.Fatalf("yeni adres bulunmadı: %d", a.away())
	}
	b.srv.Close()
	a.round(t.Context())
	a.round(t.Context())
	if a.finds != 1 {
		t.Fatalf("%d arama; findEvery'de bir olmalı", a.finds)
	}
}

func TestAddChecks(t *testing.T) {
	a, b := newPC(t, "a"), newPC(t, "b")
	for name, f := range map[string]func(*Link){
		"kimlik":     func(l *Link) { l.ID = "A" },
		"anahtar":    func(l *Link) { l.Key = "YQ==" },
		"kendisi":    func(l *Link) { l.Peer.ID = "a" },
		"hesap":      func(l *Link) { l.SID = "yok" },
		"adres":      func(l *Link) { l.Peer.Host = "ornek.com" },
		"parmak izi": func(l *Link) { l.Peer.Fingerprint = "" },
	} {
		l := link(b.self)
		f(&l)
		if err := a.Add(l); err != ErrInvalid {
			t.Errorf("%s: %v", name, err)
		}
	}
	first, again := link(b.self), link(b.self)
	again.ID = strings.Repeat("b", 32)
	if a.Add(first) != nil || a.Add(again) != nil || len(a.Links()) != 1 {
		t.Fatalf("yinelenen bağ eskisinin yerine geçmeli: %+v", a.Links())
	}
}
