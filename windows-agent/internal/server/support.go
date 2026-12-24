package server

import (
	"errors"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/support"
)

// Görüşme (ADR-0067, protocol/README.md §5.22).

// SupportService, görüşme yöneticisidir (support.Manager).
type SupportService interface {
	Active() bool
	Prompting() bool
	Request(owner support.Party, client string, media []support.Medium) (id string, err error)
	Join(p support.Party, ticket string) (support.Joined, error)
	Offer(p support.Party, id, sdp string) error
	Answer(p support.Party, id, sdp string) error
	Connected(p support.Party, id string) error
	Close(p support.Party, id string, md support.Medium, failed bool) error
	End(p support.Party, id, reason string) error
	Left(p support.Party, id string)
	ConnClosed(p support.Party)
	Revoke(p support.Party, reason string)
}

// supportLocal, masaüstü uygulamasının görüşme metotlarıdır.
var supportLocal = []string{"support.join", "support.offer", "support.connected", "support.close", "support.end", "support.left"}

// SupportRecord, görüşme olaylarını denetim günlüğüne yazar; p kumandanın bağlantısıdır.
func SupportRecord(m *authz.Manager) func(p support.Party, action, result, detail string) {
	return func(p support.Party, action, result, detail string) {
		if c, ok := p.(*conn); ok && m != nil {
			m.Record(c.subject(), action, result, detail)
		}
	}
}

// Name ve SendEvent, localConn'u görüşmenin bir ucu (support.Party) yapar.
func (c *localConn) Name() string                    { return c.subject.Name }
func (c *localConn) SendEvent(name string, data any) { c.sendEvent(name, data) }

func (s *ControlServer) callActive() bool { return s.d.Support != nil && s.d.Support.Active() }

func (s *ControlServer) screenActive() bool {
	a, ok := s.d.Screen.(interface{ Active() bool })
	return ok && a.Active()
}

func (s *ControlServer) supportErr(err error) *rpcError {
	var wait *support.CooldownError
	switch {
	case err == nil:
		return nil
	case errors.As(err, &wait):
		return &rpcError{code: protocol.CodeUnavailable, message: "Az önce kabul edilmedi; biraz sonra yeniden deneyin",
			data: map[string]any{"reason": "cooldown", "retryAfter": seconds(wait.RetryAfter)}}
	case errors.Is(err, support.ErrBusy):
		return unavailableReason("Başka bir görüşme sürüyor", "busy")
	case errors.Is(err, support.ErrNoSession):
		return unavailableReason("PC'de oturum açık değil", "no_session")
	case errors.Is(err, support.ErrNoCall):
		return unavailableReason("Görüşme sürmüyor", "no_call")
	case errors.Is(err, support.ErrMediaNotAllowed):
		return &rpcError{code: protocol.CodePermissionDenied, message: "Bu ortam kabul edilmedi", data: map[string]string{"reason": "media_not_allowed"}}
	case errors.Is(err, support.ErrBadSDP):
		return newErr(protocol.CodeInvalidParams, "SDP çözülemedi")
	case errors.Is(err, support.ErrBadMedia):
		return newErr(protocol.CodeInvalidParams, "media en az bir tanınan ortam içermeli")
	}
	s.d.Log.Error("görüşme hatası", "err", err)
	return newErr(protocol.CodeInternal, "Görüşme işlemi yapılamadı")
}

// support, `support.*` isteklerini iki kanal için işler; hangi ucun neyi yapabildiğini
// görüşme yöneticisi denetler.
func (s *ControlServer) support(p support.Party, client string, msg protocol.Message) (any, *rpcError) {
	sup := s.d.Support
	if sup == nil {
		return nil, unavailableReason("Görüşme bu bilgisayarda kullanılamıyor", "unsupported")
	}
	var q struct {
		CallID string   `json:"callId"`
		Media  []string `json:"media"`
		Medium string   `json:"medium"`
		SDP    string   `json:"sdp"`
		Ticket string   `json:"ticket"`
		Reason string   `json:"reason"`
		Failed bool     `json:"failed"`
	}
	if err := decodeParams(msg.Params, &q); err != nil {
		return nil, err
	}
	var err error
	switch msg.Method {
	case "support.request":
		media, perr := support.ParseMedia(q.Media)
		if perr != nil {
			return nil, s.supportErr(perr)
		}
		if s.screenActive() {
			return nil, unavailableReason("Ekran yayını sürerken görüşme başlatılamaz", "screen_active")
		}
		id, rerr := sup.Request(p, client, media)
		if rerr != nil {
			return nil, s.supportErr(rerr)
		}
		return map[string]any{"callId": id, "timeoutSeconds": 60}, nil
	case "support.join":
		j, jerr := sup.Join(p, q.Ticket)
		if jerr != nil {
			return nil, s.supportErr(jerr)
		}
		return j, nil
	case "support.offer":
		err = sup.Offer(p, q.CallID, q.SDP)
	case "support.answer":
		err = sup.Answer(p, q.CallID, q.SDP)
	case "support.connected":
		err = sup.Connected(p, q.CallID)
	case "support.close":
		err = sup.Close(p, q.CallID, support.Medium(q.Medium), q.Failed)
	case "support.end":
		err = sup.End(p, q.CallID, q.Reason)
	case "support.left":
		sup.Left(p, q.CallID)
	default:
		return nil, unknownMethod(msg.Method)
	}
	if rerr := s.supportErr(err); rerr != nil {
		return nil, rerr
	}
	return struct{}{}, nil
}
