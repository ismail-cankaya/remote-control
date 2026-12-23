package server

import (
	"context"
	"encoding/hex"
	"encoding/json"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/protocol"
)

// Denetim günlüğünü okuma (protocol/README.md §5.19); iki kanalda aynıdır.

var auditMethods = []string{"audit.list", "audit.verify"}

func init() {
	remotePolicy.Add(authz.Admin, auditMethods...)
	localPolicy.Add(authz.Admin, auditMethods...)
}

type auditMark struct {
	ID   int64     `json:"id"`
	At   time.Time `json:"at"`
	Hash string    `json:"hash"`
}

// auditNextPage: sonraki sayfalar günlüğe ayrıca yazılmaz; yoksa günlüğü okumak günlüğü doldurur.
func auditNextPage(msg protocol.Message) bool {
	var p struct {
		Before int64 `json:"before"`
	}
	return msg.Method == "audit.list" && json.Unmarshal(msg.Params, &p) == nil && p.Before > 0
}

func auditCall(ctx context.Context, m *authz.Manager, msg protocol.Message) (any, *rpcError) {
	if m == nil {
		return nil, elevationErr(authz.ErrAuditUnavailable)
	}
	log := m.Audit()
	if log == nil {
		return nil, elevationErr(authz.ErrAuditUnavailable)
	}
	if msg.Method == "audit.verify" {
		return auditVerify(ctx, log, msg.Params)
	}
	return auditList(ctx, log, msg.Params)
}

func auditList(ctx context.Context, log *audit.Log, raw json.RawMessage) (any, *rpcError) {
	var p struct {
		From     *time.Time `json:"from"`
		To       *time.Time `json:"to"`
		ClientID string     `json:"clientId"`
		Result   string     `json:"result"`
		Before   int64      `json:"before"`
		Limit    int        `json:"limit"`
	}
	if err := decodeParams(raw, &p); err != nil {
		return nil, err
	}
	switch p.Result {
	case "", audit.ResultAllowed, audit.ResultDenied, audit.ResultFailed:
	default:
		return nil, newErr(protocol.CodeInvalidParams, "result allowed, denied ya da failed olmalı")
	}
	if p.Before < 0 || p.Limit < 0 || p.Limit > audit.MaxPage {
		return nil, newErr(protocol.CodeInvalidParams, "limit en çok 100 olabilir")
	}
	f := audit.Filter{ClientID: p.ClientID, Result: p.Result, Before: p.Before, Limit: p.Limit}
	if p.From != nil {
		f.From = *p.From
	}
	if p.To != nil {
		f.To = *p.To
	}
	rows, more, err := log.List(ctx, f)
	if err != nil {
		return nil, newErr(protocol.CodeInternal, "Günlük okunamadı")
	}
	entries := make([]map[string]any, 0, len(rows))
	for _, r := range rows {
		e := map[string]any{"id": r.ID, "at": r.At.UTC().Format(time.RFC3339), "clientId": r.ClientID,
			"clientName": r.ClientName, "action": r.Action, "result": r.Result}
		if r.Detail != "" {
			e["detail"] = r.Detail
		}
		entries = append(entries, e)
	}
	res := map[string]any{"entries": entries, "more": more}
	if p.Before == 0 {
		clients, err := log.Clients(ctx)
		if err != nil {
			return nil, newErr(protocol.CodeInternal, "Günlük okunamadı")
		}
		list := make([]map[string]string, 0, len(clients))
		for _, c := range clients {
			list = append(list, map[string]string{"id": c.ID, "name": c.Name})
		}
		res["clients"] = list
	}
	return res, nil
}

func auditVerify(ctx context.Context, log *audit.Log, raw json.RawMessage) (any, *rpcError) {
	var p struct {
		Known *auditMark `json:"known"`
	}
	if err := decodeParams(raw, &p); err != nil {
		return nil, err
	}
	var known *audit.Mark
	if k := p.Known; k != nil {
		h, err := hex.DecodeString(k.Hash)
		if err != nil || len(h) != 32 || k.ID <= 0 {
			return nil, newErr(protocol.CodeInvalidParams, "known geçersiz")
		}
		known = &audit.Mark{ID: k.ID, At: k.At, Hash: h}
	}
	rep, err := log.Verify(ctx, known)
	if err != nil {
		return nil, newErr(protocol.CodeInternal, "Günlük doğrulanamadı")
	}
	problems := make([]map[string]any, 0, len(rep.Problems))
	for _, x := range rep.Problems {
		problems = append(problems, map[string]any{"kind": x.Kind, "from": x.From, "to": x.To})
	}
	res := map[string]any{"ok": len(problems) == 0, "checked": rep.Checked, "problems": problems}
	if l := rep.Last; l != nil {
		res["last"] = auditMark{ID: l.ID, At: l.At.UTC(), Hash: hex.EncodeToString(l.Hash)}
	}
	return res, nil
}
