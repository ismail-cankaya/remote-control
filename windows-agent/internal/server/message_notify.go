package server

import (
	"context"
	"strings"
	"sync"
	"time"
)

// Mesaj bildirimleri (ADR-0066 §6): konuşma açıkken gelen mesaj hemen okunur ve bildirilmez;
// kısa süre sonra hâlâ okunmamışsa bilgisayarda oturum yardımcısı, telefonda /alerts bildirir.

// messageNotifyDelay, açık konuşmanın mesajı okundu saymasına tanınan süredir.
var messageNotifyDelay = 1500 * time.Millisecond

// maxNoticeText, bildirimde görünen en çok karakterdir.
const maxNoticeText = 200

// MessageAlerts, okunmamış mesaj uyarılarıdır.
type MessageAlerts interface {
	SetMessage(client string, messageID int64, count int, text string)
	ClearMessage(client string)
}

// messageNotices: okuma ile bildirim yarışmasın, kaldırma hep gösterimden sonra gelsin.
type messageNotices struct{ pc, client sync.Mutex }

// notifyLater, gelen mesajı biraz sonra bildirir. toPC: mesaj bilgisayara geldi.
func (s *ControlServer) notifyLater(client string, toPC bool) {
	time.AfterFunc(messageNotifyDelay, func() { s.notifyMessages(client, toPC) })
}

// notifyAllMessages okunmamış mesajları bildirir: oturum açılınca ve servis başlayınca.
func (s *ControlServer) notifyAllMessages() {
	if s.d.Messages == nil {
		return
	}
	for _, d := range s.d.Store.List() {
		s.notifyMessages(d.ClientID, true)
		s.notifyMessages(d.ClientID, false)
	}
}

// notifyMessages bir tarafın bildirimini konuşmanın güncel hâline getirir.
func (s *ControlServer) notifyMessages(client string, toPC bool) {
	if s.d.Messages == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if toPC {
		s.notices.pc.Lock()
		defer s.notices.pc.Unlock()
		s.notifyPC(ctx, client)
		return
	}
	if s.d.MessageAlerts == nil {
		return
	}
	s.notices.client.Lock()
	defer s.notices.client.Unlock()
	m, n, err := s.d.Messages.Newest(ctx, client, false)
	switch {
	case err != nil:
		s.d.Log.Warn("okunmamış mesajlar okunamadı", "err", err)
	case n == 0:
		s.d.MessageAlerts.ClearMessage(client)
	default:
		s.d.MessageAlerts.SetMessage(client, m.ID, n, noticeText(m.Text))
	}
}

func (s *ControlServer) notifyPC(ctx context.Context, client string) {
	h := s.helper()
	if h == nil {
		return // oturum açılınca notifyAllMessages
	}
	m, n, err := s.d.Messages.Newest(ctx, client, true)
	if err != nil {
		s.d.Log.Warn("okunmamış mesajlar okunamadı", "err", err)
		return
	}
	if n == 0 {
		if _, err := h.Call(ctx, "message.clear", map[string]any{"clientId": client}); err != nil {
			s.d.Log.Warn("mesaj bildirimi kaldırılamadı", "err", err)
		}
		return
	}
	done, err := s.d.Messages.Notified(ctx, client)
	if err != nil || done >= m.ID {
		return
	}
	name := ""
	for _, d := range s.d.Store.List() {
		if d.ClientID == client {
			name = d.Name
		}
	}
	if _, err := h.Call(ctx, "message.notify", map[string]any{
		"clientId": client, "name": name, "text": noticeText(m.Text), "count": n}); err != nil {
		s.d.Log.Warn("mesaj bildirimi gösterilemedi", "err", err)
		return
	}
	if err := s.d.Messages.SetNotified(ctx, client, m.ID); err != nil {
		s.d.Log.Warn("mesaj bildirimi yazılamadı", "err", err)
	}
}

// noticeText metnin tek satıra indirilmiş başıdır.
func noticeText(s string) string {
	r := []rune(strings.Join(strings.Fields(s), " "))
	if len(r) > maxNoticeText {
		return string(r[:maxNoticeText-1]) + "…"
	}
	return string(r)
}
