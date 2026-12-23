package helper

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen/input"
)

const (
	// maxInputEvents, tek input.send isteğindeki en çok olaydır.
	maxInputEvents = 64
	// heldTimeout: basılı tuş varken bu kadar süre istek gelmezse hepsi bırakılır. Kumanda
	// basılı tutarken saniyede bir boş istek gönderir.
	heldTimeout = 3 * time.Second
)

// RemoteInput, ekran yayını olmadan gelen fare ve klavye olaylarını uygular (input.send).
type RemoteInput struct {
	m    *input.Mapper
	log  *slog.Logger
	idle time.Duration

	mu    sync.Mutex
	timer *time.Timer
}

func NewRemoteInput(inj input.Injector, log *slog.Logger) *RemoteInput {
	return &RemoteInput{m: input.NewMapper(inj, func() input.Monitor { return input.Monitor{} }), log: log, idle: heldTimeout}
}

// Close basılı kalanları bırakır.
func (r *RemoteInput) Close() { r.release() }

func (r *RemoteInput) release() {
	r.mu.Lock()
	defer r.mu.Unlock()
	if err := r.m.ReleaseAll(); err != nil {
		r.log.Warn("basılı tuşlar bırakılamadı", "err", err)
	}
}

func (r *RemoteInput) send(events []json.RawMessage) *protocol.Error {
	parsed := make([]input.Event, len(events))
	for i, raw := range events {
		e, ok := input.Parse(raw)
		if !ok || e.Type == input.TypeMove { // mutlak konum yalnız ekran yayınında anlamlıdır
			return invalid("events tanınmayan olay içeriyor")
		}
		parsed[i] = e
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.timer != nil {
		r.timer.Stop()
	}
	var failed error
	for _, e := range parsed {
		if err := r.m.Apply(e); err != nil {
			failed = err
			break
		}
	}
	if failed != nil {
		_ = r.m.ReleaseAll()
		r.log.Warn("fare ve klavye uygulanamadı", "err", failed)
		// Kilit ekranında ve yönetici onayı sorusunda kullanıcı oturumundan giriş yapılamaz.
		return &protocol.Error{Code: protocol.CodeUnavailable, Message: "Windows girişi kabul etmedi", Data: json.RawMessage(`{"reason":"input_blocked"}`)}
	}
	if r.m.Held() {
		r.timer = time.AfterFunc(r.idle, r.release)
	}
	return nil
}

// WithRemoteInput `input.send`'i işler, diğerlerini next'e bırakır.
func WithRemoteInput(r *RemoteInput, next ipc.Handler) ipc.Handler {
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		if method != "input.send" {
			return next(ctx, method, params)
		}
		var p struct {
			Events []json.RawMessage `json:"events"`
		}
		if json.Unmarshal(params, &p) != nil || p.Events == nil || len(p.Events) > maxInputEvents {
			return nil, invalid("events en çok 64 olaylık dizi olmalı")
		}
		if err := r.send(p.Events); err != nil {
			return nil, err
		}
		return struct{}{}, nil
	}
}
