package pairing

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"math/big"
	"sync"
	"time"
)

const (
	// SessionTTL: eşleştirme oturumunun geçerlilik süresi.
	SessionTTL = 5 * time.Minute
	// MaxAttempts: oturum başına hatalı deneme hakkı (sır ve kod aynı sayaçtan düşer).
	MaxAttempts = 5
)

var (
	ErrNoSession       = errors.New("eşleştirme oturumu yok")
	ErrExpired         = errors.New("eşleştirme kodunun süresi doldu")
	ErrTooManyAttempts = errors.New("çok fazla hatalı deneme")
	ErrBusy            = errors.New("başka bir eşleştirme sürüyor")
	ErrRejected        = errors.New("eşleştirme PC'de reddedildi")
	ErrTimeout         = errors.New("PC'de onay zaman aşımına uğradı")
	ErrBadState        = errors.New("eşleştirme adımı sıra dışı")
)

// WrongSecretError: yanlış kod veya QR sırrı; Remaining kalan deneme hakkıdır.
type WrongSecretError struct{ Remaining int }

func (e *WrongSecretError) Error() string {
	return fmt.Sprintf("yanlış kod (kalan deneme: %d)", e.Remaining)
}

// Client, eşleşmek isteyen kumandadır.
type Client struct {
	ID, Name, Platform string
	// Guest: 0 değilse kod misafir içindir ve erişim bu kadar sürer (ADR-0097). Kodu açan belirler;
	// kumandanın gönderdiği değer kullanılmaz.
	Guest time.Duration
}

// Offer, PC ekranında gösterilen eşleştirme bilgisidir.
type Offer struct {
	Code      string // 6 hane — yalnız SAS yolu (Begin)
	QRSecret  string // 32 bayt base64url — yalnız QR yolu (Claim)
	ExpiresAt time.Time
}

// EventKind, yönetim kanalına iletilen olay türüdür.
type EventKind string

const (
	EventSASPending EventKind = "sasPending"
	EventCompleted  EventKind = "completed"
	EventFailed     EventKind = "failed"
)

// Event: SASPending'de SAS ve Client; Completed'da Client; Failed'da Reason
// (expired, attempts, rejected, cancelled, timeout) doludur.
type Event struct {
	Kind   EventKind
	SAS    string
	Reason string
	Client Client
}

type flowState int

const (
	stateIdle flowState = iota
	stateCommitted
	stateRevealed
	stateConfirming
)

type session struct {
	guest    time.Duration
	offer    Offer
	failures int
	dead     error // nil: canlı; değilse sonraki çağrılara dönen hata
	state    flowState
	client   Client
	na       []byte
	decision chan bool     // PC kararı (1 tamponlu: karar Confirm'den önce gelebilir)
	done     chan struct{} // oturum bitince kapanır
}

// Manager, ajandaki tek eşleştirme oturumunu yönetir. Ağdan bağımsızdır.
type Manager struct {
	mu     sync.Mutex
	fp     [32]byte
	now    func() time.Time
	rnd    io.Reader
	sess   *session
	events chan Event
}

// NewManager: fingerprint ajanın kendi sertifika parmak izi (SAS'a girer).
func NewManager(fingerprint [32]byte, now func() time.Time, rnd io.Reader) *Manager {
	return &Manager{fp: fingerprint, now: now, rnd: rnd, events: make(chan Event, 64)}
}

// Events, yönetim kanalına iletilecek olaylardır (tek tüketici; tampon dolarsa olay düşer).
func (m *Manager) Events() <-chan Event { return m.events }

func (m *Manager) emit(e Event) {
	select {
	case m.events <- e:
	default:
	}
}

// Start, yeni oturum açar; önceki oturum (ve süren akışı) geçersiz olur.
func (m *Manager) Start() (Offer, error) { return m.StartGuest(0) }

// StartGuest, misafir için oturum açar; guest 0 ise tam eşleştirmedir.
func (m *Manager) StartGuest(guest time.Duration) (Offer, error) {
	n, err := rand.Int(m.rnd, big.NewInt(1_000_000))
	if err != nil {
		return Offer{}, err
	}
	var secret [32]byte
	if _, err := io.ReadFull(m.rnd, secret[:]); err != nil {
		return Offer{}, err
	}
	o := Offer{
		Code:      fmt.Sprintf("%06d", n.Int64()),
		QRSecret:  base64.RawURLEncoding.EncodeToString(secret[:]),
		ExpiresAt: m.now().Add(SessionTTL),
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.sess != nil && m.sess.dead == nil {
		reason := "" // boşta duran eski teklif sessizce biter; süren SAS akışı "cancelled" alır
		if m.sess.state != stateIdle {
			reason = "cancelled"
		}
		m.kill(m.sess, ErrNoSession, reason)
	}
	m.sess = &session{guest: guest, offer: o, decision: make(chan bool, 1), done: make(chan struct{})}
	return o, nil
}

// Cancel, oturumu bitirir.
func (m *Manager) Cancel() {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.sess != nil && m.sess.dead == nil {
		m.kill(m.sess, ErrNoSession, "cancelled")
	}
}

// kill, oturumu bitirir; reason boş değilse failed olayı yayar. m.mu tutulmalı.
func (m *Manager) kill(s *session, err error, reason string) {
	s.dead = err
	close(s.done)
	if reason != "" {
		m.emit(Event{Kind: EventFailed, Reason: reason, Client: s.client})
	}
}

// live, canlı oturumu döner; yoksa nedenini. m.mu tutulmalı.
func (m *Manager) live() (*session, error) {
	s := m.sess
	if s == nil {
		return nil, ErrNoSession
	}
	if s.dead != nil {
		return nil, s.dead
	}
	if !m.now().Before(s.offer.ExpiresAt) {
		m.kill(s, ErrExpired, "expired")
		return nil, ErrExpired
	}
	return s, nil
}

// checkSecret, sırrı sabit zamanlı karşılaştırır; yanlışsa sayacı düşürür. m.mu tutulmalı.
func (m *Manager) checkSecret(s *session, got, want string) error {
	if subtle.ConstantTimeCompare([]byte(got), []byte(want)) == 1 {
		return nil
	}
	s.failures++
	remaining := MaxAttempts - s.failures
	if remaining <= 0 {
		m.kill(s, ErrTooManyAttempts, "attempts")
		remaining = 0
	}
	return &WrongSecretError{Remaining: remaining}
}

// Claim, QR yolu: yalnız QR sırrını kabul eder. Başarıda oturum tüketilir; dönen kumandada misafir
// süresi yazar.
func (m *Manager) Claim(secret string, c Client) (Client, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s, err := m.live()
	if err != nil {
		return Client{}, err
	}
	if s.state != stateIdle {
		return Client{}, ErrBusy
	}
	if err := m.checkSecret(s, secret, s.offer.QRSecret); err != nil {
		return Client{}, err
	}
	c.Guest = s.guest
	s.client = c
	m.kill(s, ErrNoSession, "")
	m.emit(Event{Kind: EventCompleted, Client: c})
	return c, nil
}

// Flow, tek bir SAS akışıdır; yalnız onu başlatan bağlantı ilerletir.
type Flow struct {
	m *Manager
	s *session
}

// Begin, SAS yolu: yalnız 6 haneli kodu kabul eder; Na'yı üretip taahhüdünü döner.
func (m *Manager) Begin(code string, c Client) (*Flow, [32]byte, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	s, err := m.live()
	if err != nil {
		return nil, [32]byte{}, err
	}
	if s.state != stateIdle {
		return nil, [32]byte{}, ErrBusy
	}
	if err := m.checkSecret(s, code, s.offer.Code); err != nil {
		return nil, [32]byte{}, err
	}
	c.Guest = s.guest
	na := make([]byte, 32)
	if _, err := io.ReadFull(m.rnd, na); err != nil {
		return nil, [32]byte{}, err
	}
	s.state, s.client, s.na = stateCommitted, c, na
	return &Flow{m: m, s: s}, Commitment(na), nil
}

// current, akışın oturumu hâlâ geçerli oturumsa döner. m.mu tutulmalı.
func (f *Flow) current() error {
	if f.m.sess != f.s {
		return ErrNoSession
	}
	if f.s.dead != nil {
		return f.s.dead
	}
	return nil
}

// Reveal, kumandanın Nc'sini alır, Na'yı açıklar ve SAS'ı hesaplar (sasPending olayı yayılır).
func (f *Flow) Reveal(nc []byte) (na []byte, sas string, err error) {
	f.m.mu.Lock()
	defer f.m.mu.Unlock()
	if err := f.current(); err != nil {
		return nil, "", err
	}
	if f.s.state != stateCommitted || len(nc) != 32 {
		return nil, "", ErrBadState
	}
	sas = SAS(f.s.na, nc, f.m.fp, f.s.client.ID)
	f.s.state = stateRevealed
	f.m.emit(Event{Kind: EventSASPending, SAS: sas, Client: f.s.client})
	return f.s.na, sas, nil
}

// Confirm, kumandadaki onaydan sonra PC kararını (Decide) veya ctx'in bitmesini bekler.
func (f *Flow) Confirm(ctx context.Context) (Client, error) {
	f.m.mu.Lock()
	if err := f.current(); err != nil {
		f.m.mu.Unlock()
		return Client{}, err
	}
	if f.s.state != stateRevealed {
		f.m.mu.Unlock()
		return Client{}, ErrBadState
	}
	f.s.state = stateConfirming
	s := f.s
	f.m.mu.Unlock()

	select {
	case approve := <-s.decision:
		f.m.mu.Lock()
		defer f.m.mu.Unlock()
		if err := f.current(); err != nil {
			return Client{}, err
		}
		if !approve {
			f.m.kill(s, ErrNoSession, "rejected")
			return Client{}, ErrRejected
		}
		f.m.kill(s, ErrNoSession, "")
		f.m.emit(Event{Kind: EventCompleted, Client: s.client})
		return s.client, nil
	case <-s.done:
		f.m.mu.Lock()
		defer f.m.mu.Unlock()
		return Client{}, s.dead
	case <-ctx.Done():
		f.m.mu.Lock()
		defer f.m.mu.Unlock()
		if s.dead == nil {
			f.m.kill(s, ErrNoSession, "timeout")
		}
		return Client{}, ErrTimeout
	}
}

// Abort, akışı başlatan bağlantı koptuğunda çağrılır; akış hâlâ güncelse oturumu bitirir.
func (f *Flow) Abort() {
	f.m.mu.Lock()
	defer f.m.mu.Unlock()
	if f.current() == nil {
		f.m.kill(f.s, ErrNoSession, "cancelled")
	}
}

// Decide, PC'deki kullanıcının SAS kararını iletir (SAS gösterildikten sonra).
func (m *Manager) Decide(approve bool) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	s := m.sess
	if s == nil || s.dead != nil || (s.state != stateRevealed && s.state != stateConfirming) {
		return ErrBadState
	}
	select {
	case s.decision <- approve:
		return nil
	default:
		return ErrBadState // karar zaten verildi
	}
}
