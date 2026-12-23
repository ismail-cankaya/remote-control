package server

import (
	"context"
	"errors"

	"remotecontrol/windows-agent/internal/gamepad"
	"remotecontrol/windows-agent/internal/protocol"
)

// GamepadService, oyun kolu yöneticisidir (gamepad.Manager).
type GamepadService interface {
	Status(ctx context.Context, clientID string) gamepad.Status
	Start(ctx context.Context, owner gamepad.Owner) (gamepad.StartResult, error)
	Answer(owner gamepad.Owner, id, sdp string) error
	Stop(owner gamepad.Owner, id string) error
	ConnClosed(owner gamepad.Owner)
	RevokeClient(clientID, reason string)
}

// ClientID, conn'u kol sahibi (gamepad.Owner) yapar.
func (c *conn) ClientID() string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.clientID
}

// gamepadErr, yönetici hatalarını protokol hatalarına eşler (protocol/README.md §5.15).
func (c *conn) gamepadErr(err error) *rpcError {
	switch {
	case errors.Is(err, gamepad.ErrDriverMissing):
		return unavailableReason("PC'de sanal oyun kolu sürücüsü kurulu değil", "driver_missing")
	case errors.Is(err, gamepad.ErrExposed):
		return unavailableReason("VIIPER sunucusu ağa açık", "exposed")
	case errors.Is(err, gamepad.ErrNoSession):
		return unavailableReason("PC'de oturum açık değil", "no_session")
	case errors.Is(err, gamepad.ErrLimit):
		return unavailableReason("PC'de en çok dört oyun kolu açılabilir", "limit")
	case errors.Is(err, gamepad.ErrNotActive):
		return unavailableReason("Oyun kolu açık değil", "not_active")
	case errors.Is(err, gamepad.ErrBadSDP):
		return newErr(protocol.CodeInvalidParams, "SDP çözülemedi")
	}
	c.s.d.Log.Error("oyun kolu hatası", "err", err)
	return unavailableReason("Oyun kolu sürücüsü çalışmadı", "driver_error")
}

func (c *conn) dispatchGamepad(msg protocol.Message) (any, *rpcError) {
	g := c.s.d.Gamepad
	if g == nil {
		return nil, unavailableReason("Oyun kolu bu bilgisayarda kullanılamıyor", "unsupported")
	}
	var p struct {
		GamepadID string `json:"gamepadId"`
		SDP       string `json:"sdp"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	switch msg.Method {
	case "gamepad.status":
		return g.Status(c.ctx, c.ClientID()), nil
	case "gamepad.start":
		res, err := g.Start(c.ctx, c)
		if err != nil {
			return nil, c.gamepadErr(err)
		}
		if c.ctx.Err() != nil { // açılırken bağlantı kapandı
			g.ConnClosed(c)
		}
		return res, nil
	}
	if p.GamepadID == "" {
		return nil, newErr(protocol.CodeInvalidParams, "gamepadId gerekli")
	}
	var err error
	switch msg.Method {
	case "gamepad.answer":
		if p.SDP == "" {
			return nil, newErr(protocol.CodeInvalidParams, "sdp gerekli")
		}
		err = g.Answer(c, p.GamepadID, p.SDP)
	case "gamepad.stop":
		err = g.Stop(c, p.GamepadID)
	}
	if err != nil {
		return nil, c.gamepadErr(err)
	}
	return struct{}{}, nil
}
