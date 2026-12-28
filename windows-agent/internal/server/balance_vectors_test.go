package server

import (
	"encoding/json"
	"os"
	"reflect"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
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

// Örnekler digital-balance'ınkilerdir (protocol/digitalbalance/SOURCE): motorun yanıtı kumandaya
// olduğu gibi gider, yalnız parolanın ve onay anahtarının durumu eklenir.
func TestBalanceVectors(t *testing.T) {
	b, err := os.ReadFile("../../../protocol/digitalbalance/messages.json")
	if err != nil {
		t.Fatal(err)
	}
	var list []struct {
		Method string                `json:"method"`
		Result json.RawMessage       `json:"result"`
		Error  *digitalbalance.Error `json:"error"`
	}
	if err := json.Unmarshal(b, &list); err != nil {
		t.Fatal(err)
	}
	if len(list) < 80 {
		t.Fatalf("%d örnek", len(list))
	}
	e, _, _, _ := balanceEnvAt(t, "")
	for i, x := range list {
		if x.Error != nil && x.Error.Code == protocol.CodeUnknownMethod {
			continue // sürüm uyuşmazlığı diye çevrilir (TestBalanceErrPassesThrough)
		}
		if x.Error != nil {
			got := balanceErr(x.Error)
			raw, _ := json.Marshal(got.data)
			var data map[string]any
			_ = json.Unmarshal(raw, &data)
			if got.code != x.Error.Code || data["reason"] != x.Error.Data["reason"] {
				t.Errorf("%d %s: %+v, beklenen %+v", i, x.Method, got, x.Error)
			}
			continue
		}
		var want, got map[string]any
		if err := json.Unmarshal(x.Result, &want); err != nil {
			t.Fatal(err)
		}
		raw, _ := json.Marshal(e.control.balanceView(authz.Subject{ID: "yerel", Local: true}, x.Result))
		_ = json.Unmarshal(raw, &got)
		if got["parent"] == nil {
			t.Errorf("%d %s: parent yok", i, x.Method)
		}
		delete(got, "parent")
		if !reflect.DeepEqual(got, want) {
			t.Errorf("%d %s: %v, beklenen %v", i, x.Method, got, want)
		}
	}
}
