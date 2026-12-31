package server

import (
	"context"
	"errors"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/messaging"
	"remotecontrol/windows-agent/internal/protocol"
)

// Mesajlaşma (ADR-0066, protocol/README.md §5.21). Kumanda yalnız kendi konuşmasını görür;
// yerel kanal hangi kumandayla konuştuğunu clientId ile söyler.

const (
	eventMessageReceived = "message.received"
	eventMessageRead     = "message.read"
)

func init() {
	remotePolicy.Add(authz.Paired, "message.send", "message.list", "message.read")
	localPolicy.Add(authz.Paired, "message.send", "message.list", "message.read", "message.conversations")
}

func side(pc bool) string {
	if pc {
		return "pc"
	}
	return "client"
}

func messageJSON(m messaging.Message) map[string]any {
	return map[string]any{"id": m.ID, "key": m.Key, "from": side(m.FromPC), "text": m.Text,
		"at": m.At.UTC().Format("2006-01-02T15:04:05.000Z07:00"), "read": m.Read}
}

func messageErr(err error) *rpcError {
	switch {
	case errors.Is(err, messaging.ErrInvalidText):
		return newErr(protocol.CodeInvalidParams, "text boş olamaz ve en çok 4000 karakter olabilir")
	case errors.Is(err, messaging.ErrInvalidKey):
		return newErr(protocol.CodeInvalidParams, "key geçersiz ya da başka bir mesajda kullanılmış")
	}
	return newErr(protocol.CodeInternal, "Mesajlara erişilemedi")
}

// message iki kanalın `message.*` isteklerini işler. remote: isteği gönderen kumanda; yerel
// kanalda boştur ve konuşma clientId'den okunur.
func (s *ControlServer) message(ctx context.Context, remote string, by authz.Subject, msg protocol.Message) (any, *rpcError) {
	st := s.d.Messages
	if st == nil {
		return nil, errUnavailable("Mesajlaşma bu bilgisayarda kullanılamıyor")
	}
	if msg.Method == "message.conversations" {
		return s.conversations(ctx)
	}
	var p struct {
		ClientID string `json:"clientId"`
		Key      string `json:"key"`
		Text     string `json:"text"`
		Before   int64  `json:"before"`
		Limit    int    `json:"limit"`
		UpTo     int64  `json:"upTo"`
	}
	if err := decodeParams(msg.Params, &p); err != nil {
		return nil, err
	}
	pc, client := remote == "", remote
	if pc {
		client = p.ClientID
	}
	if !s.paired(client) {
		return nil, newErr(protocol.CodeInvalidParams, "cihaz eşleşmemiş")
	}
	switch msg.Method {
	case "message.send":
		m, fresh, err := st.Send(ctx, client, pc, p.Key, p.Text)
		if err != nil {
			return nil, messageErr(err)
		}
		if !s.paired(client) { // kaydedilirken eşleşme kaldırıldı
			s.forgetMessages(client)
			return nil, newErr(protocol.CodeInvalidParams, "cihaz eşleşmemiş")
		}
		if fresh {
			if s.d.Authz != nil && (pc || !s.strict()) { // sıkı modda yetki kapısı yazdı
				s.d.Authz.Note(by, msg.Method)
			}
			s.announceMessage(client, eventMessageReceived, map[string]any{"message": messageJSON(m)})
			s.notifyLater(client, !pc)
		}
		return map[string]any{"message": messageJSON(m)}, nil
	case "message.list":
		if p.Before < 0 || p.Limit < 0 || p.Limit > messaging.MaxPage {
			return nil, newErr(protocol.CodeInvalidParams, "limit en çok 100 olabilir")
		}
		list, more, err := st.List(ctx, client, p.Before, p.Limit)
		if err != nil {
			return nil, messageErr(err)
		}
		unread, err := st.Unread(ctx, client, pc)
		if err != nil {
			return nil, messageErr(err)
		}
		out := make([]map[string]any, 0, len(list))
		for _, m := range list {
			out = append(out, messageJSON(m))
		}
		return map[string]any{"messages": out, "more": more, "unread": unread}, nil
	case "message.read":
		if p.UpTo <= 0 {
			return nil, newErr(protocol.CodeInvalidParams, "upTo gerekli")
		}
		changed, err := st.Read(ctx, client, pc, p.UpTo)
		if err != nil {
			return nil, messageErr(err)
		}
		if changed {
			s.announceMessage(client, eventMessageRead, map[string]any{"by": side(pc), "upTo": p.UpTo})
			go s.notifyMessages(client, pc) // bildirim okundukça kalkar
		}
		unread, err := st.Unread(ctx, client, pc)
		if err != nil {
			return nil, messageErr(err)
		}
		return map[string]any{"unread": unread}, nil
	}
	return nil, unknownMethod(msg.Method)
}

func (s *ControlServer) conversations(ctx context.Context) (any, *rpcError) {
	list, err := s.d.Messages.Conversations(ctx)
	if err != nil {
		return nil, messageErr(err)
	}
	byID := map[string]messaging.Conversation{}
	for _, c := range list {
		byID[c.ClientID] = c
	}
	// Hiç konuşulmamış cihaz da listededir: ilk mesajı bilgisayar yazabilir.
	out := []map[string]any{}
	for _, d := range s.d.Store.List() {
		row := map[string]any{"clientId": d.ClientID, "name": d.Name, "platform": d.Platform, "unread": 0}
		if c, ok := byID[d.ClientID]; ok {
			row["last"], row["unread"] = messageJSON(c.Last), c.Unread
		}
		out = append(out, row)
	}
	return map[string]any{"conversations": out}, nil
}

func (s *ControlServer) paired(client string) bool {
	if client == "" {
		return false
	}
	for _, d := range s.d.Store.List() {
		if d.ClientID == client {
			return true
		}
	}
	return false
}

// announceMessage olayı konuşmanın iki tarafına yollar; yavaş bir bağlantı göndereni bekletmez.
// Taraflar mesajları numarasına göre sıralar, olayların varış sırası önemsizdir.
func (s *ControlServer) announceMessage(client, event string, data map[string]any) {
	s.reg.each(func(c *conn) {
		if c.ClientID() != client {
			return
		}
		go func() {
			if s.strictDenied(client) {
				c.sendEvent(event, map[string]any{}) // sıkı mod: içerik yetkisiz cihaza gitmez
				return
			}
			c.sendEvent(event, data)
		}()
	})
	if s.localEvent == nil {
		return
	}
	local := map[string]any{"clientId": client}
	for k, v := range data {
		local[k] = v
	}
	s.localEvent(event, local)
}

// forgetMessages eşleşmesi kaldırılan kumandanın konuşmasını ve hızlı işlem anahtarını siler.
func (s *ControlServer) forgetMessages(client string) {
	if b := s.d.Parent; b != nil { // hızlı işlem onayı da eşleşmeyle biter
		if err := b.SetQuickKey(remotePrefix+client, nil, authz.Grant{}); err != nil {
			s.d.Log.Warn("onay anahtarı silinemedi", "err", err)
		}
	}
	if s.d.Messages == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := s.d.Messages.Delete(ctx, client); err != nil {
		s.d.Log.Error("konuşma silinemedi; temizlikte yeniden denenecek", "err", err)
	}
	go func() {
		s.notifyMessages(client, true)
		s.notifyMessages(client, false)
	}()
}
