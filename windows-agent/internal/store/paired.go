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
}

// PairedStore, eşzamanlı kullanıma güvenli eşleşmiş cihaz deposudur.
type PairedStore struct {
	mu      sync.Mutex
	path    string
	devices []Device
}

// Open, path'teki listeyi yükler; dosya yoksa boş liste. Bozuk dosya hatadır.
func Open(path string) (*PairedStore, error) {
	s := &PairedStore{path: path}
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

// FindByToken, token'a ait cihazı döner (özetler sabit zamanlı karşılaştırılır).
func (s *PairedStore) FindByToken(token string) (Device, bool) {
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

// List, kayıtların kopyasını döner.
func (s *PairedStore) List() []Device {
	s.mu.Lock()
	defer s.mu.Unlock()
	return append([]Device(nil), s.devices...)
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

// commit, listeyi diske yazar; ancak yazma başarılıysa bellekteki liste değişir.
func (s *PairedStore) commit(next []Device) error {
	if next == nil {
		next = []Device{}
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
