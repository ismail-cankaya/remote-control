package server

import (
	"encoding/base64"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
)

// Yönetici Modu'nu telefonun parmak iziyle açma (7.6.0, ADR-0114, protocol/README.md §5.18). Yalnız dış
// kanaldadır: bilgisayarın başındaki parola yazar.

const maxTask = 200

func init() {
	for _, m := range []string{"elevation.nonce", "elevation.key"} {
		remotePolicy.Add(authz.Paired, m)
		strictFree[m] = true // kanıtını kendi taşır
	}
}

// elevationText telefonun imzaladığı metindir; task onaylanan işin telefonda görünen adıdır.
func elevationText(device, nonce, task string) string {
	return "rc-elevation\n" + device + "\n" + nonce + "\n" + task
}

// remoteElevation kumandaların `elevation.*` isteklerini işler.
func (c *conn) remoteElevation(msg protocol.Message) (any, *rpcError) {
	s, m, by := c.s, c.s.d.Authz, c.subject()
	if m == nil || !m.SupportsKey() || s.d.Parent == nil {
		if msg.Method == "elevation.nonce" || msg.Method == "elevation.key" {
			return nil, unavailableReason("Parmak iziyle onay bu bilgisayarda yok", "unsupported")
		}
		return elevation(c.ctx, m, by, msg.Method, msg.Params)
	}
	switch msg.Method {
	case "elevation.nonce":
		return map[string]any{"nonce": s.adminNonces.issue(by.ID, time.Now())}, nil
	case "elevation.key":
		return c.elevationKey(m, by, msg)
	case "elevation.begin":
		var p struct {
			Signature   string `json:"signature"`
			Task        string `json:"task"`
			IdleMinutes int    `json:"idleMinutes"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		if p.Signature == "" {
			break
		}
		if len(p.Signature) > 200 || len(p.Task) > maxTask || p.IdleMinutes < 0 || p.IdleMinutes > 60 {
			return nil, newErr(protocol.CodeInvalidParams, "signature, task ya da idleMinutes geçersiz")
		}
		st, err := m.BeginKey(c.ctx, by, func() error {
			nonce := s.adminNonces.take(by.ID, time.Now())
			if nonce == "" || s.verifyKey(by.ID, elevationText(s.d.ID.DeviceID, nonce, p.Task), p.Signature) != nil {
				return authz.ErrSignature
			}
			return nil
		}, time.Duration(p.IdleMinutes)*time.Minute)
		if err != nil {
			if e := elevationErr(err); e != nil {
				return nil, e
			}
			return nil, newErr(protocol.CodeInternal, "Yönetici Modu açılamadı")
		}
		return elevationStatus(m, by.ID, st), nil
	}
	return elevation(c.ctx, m, by, msg.Method, msg.Params)
}

// elevationKey kumandanın onay anahtarını parolayla tanıtır; boş anahtar kaldırır ve kanıt istemez.
func (c *conn) elevationKey(m *authz.Manager, by authz.Subject, msg protocol.Message) (any, *rpcError) {
	var p struct {
		Key      string `json:"key"`
		Account  string `json:"account"`
		Password string `json:"password"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	if len(p.Password) > maxPassword || len(p.Account) > maxAccount {
		return nil, newErr(protocol.CodeInvalidParams, "kanıt çok uzun")
	}
	der, e := quickKeyDER(p.Key)
	if e != nil {
		return nil, e
	}
	var g authz.Grant
	if len(der) > 0 {
		var err error
		if g, err = m.Prove(c.ctx, by, msg.Method, strings.TrimSpace(p.Account), p.Password); err != nil {
			return nil, c.s.parentErr(msg.Method, err)
		}
	} else {
		m.Note(by, msg.Method)
	}
	if err := c.s.d.Parent.SetQuickKey(by.ID, der, g); err != nil {
		return nil, c.s.parentErr(msg.Method, err)
	}
	return elevationStatus(m, by.ID, m.Status(by.ID)), nil
}

// quickKeyDER base64 açık anahtarı çözer; boş metin boş döner.
func quickKeyDER(key string) ([]byte, *rpcError) {
	der, err := base64.StdEncoding.DecodeString(key)
	if err == nil && len(der) > 0 {
		_, err = quickKeyOf(der)
	}
	if err != nil || len(der) > 200 {
		return nil, newErr(protocol.CodeInvalidParams, "key P-256 açık anahtarı olmalı")
	}
	return der, nil
}
