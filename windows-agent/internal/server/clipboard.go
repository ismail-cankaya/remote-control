package server

import (
	"context"
	"encoding/json"
	"strconv"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/session"
)

const (
	// clipboardWaitTimeout, yardımcının `clipboard.wait` süresinden (30 sn) uzundur.
	clipboardWaitTimeout = 40 * time.Second
	// clipboardSettle: programlar tek kopyalamada panoyu birkaç kez değiştirebilir; yalnız
	// sonuncusu haber verilir.
	clipboardSettle = 200 * time.Millisecond
	// clipboardRetry, yardımcı yokken ya da hata verince beklenen süredir.
	clipboardRetry = 2 * time.Second
)

// clipState, bu PC'de kopyalanan son metnin zamanıdır; içeriği tutulmaz. Boş id: panodaki metin
// bu PC'de kopyalanmadı ya da bilinmiyor.
type clipState struct {
	mu sync.Mutex
	id string
	at time.Time
}

func clipboardDenied() *rpcError {
	e := newErr(protocol.CodePermissionDenied, "Pano paylaşımı bu bilgisayarda kapalı")
	e.data = map[string]any{"reason": "clipboard_not_allowed"}
	return e
}

// WatchClipboard, bu PC'de metin kopyalanınca isteyen kumandalara `clipboard.changed`, yerel
// uygulamaya da onLocal ile haber verir (ADR-0043); ctx bitince döner. Metin okunmaz.
func (s *ControlServer) WatchClipboard(ctx context.Context, onLocal func()) {
	var last session.Helper
	var seen uint64
	sleep := func(d time.Duration) {
		select {
		case <-ctx.Done():
		case <-time.After(d):
		}
	}
	for ctx.Err() == nil {
		h := s.helper()
		if h != last { // yeni yardımcı baştan sayar
			last, seen = h, 0
			s.setClipboardChange(false)
		}
		if h == nil {
			sleep(clipboardRetry)
			continue
		}
		id, _, err := clipboardChange(ctx, h, seen)
		if err != nil {
			sleep(clipboardRetry)
			continue
		}
		sleep(clipboardSettle)
		if id == seen {
			continue
		}
		id, local, err := clipboardChange(ctx, h, seen) // beklerken gelen daha yenisi
		if err != nil {
			continue
		}
		seen = id
		change := s.setClipboardChange(local && s.clipboardAllowed())
		if change == "" {
			continue
		}
		s.reg.each(func(c *conn) {
			c.mu.Lock()
			want := c.clipWatch
			c.mu.Unlock()
			if want {
				c.sendEvent("clipboard.changed", map[string]any{"id": change})
			}
		})
		if onLocal != nil {
			onLocal()
		}
	}
}

// clipboardChange, after'dan sonraki son değişikliği yardımcıdan bekler.
func clipboardChange(ctx context.Context, h session.Helper, after uint64) (id uint64, local bool, err error) {
	ctx, cancel := context.WithTimeout(ctx, clipboardWaitTimeout)
	defer cancel()
	raw, err := h.Call(ctx, "clipboard.wait", map[string]any{"after": after})
	if err != nil {
		return 0, false, err
	}
	var r struct {
		ID    uint64 `json:"id"`
		Local bool   `json:"local"`
	}
	err = json.Unmarshal(raw, &r)
	return r.ID, r.Local, err
}

// setClipboardChange son değişikliği kaydeder ve kimliğini döner; local değilse boş.
func (s *ControlServer) setClipboardChange(local bool) string {
	s.clip.mu.Lock()
	defer s.clip.mu.Unlock()
	s.clip.id = ""
	if local {
		s.clip.at = s.d.Now()
		s.clip.id = strconv.FormatInt(s.clip.at.UnixNano(), 36)
	}
	return s.clip.id
}

// watchClipboard `clipboard.changed` olaylarını bu bağlantıya açar ve bu PC'deki son kopyalamanın
// yaşını döner (yoksa boş).
func (c *conn) watchClipboard() (any, *rpcError) {
	if !c.s.clipboardAllowed() {
		return nil, clipboardDenied()
	}
	c.mu.Lock()
	c.clipWatch = true
	c.mu.Unlock()
	s := c.s
	s.clip.mu.Lock()
	defer s.clip.mu.Unlock()
	if s.clip.id == "" {
		return struct{}{}, nil
	}
	return map[string]any{"id": s.clip.id, "ageMs": max(0, s.d.Now().Sub(s.clip.at).Milliseconds())}, nil
}
