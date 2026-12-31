package server

import (
	"encoding/base64"
	"fmt"
	"path/filepath"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/sharedtime"
)

// Gerçek motorla: bağ kurma yetkisi, durum ve anahtarın hiçbir yerde görünmemesi.
func TestSharedTimeLink(t *testing.T) {
	e, _, b, _ := balanceEnv(t)
	c := e.pairedClient("telefon")
	if !b.Info().Shares {
		t.Skip("motor 1.6 öncesi")
	}
	if _, ok := resultOf(t, c.call("balance.get", map[string]any{}))["links"]; ok {
		t.Fatal("hizmet yokken links gelmemeli")
	}
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	self := sharedtime.Peer{ID: "bu", Name: "Bu PC", Host: "192.168.1.5", Port: 47800, Fingerprint: strings.Repeat("1", 64)}
	s, err := sharedtime.Open(sharedtime.Options{DB: d, Self: func() (sharedtime.Peer, error) { return self, nil }, Exchange: b.Exchange,
		Known: func(sid string) bool { return sid == kidSID }})
	if err != nil {
		t.Fatal(err)
	}
	e.control.d.Shared = s
	if got := resultOf(t, c.call("balance.linkInfo", map[string]any{})); got["id"] != "bu" || got["fingerprint"] != self.Fingerprint {
		t.Fatalf("%v", got)
	}
	key := base64.StdEncoding.EncodeToString([]byte(strings.Repeat("k", 32)))
	id := strings.Repeat("a", 32)
	link := map[string]any{"id": id, "key": key, "sid": kidSID,
		"peer": map[string]any{"id": "salon", "name": "Salon PC", "host": "192.168.1.6", "port": 47800, "fingerprint": strings.Repeat("2", 64)}}
	if got := reasonOf(t, c.call("balance.link", link)); got != "admin_required" {
		t.Fatalf("yetkisiz bağ: %q", got)
	}
	c.elevate()
	res := resultOf(t, c.call("balance.link", link))
	if l := res["links"].([]any); len(l) != 1 || l[0].(map[string]any)["peer"].(map[string]any)["name"] != "Salon PC" {
		t.Fatalf("%v", res["links"])
	}
	list, err := b.Exchange(t.Context(), []digitalbalance.Use{{SID: kidSID, Peer: "salon"}})
	if err != nil || len(list) != 1 || list[0].Day == "" {
		t.Fatalf("%v %v", list, err)
	}
	if got := errorOf(t, c.call("balance.unlink", map[string]any{"id": "yok"})).Code; got != "invalid_params" {
		t.Errorf("olmayan bağ: %s", got)
	}
	if res = resultOf(t, c.call("balance.unlink", map[string]any{"id": id})); len(res["links"].([]any)) != 0 {
		t.Fatalf("%v", res["links"])
	}
	log := fmt.Sprint(resultOf(t, c.call("audit.list", map[string]any{}))["entries"])
	if !strings.Contains(log, "cocuk, Salon PC") || strings.Contains(log, key) || strings.Contains(fmt.Sprint(res), key) {
		t.Errorf("günlük: %s", log)
	}
	if remotePolicy["balance.linkInfo"] != authz.Paired || localPolicy["balance.link"] != authz.Admin {
		t.Error("yetkiler")
	}
}
