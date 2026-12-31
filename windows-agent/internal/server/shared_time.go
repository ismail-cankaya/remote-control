package server

import (
	"errors"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/sharedtime"
)

// Ortak süre (7.5.1, ADR-0112, protocol/README.md §5.23): kumanda iki bilgisayarı birbirine tanıtır,
// ajanlar süreyi aralarında bildirir.

func init() {
	for _, p := range []authz.Policy{remotePolicy, localPolicy} {
		p.Add(authz.Paired, "balance.linkInfo")
		p.Add(authz.Admin, "balance.link", "balance.unlink")
	}
}

// sharing: motor başka bilgisayarda geçen süreyi sınırdan düşebiliyor.
func (s *ControlServer) sharing() bool {
	return s.d.Shared != nil && s.d.Balance != nil && s.d.Balance.Info().Shares
}

// sharedTime bağlarla ilgili istekleri işler; bilgi isteği dışındakilerin yanıtı güncel durumdur.
func (s *ControlServer) sharedTime(msg protocol.Message) (any, *rpcError) {
	if !s.sharing() {
		return nil, unavailableReason("Dijital denge ortak süreyi desteklemiyor", "update_required")
	}
	var err error
	switch msg.Method {
	case "balance.linkInfo":
		self, err := s.d.Shared.Self()
		if err != nil {
			return nil, newErr(protocol.CodeUnavailable, "Bilgisayar yerel ağda değil")
		}
		return self, nil
	case "balance.link":
		var l sharedtime.Link
		if err := decodeParams(msg.Params, &l); err != nil {
			return nil, err
		}
		err = s.d.Shared.Add(l)
	default:
		var p struct {
			ID string `json:"id"`
		}
		if err := decodeParams(msg.Params, &p); err != nil {
			return nil, err
		}
		err = s.d.Shared.Remove(p.ID)
	}
	switch {
	case err == nil:
		return nil, nil
	case errors.Is(err, sharedtime.ErrInvalid), errors.Is(err, sharedtime.ErrNone):
		return nil, newErr(protocol.CodeInvalidParams, "Bağ ya da hesap geçersiz")
	case errors.Is(err, sharedtime.ErrTooMany):
		return nil, newErr(protocol.CodeConflict, "Çok fazla ortak süre var")
	}
	s.d.Log.Error("ortak süre kaydedilemedi", "err", err)
	return nil, newErr(protocol.CodeInternal, "Ortak süre kaydedilemedi")
}

// linkDetail günlüğe yazılacak hesap ve bilgisayardır; anahtar yazılmaz.
func (s *ControlServer) linkDetail(msg protocol.Message) string {
	var l sharedtime.Link
	if s.d.Shared == nil || decodeParams(msg.Params, &l) != nil {
		return ""
	}
	if msg.Method == "balance.unlink" {
		for _, x := range s.d.Shared.Links() {
			if x.ID == l.ID {
				l = x
			}
		}
	}
	if l.SID == "" {
		return ""
	}
	return shortName(s.accountOf(l.SID).Name) + ", " + l.Peer.Name
}

// linksJSON bağlar ve öbür bilgisayarın son haber verdiği andır.
func (s *ControlServer) linksJSON() []map[string]any {
	out := []map[string]any{}
	for _, l := range s.d.Shared.Links() {
		x := map[string]any{"id": l.ID, "sid": l.SID, "peer": map[string]string{"id": l.Peer.ID, "name": l.Peer.Name}}
		if !l.Seen.IsZero() {
			x["seenAt"] = l.Seen.UTC().Format(time.RFC3339)
		}
		out = append(out, x)
	}
	return out
}
