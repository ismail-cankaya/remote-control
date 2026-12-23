package automation

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"slices"
	"time"

	"remotecontrol/windows-agent/internal/secdir"
)

// maxHistory saklanan son çalışma sayısıdır.
const maxHistory = 100

// ErrNoSession, eylem kullanıcı oturumu gerektirdiği için yapılamadı.
var ErrNoSession = errors.New("kullanıcı oturumu açık değil")

// Entry bir kuralın tek çalışmasıdır. Kural sonradan silinse de okunur.
type Entry struct {
	At      time.Time `json:"at"`
	Trigger Trigger   `json:"trigger"`
	Action  string    `json:"action"`
	// Error boşsa yapıldı; no_session ya da failed.
	Error string `json:"error,omitempty"`
}

func historyPath(rules string) string {
	return filepath.Join(filepath.Dir(rules), "automations-history.json")
}

// loadHistory okunamayan geçmişi boş sayar: kurallar yine çalışsın.
func loadHistory(path string) []Entry {
	var h []Entry
	if b, err := os.ReadFile(path); err == nil && json.Unmarshal(b, &h) != nil {
		return nil
	}
	return h
}

// History çalışmalardır, en yenisi başta.
func (e *Engine) History() []Entry {
	e.mu.Lock()
	defer e.mu.Unlock()
	h := append([]Entry{}, e.history...)
	slices.Reverse(h)
	return h
}

func (e *Engine) record(r Rule, err error) Entry {
	x := Entry{At: e.now().UTC().Truncate(time.Second), Trigger: r.Trigger, Action: r.Action}
	switch {
	case errors.Is(err, ErrNoSession):
		x.Error = "no_session"
	case err != nil:
		x.Error = "failed"
	}
	e.mu.Lock()
	defer e.mu.Unlock()
	e.history = append(e.history, x)
	if n := len(e.history) - maxHistory; n > 0 {
		e.history = slices.Delete(e.history, 0, n)
	}
	b, _ := json.Marshal(e.history)
	if err := secdir.WriteFileAtomic(historyPath(e.o.Path), b, ""); err != nil {
		e.o.Log.Warn("otomasyon geçmişi kaydedilemedi", "err", err)
	}
	return x
}
