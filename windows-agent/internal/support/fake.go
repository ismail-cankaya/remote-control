package support

import (
	"context"
	"encoding/json"
	"log/slog"
	"time"
)

// NewFakeManager, soruyu hep onaylayan ve hiçbir şey göstermeyen sahte masaüstüyle çalışır; yalnız
// rc-testagent (birlikte çalışma testleri) içindir. Bilet open'a verilir.
func NewFakeManager(open func(ticket string), record func(Party, string, string, string), log *slog.Logger) *Manager {
	return New(Options{Helper: func() Caller { return devDesk{open} }, Record: record, Log: log,
		LeaveTimeout: 500 * time.Millisecond})
}

type devDesk struct{ open func(string) }

func (d devDesk) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	switch method {
	case "support.confirm":
		return json.RawMessage(`{"approved":true,"media":["pcMic","adminMic","pcCam","adminCam"]}`), nil
	case "support.ready":
		return json.RawMessage(`{"locked":false}`), nil
	case "support.open":
		b, _ := json.Marshal(params)
		var p struct {
			Ticket string `json:"ticket"`
		}
		_ = json.Unmarshal(b, &p)
		d.open(p.Ticket)
	case "support.watch":
		select {
		case <-ctx.Done():
			return nil, ctx.Err()
		case <-time.After(time.Second):
		}
		return json.RawMessage(`{"reason":""}`), nil
	}
	return json.RawMessage(`{}`), nil
}
