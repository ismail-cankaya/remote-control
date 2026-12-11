// Package server, ajanın ağ yüzünü uygular: dış kontrol kanalı (wss://…:47800/ws) ve
// yerel yönetim kanalı (ws://127.0.0.1:47801/admin). Sözleşme: protocol/README.md.
package server

import (
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"time"

	"remotecontrol/windows-agent/internal/identity"
	"remotecontrol/windows-agent/internal/pairing"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/store"
)

// ControlDeps, kontrol sunucusunun bağımlılıklarıdır. Sıfır süreler varsayılan alır.
type ControlDeps struct {
	ID             *identity.Identity
	Store          *store.PairedStore
	Pairing        *pairing.Manager
	Log            *slog.Logger
	Now            func() time.Time
	AppVersion     string
	OSVersion      string
	HelloTimeout   time.Duration // varsayılan 10 sn
	ConfirmTimeout time.Duration // varsayılan 120 sn
}

// ControlServer, dış kontrol kanalıdır.
type ControlServer struct {
	d   ControlDeps
	reg *registry
}

// NewControlServer, varsayılanları doldurarak sunucuyu kurar.
func NewControlServer(d ControlDeps) *ControlServer {
	if d.HelloTimeout == 0 {
		d.HelloTimeout = 10 * time.Second
	}
	if d.ConfirmTimeout == 0 {
		d.ConfirmTimeout = 120 * time.Second
	}
	if d.Now == nil {
		d.Now = time.Now
	}
	if d.Log == nil {
		d.Log = slog.New(slog.NewTextHandler(io.Discard, nil))
	}
	return &ControlServer{d: d, reg: newRegistry()}
}

// Handler, /ws yolunu sunar.
func (s *ControlServer) Handler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", s.serveWS)
	return mux
}

// CloseClient, iptal edilen kumandanın açık bağlantılarını kapatır.
func (s *ControlServer) CloseClient(clientID string) { s.reg.closeClient(clientID) }

// rpcError, işleyicilerin döndürdüğü protokol hatasıdır.
type rpcError struct {
	code, message string
	data          any
	closeAfter    bool
}

func (e *rpcError) Error() string { return e.code + ": " + e.message }

func newErr(code, msg string) *rpcError { return &rpcError{code: code, message: msg} }

// pairingErr, eşleştirme hatalarını protokol kodlarına eşler (protocol/README.md §5.1).
func pairingErr(err error) *rpcError {
	var wrong *pairing.WrongSecretError
	switch {
	case errors.As(err, &wrong):
		return &rpcError{code: protocol.CodeUnauthorized, message: err.Error(), data: map[string]int{"remainingAttempts": wrong.Remaining}}
	case errors.Is(err, pairing.ErrBusy), errors.Is(err, pairing.ErrTimeout):
		return newErr(protocol.CodeUnavailable, err.Error())
	case errors.Is(err, pairing.ErrBadState):
		return newErr(protocol.CodeInvalidParams, err.Error())
	case errors.Is(err, pairing.ErrNoSession), errors.Is(err, pairing.ErrExpired),
		errors.Is(err, pairing.ErrTooManyAttempts), errors.Is(err, pairing.ErrRejected):
		return newErr(protocol.CodeUnauthorized, err.Error())
	}
	return newErr(protocol.CodeInternal, "iç hata")
}

// decodeParams, params'ı v'ye çözer; hata invalid_params.
func decodeParams(raw json.RawMessage, v any) *rpcError {
	if err := json.Unmarshal(raw, v); err != nil {
		return newErr(protocol.CodeInvalidParams, "params çözülemedi: "+err.Error())
	}
	return nil
}
