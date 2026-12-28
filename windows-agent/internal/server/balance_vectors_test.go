package server

import (
	"encoding/json"
	"testing"

	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/protocol"
)

// Köprü motorun hata kodlarını ve nedenlerini değiştirmeden iletir.
func TestBalanceErrPassesThrough(t *testing.T) {
	e := balanceErr(&digitalbalance.Error{Code: protocol.CodeConflict, Message: "m", Data: map[string]any{"reason": "answered"}})
	raw, _ := json.Marshal(e.data)
	if e.code != protocol.CodeConflict || e.message != "m" || string(raw) != `{"reason":"answered"}` {
		t.Errorf("%+v", e)
	}
	for err, want := range map[error]string{
		digitalbalance.ErrNoEngine: "balance_stopped", digitalbalance.ErrUpdate: "update_required",
		&digitalbalance.Error{Code: protocol.CodeUnknownMethod}: "update_required",
	} {
		if got := balanceErr(err).data.(map[string]string)["reason"]; got != want {
			t.Errorf("%v: %q", err, got)
		}
	}
	if e := balanceErr(&digitalbalance.Error{Code: protocol.CodeInvalidParams, Message: "x"}); e.data != nil {
		t.Errorf("boş veri %v", e.data)
	}
}
