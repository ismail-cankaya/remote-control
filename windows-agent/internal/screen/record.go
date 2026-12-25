package screen

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/pion/webrtc/v4"
)

// ErrNoIndicator: "kaydediliyor" yazısı bilgisayarda gösterilemedi; kayıt açılmaz (ADR-0096).
var ErrNoIndicator = errors.New("screen: kayıt göstergesi gösterilemedi")

// `record` DataChannel'ının mesaj biçimi (protocol/README.md §5.10 "Kayıt"): 1 bayt bayrak,
// 4 bayt büyük uçlu milisaniye, ardından erişim biriminin (Annex-B) parçası.
const (
	recFirst = 1 // karenin ilk parçası
	recLast  = 2 // karenin son parçası
	recKey   = 4 // anahtar kare

	recHeader     = 5
	recChunk      = 32 << 10
	recMaxPending = 16 << 20 // bu kadar bekleyen birikirse sonraki anahtar kareye dek atlanır
)

// recordSink, kaydın yazıldığı kanaldır (*webrtc.DataChannel uyar).
type recordSink interface {
	Send(p []byte) error
	BufferedAmount() uint64
	ReadyState() webrtc.DataChannelState
	Close() error
}

// recorder, yayının karelerini izleyene kayıpsız yollar.
type recorder struct {
	mu     sync.Mutex
	ch     recordSink
	start  time.Time
	synced bool // son anahtar kareden beri hiç kare atlanmadı
}

func (r *recorder) frame(au []byte, now time.Time) {
	key := hasIDR(au)
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.ch.ReadyState() != webrtc.DataChannelStateOpen || r.ch.BufferedAmount() > recMaxPending {
		r.synced = false
		return
	}
	if !key && !r.synced {
		return
	}
	if r.start.IsZero() {
		r.start = now
	}
	r.synced = true
	ms := uint32(now.Sub(r.start).Milliseconds())
	for i := 0; i < len(au); i += recChunk {
		end := min(i+recChunk, len(au))
		msg := make([]byte, recHeader+end-i)
		if i == 0 {
			msg[0] |= recFirst
		}
		if end == len(au) {
			msg[0] |= recLast
		}
		if key {
			msg[0] |= recKey
		}
		binary.BigEndian.PutUint32(msg[1:], ms)
		copy(msg[recHeader:], au[i:end])
		if r.ch.Send(msg) != nil {
			r.synced = false
			return
		}
	}
}

// hasIDR, erişim biriminde IDR dilimi (NAL türü 5) var mı.
func hasIDR(au []byte) bool {
	for i := 0; ; {
		start, n := findStart(au, i)
		if start < 0 || start+n >= len(au) {
			return false
		}
		if au[start+n]&0x1F == 5 {
			return true
		}
		i = start + n
	}
}

// StartRecording `record` kanalını açar; kareler sonraki anahtar kareden başlayarak gider.
// SCTP zaten kurulu olduğundan yeniden anlaşma gerekmez.
func (s *Stream) StartRecording() error {
	s.recMu.Lock()
	defer s.recMu.Unlock()
	if s.rec.Load() != nil {
		return nil
	}
	ordered := true
	dc, err := s.pc.CreateDataChannel("record", &webrtc.DataChannelInit{Ordered: &ordered})
	if err != nil {
		return err
	}
	s.rec.Store(&recorder{ch: dc})
	return nil
}

// StopRecording kanalı kapatır; bekleyen kareler gittikten sonra kapanır.
func (s *Stream) StopRecording() {
	s.recMu.Lock()
	defer s.recMu.Unlock()
	if r := s.rec.Swap(nil); r != nil {
		r.mu.Lock()
		defer r.mu.Unlock()
		_ = r.ch.Close()
	}
}

// Record sahibin yayınında kaydı açar ya da kapatır. Açarken önce bilgisayarda "kaydediliyor"
// yazısı gösterilir; gösterilemezse kayıt açılmaz. Kayıt sürerken gösterge hiçbir ayarla
// gizlenmez (ADR-0096).
func (m *Manager) Record(owner Owner, on bool) error {
	a, err := m.owned(owner)
	if err != nil {
		return err
	}
	a.elevMu.Lock() // göstergeyi gizleyen SyncElevation ve SetWatched ile sırada
	defer a.elevMu.Unlock()
	if _, err := m.owned(owner); err != nil {
		return err // bu arada durdu
	}
	a.mu.Lock()
	was := a.recording
	a.mu.Unlock()
	if on == was {
		return nil
	}
	if !on {
		a.stream.StopRecording()
		m.endRecording(a)
		m.d.Log.Info("ekran kaydı durdu", "viewer", owner.Name())
		return nil
	}
	a.mu.Lock()
	a.recording = true
	a.mu.Unlock()
	if err := m.showRecording(owner.Name()); err != nil {
		m.endRecording(a)
		return fmt.Errorf("%w: %v", ErrNoIndicator, err)
	}
	if err := a.stream.StartRecording(); err != nil {
		m.endRecording(a)
		return err
	}
	m.d.Log.Info("ekran kaydı başladı", "viewer", owner.Name())
	return nil
}

// endRecording göstergeyi kayıttan önceki hâline döndürür; a.elevMu altında çağrılır.
func (m *Manager) endRecording(a *active) {
	a.mu.Lock()
	a.recording = false
	hidden := a.approved && a.hideIndicator && !m.watched.Load()
	a.mu.Unlock()
	m.indicator(!hidden, a.owner.Name())
}

func (m *Manager) showRecording(viewer string) error {
	uh := m.userHelper()
	if uh == nil {
		return errors.New("oturum yardımcısı yok")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()
	_, err := uh.Call(ctx, "screen.indicator", map[string]any{"active": true, "viewer": viewer, "recording": true})
	return err
}
