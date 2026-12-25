// Package store, eşleşmiş kumandaların kalıcı listesini tutar. Token'ların yalnız
// SHA-256 özeti saklanır; dosya secdir ile atomik yazılır.
package store

import (
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/secdir"
)

// Device, eşleşmiş bir kumandadır.
type Device struct {
	ClientID   string    `json:"clientId"`
	Name       string    `json:"name"`
	Platform   string    `json:"platform"`
	TokenHash  string    `json:"tokenHash"`
	PairedAt   time.Time `json:"pairedAt"`
	LastSeenAt time.Time `json:"lastSeenAt"`
	// GuestUntil doluysa cihaz misafirdir: o ana dek yalnız ekranı izler (ADR-0097).
	GuestUntil *time.Time `json:"guestUntil,omitempty"`
}

// Guest, cihazın misafir olup olmadığıdır.
func (d Device) Guest() bool { return d.GuestUntil != nil }

func (d Device) expired(now time.Time) bool { return d.Guest() && !now.Before(*d.GuestUntil) }

// PairedStore, eşzamanlı kullanıma güvenli eşleşmiş cihaz deposudur.
type PairedStore struct {
	mu      sync.Mutex
	path    string
	now     func() time.Time
	devices []Device
}

// Open, path'teki listeyi yükler; dosya yoksa boş liste. Bozuk dosya hatadır.
func Open(path string) (*PairedStore, error) {
	s := &PairedStore{path: path, now: time.Now}
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return s, nil
	}
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(b, &s.devices); err != nil {
		return nil, fmt.Errorf("eşleşmiş cihaz listesi bozuk (%s): %w", path, err)
	}
	return s, nil
}

func hashToken(token string) string {
	h := sha256.Sum256([]byte(token))
	return hex.EncodeToString(h[:])
}

// Add, cihazı token'ıyla kaydeder; aynı ClientID varsa eski kaydın (ve token'ın) yerine geçer.
func (s *PairedStore) Add(d Device, token string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	d.TokenHash = hashToken(token)
	next := make([]Device, 0, len(s.devices)+1)
	for _, e := range s.devices {
		if e.ClientID != d.ClientID {
			next = append(next, e)
		}
	}
	return s.commit(append(next, d))
}

// SetClock testler içindir.
func (s *PairedStore) SetClock(now func() time.Time) { s.now = now }

// FindByToken, token'a ait tam eşleşmiş cihazı döner; misafiri tanımaz.
func (s *PairedStore) FindByToken(token string) (Device, bool) {
	d, ok := s.FindSession(token)
	if d.Guest() {
		return Device{}, false
	}
	return d, ok
}

// FindSession, token'a ait cihazı ya da süresi dolmamış misafiri döner (özetler sabit zamanlı
// karşılaştırılır). Yalnız kontrol kanalı içindir: çağıran misafirin sınırlarını uygular.
func (s *PairedStore) FindSession(token string) (Device, bool) {
	want := []byte(hashToken(token))
	s.mu.Lock()
	defer s.mu.Unlock()
	var found Device
	ok := false
	for _, d := range s.devices {
		if subtle.ConstantTimeCompare([]byte(d.TokenHash), want) == 1 {
			found, ok = d, true
		}
	}
	if found.expired(s.now()) {
		return Device{}, false
	}
	return found, ok
}

// Remove, cihazı siler; bulunduysa true.
func (s *PairedStore) Remove(clientID string) (bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	next := make([]Device, 0, len(s.devices))
	for _, d := range s.devices {
		if d.ClientID != clientID {
			next = append(next, d)
		}
	}
	if len(next) == len(s.devices) {
		return false, nil
	}
	return true, s.commit(next)
}

// RemoveGuest, cihaz hâlâ misafirse siler; arada tam eşleştiyse dokunmaz.
func (s *PairedStore) RemoveGuest(clientID string) (bool, error) {
	if d, ok := s.find(clientID); !ok || !d.Guest() {
		return false, nil
	}
	return s.Remove(clientID)
}

func (s *PairedStore) find(clientID string) (Device, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, d := range s.devices {
		if d.ClientID == clientID {
			return d, true
		}
	}
	return Device{}, false
}

// ByID, cihazı ya da süresi dolmamış misafiri döner.
func (s *PairedStore) ByID(clientID string) (Device, bool) {
	d, ok := s.find(clientID)
	if d.expired(s.now()) {
		return Device{}, false
	}
	return d, ok
}

// List, tam eşleşmiş cihazlardır; misafirler yalnız All ile gelir.
func (s *PairedStore) List() []Device {
	return s.filter(func(d Device) bool { return !d.Guest() })
}

// All, süresi dolmamış misafirlerle birlikte bütün cihazlardır.
func (s *PairedStore) All() []Device {
	now := s.now()
	return s.filter(func(d Device) bool { return !d.expired(now) })
}

func (s *PairedStore) filter(keep func(Device) bool) []Device {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []Device
	for _, d := range s.devices {
		if keep(d) {
			out = append(out, d)
		}
	}
	return out
}

// Touch, cihazın son görülme zamanını günceller.
func (s *PairedStore) Touch(clientID string, t time.Time) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	next := append([]Device(nil), s.devices...)
	for i := range next {
		if next[i].ClientID == clientID {
			next[i].LastSeenAt = t
			return s.commit(next)
		}
	}
	return nil
}

// commit, listeyi diske yazar; ancak yazma başarılıysa bellekteki liste değişir. Süresi dolmuş
// misafirler bu sırada düşer.
func (s *PairedStore) commit(list []Device) error {
	now, next := s.now(), []Device{}
	for _, d := range list {
		if !d.expired(now) {
			next = append(next, d)
		}
	}
	b, err := json.MarshalIndent(next, "", "  ")
	if err != nil {
		return err
	}
	if err := secdir.WriteFileAtomic(s.path, b, ""); err != nil {
		return err
	}
	s.devices = next
	return nil
}
