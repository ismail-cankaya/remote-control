// Package sharedtime, aynı kişinin iki bilgisayarda geçirdiği süreyi tek günlük süreden düşürür
// (ADR-0112). Kumanda iki bilgisayarı birbirine tanıtır; sonra ajanlar yalnız o kişinin bugünkü
// süresini aralarında bildirir. Sayan ve uygulayan yine her bilgisayarın kendi motorudur.
package sharedtime

import (
	"context"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"regexp"
	"slices"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
)

const (
	// Path, ajanların birbirine süre bildirdiği yoldur.
	Path = "/balance/shared"

	// every: süre bu sıklıkta bildirilir.
	every = 30 * time.Second
	// findEvery: ulaşılamayan bilgisayar yerel ağda en çok bu sıklıkta aranır.
	findEvery = 2 * time.Minute
	timeout   = 10 * time.Second
	maxLinks  = 10
	maxName   = 100
	maxDay    = 25 * 60 * 60 // saniye; digitalbalance sözleşmesindeki sınır
)

var (
	// ErrInvalid: istek geçersiz ya da hesap yok.
	ErrInvalid = errors.New("sharedtime: geçersiz bağ")
	// ErrTooMany: en çok maxLinks bağ olur.
	ErrTooMany = errors.New("sharedtime: çok fazla bağ")
	// ErrNone: bağ yok.
	ErrNone = errors.New("sharedtime: bağ yok")

	// errGone: öbür bilgisayarda bağ kaldırılmış.
	errGone = errors.New("sharedtime: öbür tarafta kaldırılmış")

	linkID = regexp.MustCompile(`^[0-9a-f]{32}$`)
	finger = regexp.MustCompile(`^[0-9a-f]{64}$`)
)

// Peer, bağlı bilgisayardır.
type Peer struct {
	ID          string `json:"id"`
	Name        string `json:"name"`
	Host        string `json:"host"`
	Port        int    `json:"port"`
	Fingerprint string `json:"fingerprint"` // TLS sertifikasının SHA-256'sı, küçük harf hex
}

func (p Peer) valid() bool {
	return p.ID != "" && len(p.ID) <= maxName && p.Name != "" && len(p.Name) <= maxName &&
		net.ParseIP(p.Host) != nil && p.Port > 0 && p.Port < 1<<16 && finger.MatchString(p.Fingerprint)
}

// Link, bu bilgisayardaki bir hesabı öbür bilgisayardakine bağlar. İki tarafta kimliği ve anahtarı
// aynıdır; anahtarı kumanda üretir.
type Link struct {
	ID   string `json:"id"`
	SID  string `json:"sid"`
	Key  string `json:"key"` // 32 bayt, base64
	Peer Peer   `json:"peer"`

	// Use öbür bilgisayarın bildirdiği son süre, Seen bildirdiği andır.
	Use  digitalbalance.Use `json:"-"`
	Seen time.Time          `json:"-"`

	tried time.Time // son arama
}

// Options hizmetin bağımlılıklarıdır.
type Options struct {
	DB *db.DB
	// Self bu bilgisayardır.
	Self func() (Peer, error)
	// Exchange öbür bilgisayarların sürelerini motora verir, buradakileri döner.
	Exchange func(ctx context.Context, peers []digitalbalance.Use) ([]digitalbalance.Use, error)
	// Known: hesap bu bilgisayarda var.
	Known func(sid string) bool
	// Find bilgisayarı yerel ağda arar; nil olabilir.
	Find func(ctx context.Context, id string) (host string, port int, err error)
	// Changed bağlar değişince çağrılır; nil olabilir.
	Changed func()
	Log     *slog.Logger
	Now     func() time.Time
}

// Service bağları saklar ve süreleri bildirir.
type Service struct {
	o    Options
	kick chan struct{}

	mu    sync.Mutex
	links []*Link
}

// Open tabloyu kurar ve bağları okur.
func Open(o Options) (*Service, error) {
	if o.Log == nil {
		o.Log = slog.New(slog.DiscardHandler)
	}
	if o.Now == nil {
		o.Now = time.Now
	}
	if o.Changed == nil {
		o.Changed = func() {}
	}
	s := &Service{o: o, kick: make(chan struct{}, 1)}
	if err := o.DB.Migrate("sharedtime", schema...); err != nil {
		return nil, err
	}
	var err error
	s.links, err = load(o.DB)
	return s, err
}

// Self bu bilgisayarın öbürüne tanıtılacak hâlidir.
func (s *Service) Self() (Peer, error) { return s.o.Self() }

// Links bağların kopyasıdır.
func (s *Service) Links() []Link {
	s.mu.Lock()
	defer s.mu.Unlock()
	out := make([]Link, 0, len(s.links))
	for _, l := range s.links {
		out = append(out, *l)
	}
	return out
}

// Add bağı ekler. Aynı hesapla aynı bilgisayarın eski bağının yerine geçer: yarım kalan ekleme
// yinelenebilir.
func (s *Service) Add(l Link) error {
	self, err := s.o.Self()
	if err != nil {
		return err
	}
	key, kerr := base64.StdEncoding.DecodeString(l.Key)
	if !linkID.MatchString(l.ID) || kerr != nil || len(key) != 32 || !l.Peer.valid() || l.Peer.ID == self.ID || !s.o.Known(l.SID) {
		return ErrInvalid
	}
	l.Use, l.Seen, l.tried = digitalbalance.Use{}, time.Time{}, time.Time{}
	s.mu.Lock()
	next := slices.DeleteFunc(slices.Clone(s.links), func(x *Link) bool { return x.ID == l.ID || x.SID == l.SID && x.Peer.ID == l.Peer.ID })
	if len(next) >= maxLinks {
		s.mu.Unlock()
		return ErrTooMany
	}
	next = append(next, &l)
	if err = save(s.o.DB, next); err == nil {
		s.links = next
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return err
}

// Remove bağı kaldırır ve öbür bilgisayara haber verir. Ulaşılamazsa o, ilk bildiriminde öğrenir.
func (s *Service) Remove(id string) error {
	l, err := s.drop(id)
	if err != nil {
		return err
	}
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		defer cancel()
		if _, err := post(ctx, l, report{ID: l.ID, Gone: true}); err != nil && !errors.Is(err, errGone) {
			s.o.Log.Info("ortak sürenin kaldırıldığı öbür bilgisayara bildirilemedi", "err", err)
		}
	}()
	return nil
}

func (s *Service) drop(id string) (Link, error) {
	s.mu.Lock()
	i := slices.IndexFunc(s.links, func(x *Link) bool { return x.ID == id })
	if i < 0 {
		s.mu.Unlock()
		return Link{}, ErrNone
	}
	l := *s.links[i]
	next := slices.Delete(slices.Clone(s.links), i, i+1)
	err := save(s.o.DB, next)
	if err == nil {
		s.links = next
	}
	s.mu.Unlock()
	if err == nil {
		s.changed()
	}
	return l, err
}

// changed yeni bağları motora hemen verir.
func (s *Service) changed() {
	s.Kick()
	s.o.Changed()
}

// Kick süreleri beklemeden bildirir (motor geldi, bağ değişti).
func (s *Service) Kick() {
	select {
	case s.kick <- struct{}{}:
	default:
	}
}

// Run ctx bitene kadar süreleri bildirir.
func (s *Service) Run(ctx context.Context) {
	t := time.NewTicker(every)
	defer t.Stop()
	for {
		s.round(ctx)
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		case <-s.kick:
		}
	}
}

// local öbür bilgisayarların sürelerini motora verir ve buradakileri hesaba göre döner.
func (s *Service) local(ctx context.Context) (map[string]digitalbalance.Use, error) {
	peers := []digitalbalance.Use{}
	for _, l := range s.Links() {
		u := l.Use
		u.SID, u.Peer, u.Name = l.SID, l.Peer.ID, l.Peer.Name
		peers = append(peers, u)
	}
	list, err := s.o.Exchange(ctx, peers)
	if err != nil {
		return nil, err
	}
	out := map[string]digitalbalance.Use{}
	for _, u := range list {
		out[u.SID] = u
	}
	return out, nil
}

func (s *Service) round(ctx context.Context) {
	here, err := s.local(ctx) // bağ kalmadıysa da: motor eskisini unutsun
	if err != nil {
		if !errors.Is(err, digitalbalance.ErrNoEngine) && !errors.Is(err, digitalbalance.ErrUpdate) {
			s.o.Log.Warn("ortak süre motora verilemedi", "err", err)
		}
		return
	}
	var wg sync.WaitGroup
	for _, l := range s.Links() {
		u, ok := here[l.SID]
		if !ok { // hesap silinmiş
			continue
		}
		wg.Go(func() { s.send(ctx, l, u) })
	}
	wg.Wait()
	if len(here) > 0 {
		_, _ = s.local(ctx) // gelenler hemen geçsin
	}
}

// send süreyi öbür bilgisayara bildirir; yanıtı oradaki süredir.
func (s *Service) send(ctx context.Context, l Link, u digitalbalance.Use) {
	r := report{ID: l.ID, Day: u.Day, Used: u.UsedSeconds, Extra: u.ExtraSeconds}
	call := func(l Link) (report, error) {
		c, cancel := context.WithTimeout(ctx, timeout)
		defer cancel()
		return post(c, l, r)
	}
	got, err := call(l)
	var unreachable *net.OpError
	if err != nil && (errors.As(err, &unreachable) || errors.Is(err, context.DeadlineExceeded) || errors.Is(err, errOther)) && ctx.Err() == nil {
		if host, port, ok := s.find(ctx, l); ok { // adresi değişmiş
			l.Peer.Host, l.Peer.Port = host, port
			got, err = call(l)
		}
	}
	switch {
	case errors.Is(err, errGone) && l.Seen.IsZero(): // orada daha kurulmadı; kumanda sırayla kurar
	case errors.Is(err, errGone):
		s.o.Log.Info("ortak süre öbür bilgisayarda kaldırılmış", "peer", l.Peer.Name)
		_, _ = s.drop(l.ID)
	case err == nil:
		s.heard(got, l.Peer.Host, l.Peer.Port)
	}
}

func (s *Service) find(ctx context.Context, l Link) (string, int, bool) {
	now := s.o.Now()
	s.mu.Lock()
	i := slices.IndexFunc(s.links, func(x *Link) bool { return x.ID == l.ID })
	ok := s.o.Find != nil && i >= 0 && now.Sub(s.links[i].tried) >= findEvery
	if ok {
		s.links[i].tried = now
	}
	s.mu.Unlock()
	if !ok {
		return "", 0, false
	}
	host, port, err := s.o.Find(ctx, l.Peer.ID)
	return host, port, err == nil && (host != l.Peer.Host || port != l.Peer.Port)
}

// heard öbür bilgisayarın bildirdiğini saklar. port 0: bilinmiyor, adres yalnız host'tur.
func (s *Service) heard(r report, host string, port int) {
	s.mu.Lock()
	defer s.mu.Unlock()
	i := slices.IndexFunc(s.links, func(x *Link) bool { return x.ID == r.ID })
	if i < 0 {
		return
	}
	l := *s.links[i]
	l.Seen = s.o.Now()
	l.Use = digitalbalance.Use{Day: r.Day, UsedSeconds: r.Used, ExtraSeconds: r.Extra}
	if ip := net.ParseIP(host); ip != nil && !ip.IsLoopback() {
		l.Peer.Host = host
	}
	if port > 0 {
		l.Peer.Port = port
	}
	old := *s.links[i]
	s.links[i] = &l
	if old.Use != l.Use || old.Peer != l.Peer { // öbür bilgisayar kapanınca son süresi unutulmasın
		if err := save(s.o.DB, s.links); err != nil {
			s.o.Log.Warn("ortak süre yazılamadı", "err", err)
		}
	}
}

// ServeHTTP öbür bilgisayarın bildirimini alır, buradaki süreyi döner.
func (s *Service) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		w.WriteHeader(http.StatusMethodNotAllowed)
		return
	}
	in, err := read(io.LimitReader(r.Body, maxBody))
	if err != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	links := s.Links()
	i := slices.IndexFunc(links, func(x Link) bool { return x.ID == in.ID })
	if i < 0 {
		w.WriteHeader(http.StatusGone)
		return
	}
	l := links[i]
	if subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+l.Key)) != 1 {
		w.WriteHeader(http.StatusUnauthorized)
		return
	}
	if in.Gone {
		_, _ = s.drop(l.ID)
		w.WriteHeader(http.StatusNoContent)
		return
	}
	host, _, _ := net.SplitHostPort(r.RemoteAddr)
	s.heard(in, host, 0)
	here, err := s.local(r.Context())
	u, ok := here[l.SID]
	if err != nil || !ok {
		w.WriteHeader(http.StatusServiceUnavailable)
		return
	}
	write(w, report{ID: l.ID, Day: u.Day, Used: u.UsedSeconds, Extra: u.ExtraSeconds})
}
