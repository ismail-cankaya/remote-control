package server

import (
	"context"
	"encoding/json"
	"errors"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen"
	"remotecontrol/windows-agent/internal/screen/capture"
)

// ScreenService, ekran yayını yöneticisidir (screen.Manager).
type ScreenService interface {
	Available() bool
	Monitors(ctx context.Context) (json.RawMessage, error)
	Start(ctx context.Context, owner screen.Owner, monitor int, q capture.Quality, hideIndicator bool) (screen.StartResult, error)
	Answer(owner screen.Owner, sdp string) error
	Configure(ctx context.Context, owner screen.Owner, monitor *int, q *capture.Quality) (screen.ConfigureResult, error)
	Cursor(ctx context.Context, owner screen.Owner, on bool) error
	Elevate(ctx context.Context, owner screen.Owner, password *string) error
	SyncElevation(ctx context.Context) error
	SendSas(owner screen.Owner) error
	Record(owner screen.Owner, on bool) error
	Stop(owner screen.Owner) error
	ConnClosed(owner screen.Owner)
	Revoke(owner screen.Owner, reason string)
	SessionChanged()
}

func (s *ControlServer) screenAvailable() bool { return s.d.Screen != nil && s.d.Screen.Available() }

// Name ve SendEvent, conn'u yayın sahibi (screen.Owner) yapar.
func (c *conn) Name() string                    { return c.requesterName() }
func (c *conn) SendEvent(name string, data any) { c.sendEvent(name, data) }

func unavailableReason(msg, reason string) *rpcError {
	return &rpcError{code: protocol.CodeUnavailable, message: msg, data: map[string]string{"reason": reason}}
}

// screenErr, yönetici hatalarını protokol hatalarına eşler (protocol/README.md §5.10).
func (c *conn) screenErr(err error) *rpcError {
	if e := elevationErr(err); e != nil {
		return e
	}
	switch {
	case errors.Is(err, screen.ErrIndicatorNotAllowed):
		return &rpcError{code: protocol.CodePermissionDenied, message: "PC göstergeyi gizlemeye izin vermiyor", data: map[string]string{"reason": "indicator_not_allowed"}}
	case errors.Is(err, screen.ErrSasNotAllowed):
		return &rpcError{code: protocol.CodePermissionDenied, message: "PC uzaktan Ctrl+Alt+Del'e izin vermiyor", data: map[string]string{"reason": "sas_not_allowed"}}
	case errors.Is(err, screen.ErrBusy):
		return unavailableReason("Başka bir ekran yayını sürüyor", "busy")
	case errors.Is(err, screen.ErrUnsupported):
		return unavailableReason("Ekran yayını bu bilgisayarda kullanılamıyor (FFmpeg yok)", "unsupported")
	case errors.Is(err, screen.ErrNoIndicator):
		return unavailableReason("Bilgisayarda kayıt yazısı gösterilemedi", "no_indicator")
	case errors.Is(err, screen.ErrNotStreaming):
		return unavailableReason("Ekran yayını yok", "not_streaming")
	case errors.Is(err, screen.ErrBadSDP):
		return newErr(protocol.CodeInvalidParams, "SDP çözülemedi")
	case errors.Is(err, screen.ErrNoConsole):
		return errUnavailable("Konsol oturumu yok")
	case errors.Is(err, screen.ErrNoEncoder):
		return newErr(protocol.CodeInternal, "Hiçbir video kodlayıcısı açılamadı")
	}
	c.s.d.Log.Error("ekran yayını hatası", "err", err)
	return newErr(protocol.CodeInternal, "Ekran yayını başlatılamadı")
}

func parseQuality(raw *string, def capture.Quality) (capture.Quality, *rpcError) {
	if raw == nil {
		return def, nil
	}
	q, ok := capture.ParseQuality(*raw)
	if !ok {
		return "", newErr(protocol.CodeInvalidParams, "quality low, medium ya da high olmalı")
	}
	return q, nil
}

func (c *conn) dispatchScreen(msg protocol.Message) (any, *rpcError) {
	sc := c.s.d.Screen
	if sc == nil {
		return nil, unavailableReason("Ekran yayını bu bilgisayarda kullanılamıyor", "unsupported")
	}
	switch msg.Method {
	case "screen.monitors":
		raw, err := sc.Monitors(c.ctx)
		if err != nil {
			c.s.d.Log.Warn("monitörler alınamadı", "err", err)
			return nil, errUnavailable("Monitör listesi alınamadı")
		}
		return raw, nil
	case "screen.start":
		var p struct {
			Monitor       *int    `json:"monitor"`
			Quality       *string `json:"quality"`
			HideIndicator bool    `json:"hideIndicator"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		mon := 0
		if p.Monitor != nil {
			mon = *p.Monitor
		}
		if mon < 0 || mon > 15 {
			return nil, newErr(protocol.CodeInvalidParams, "monitor 0-15 arasında olmalı")
		}
		q, rerr := parseQuality(p.Quality, capture.Medium)
		if rerr != nil {
			return nil, rerr
		}
		if c.ViewOnly() && p.HideIndicator {
			return nil, errGuest() // misafir gizlice izleyemez
		}
		res, err := sc.Start(c.ctx, c, mon, q, p.HideIndicator)
		if err != nil {
			c.s.d.Log.Warn("ekran yayını başlamadı", "viewer", c.requesterName(), "hideIndicator", p.HideIndicator, "err", err)
			return nil, c.screenErr(err)
		}
		if c.ViewOnly() {
			c.auditGuest(msg.Method, "")
		}
		return res, nil
	case "screen.answer":
		var p struct {
			SDP string `json:"sdp"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.SDP == "" {
			return nil, newErr(protocol.CodeInvalidParams, "sdp gerekli")
		}
		if err := sc.Answer(c, p.SDP); err != nil {
			return nil, c.screenErr(err)
		}
		return struct{}{}, nil
	case "screen.configure":
		var p struct {
			Monitor *int    `json:"monitor"`
			Quality *string `json:"quality"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Monitor != nil && (*p.Monitor < 0 || *p.Monitor > 15) {
			return nil, newErr(protocol.CodeInvalidParams, "monitor 0-15 arasında olmalı")
		}
		var qp *capture.Quality
		if p.Quality != nil {
			q, rerr := parseQuality(p.Quality, "")
			if rerr != nil {
				return nil, rerr
			}
			qp = &q
		}
		res, err := sc.Configure(c.ctx, c, p.Monitor, qp)
		if err != nil {
			return nil, c.screenErr(err)
		}
		return res, nil
	case "screen.cursor":
		var p struct {
			Active *bool `json:"active"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Active == nil {
			return nil, newErr(protocol.CodeInvalidParams, "active gerekli")
		}
		if err := sc.Cursor(c.ctx, c, *p.Active); err != nil {
			return nil, c.screenErr(err)
		}
		return struct{}{}, nil
	case "screen.elevate":
		var p struct {
			Password *string `json:"password"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Password != nil && len(*p.Password) > maxPassword {
			return nil, newErr(protocol.CodeInvalidParams, "password çok uzun")
		}
		if err := sc.Elevate(c.ctx, c, p.Password); err != nil {
			return nil, c.screenErr(err)
		}
		return struct{}{}, nil
	case "screen.sendSas":
		if err := sc.SendSas(c); err != nil {
			return nil, c.screenErr(err)
		}
		return struct{}{}, nil
	case "screen.record":
		var p struct {
			Active *bool `json:"active"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Active == nil {
			return nil, newErr(protocol.CodeInvalidParams, "active gerekli")
		}
		if err := sc.Record(c, *p.Active); err != nil {
			return nil, c.screenErr(err)
		}
		if c.s.d.Authz != nil {
			c.s.d.Authz.Record(c.subject(), msg.Method, audit.ResultAllowed, map[bool]string{true: "başladı", false: "durdu"}[*p.Active])
		}
		return struct{}{}, nil
	case "screen.stop":
		if err := sc.Stop(c); err != nil {
			return nil, c.screenErr(err)
		}
		return struct{}{}, nil
	}
	return nil, newErr(protocol.CodeUnknownMethod, "bilinmeyen metot: "+msg.Method)
}
