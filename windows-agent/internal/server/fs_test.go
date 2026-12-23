package server

import (
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/fsops"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/transfer"
)

type fsEnv struct {
	*pcEnv
	root string
}

func longTempDir(t *testing.T) string {
	t.Helper()
	d := t.TempDir()
	p, _ := windows.UTF16PtrFromString(d)
	buf := make([]uint16, windows.MAX_LONG_PATH)
	n, err := windows.GetLongPathName(p, &buf[0], uint32(len(buf)))
	if err != nil {
		t.Fatal(err)
	}
	return windows.UTF16ToString(buf[:n])
}

func newFSEnv(t *testing.T, withHelper bool) *fsEnv {
	t.Helper()
	root := longTempDir(t)
	if err := os.MkdirAll(filepath.Join(root, "Gizli"), 0o755); err != nil {
		t.Fatal(err)
	}
	fs := fsops.New(fsops.Options{Forbidden: []string{filepath.Join(root, "Gizli")}})
	var pe *pcEnv
	pe = newPCEnvWith(t, withHelper, func(d *ControlDeps) {
		st := d.Store
		d.FS = fs
		d.Files = transfer.New(fs, func(tok string) (string, bool) {
			dev, ok := st.FindByToken(tok)
			return dev.ClientID, ok
		}, transfer.Options{})
	})
	return &fsEnv{pcEnv: pe, root: root}
}

func (fe *fsEnv) write(name, content string) string {
	fe.t.Helper()
	p := filepath.Join(fe.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		fe.t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		fe.t.Fatal(err)
	}
	return p
}

var fsMethods = []string{"fs.roots", "fs.list", "fs.search", "fs.stat", "fs.mkdir", "fs.rename", "fs.delete"}

func TestFsMethodsRequirePairing(t *testing.T) {
	fe := newFSEnv(t, true)
	c := fe.dial()
	c.hello("")
	for _, m := range fsMethods {
		if e := errorOf(t, c.call(m, map[string]any{"path": fe.root})); e.Code != protocol.CodeUnauthorized {
			t.Errorf("%s: %s", m, e.Code)
		}
	}
}

func TestFsListAndStat(t *testing.T) {
	fe := newFSEnv(t, false)
	fe.write("a.txt", "merhaba")
	fe.write(`klasor\x`, "")
	c := fe.paired()

	roots := resultOf(t, c.call("fs.roots", map[string]any{}))
	if roots["separator"] != `\` {
		t.Errorf("separator = %v", roots["separator"])
	}
	if rs, ok := roots["roots"].([]any); !ok || len(rs) == 0 {
		t.Errorf("roots = %v", roots["roots"])
	}

	l := resultOf(t, c.call("fs.list", map[string]any{"path": fe.root}))
	if l["path"] != fe.root || l["truncated"] != false {
		t.Errorf("list = %v", l)
	}
	names := map[string]map[string]any{}
	for _, e := range l["entries"].([]any) {
		m := e.(map[string]any)
		names[m["name"].(string)] = m
	}
	if a := names["a.txt"]; a == nil || a["type"] != "file" || a["size"] != float64(7) || a["linkTarget"] != nil {
		t.Errorf("a.txt = %v", a)
	}
	if k := names["klasor"]; k == nil || k["type"] != "dir" {
		t.Errorf("klasor = %v", k)
	}

	st := resultOf(t, c.call("fs.stat", map[string]any{"path": filepath.Join(fe.root, "a.txt")}))
	if st["path"] != filepath.Join(fe.root, "a.txt") || st["name"] != "a.txt" || st["size"] != float64(7) {
		t.Errorf("stat = %v", st)
	}

	if r := resultOf(t, c.call("fs.mkdir", map[string]any{"path": filepath.Join(fe.root, "Yeni")})); len(r) != 0 {
		t.Errorf("mkdir = %v", r)
	}
	r := resultOf(t, c.call("fs.rename", map[string]any{"path": filepath.Join(fe.root, "Yeni"), "newName": "Eski"}))
	if r["path"] != filepath.Join(fe.root, "Eski") {
		t.Errorf("rename = %v", r)
	}
}

func TestFsErrorCodes(t *testing.T) {
	fe := newFSEnv(t, false)
	fe.write("var.txt", "")
	c := fe.paired()
	cases := []struct {
		method string
		params map[string]any
		code   string
	}{
		{"fs.list", map[string]any{"path": filepath.Join(fe.root, "Gizli")}, protocol.CodePermissionDenied},
		{"fs.list", map[string]any{"path": filepath.Join(fe.root, "yok")}, protocol.CodeNotFound},
		{"fs.list", map[string]any{"path": `göreli`}, protocol.CodeInvalidParams},
		{"fs.list", map[string]any{}, protocol.CodeInvalidParams},
		{"fs.mkdir", map[string]any{"path": filepath.Join(fe.root, "var.txt")}, protocol.CodeConflict},
		{"fs.rename", map[string]any{"path": filepath.Join(fe.root, "var.txt"), "newName": `a\b`}, protocol.CodeInvalidParams},
		{"fs.stat", map[string]any{"path": filepath.Join(fe.root, "yok.txt")}, protocol.CodeNotFound},
		{"fs.delete", map[string]any{"paths": []string{}, "permanent": true}, protocol.CodeInvalidParams},
	}
	for _, cs := range cases {
		if e := errorOf(t, c.call(cs.method, cs.params)); e.Code != cs.code {
			t.Errorf("%s %v → %s, want %s", cs.method, cs.params, e.Code, cs.code)
		}
	}
}

func TestFsDeleteRecycleWithoutSession(t *testing.T) {
	fe := newFSEnv(t, false)
	p := fe.write("sil.txt", "x")
	c := fe.paired()
	m := c.call("fs.delete", map[string]any{"paths": []string{p}, "permanent": false})
	e := errorOf(t, m)
	if e.Code != protocol.CodeUnavailable {
		t.Fatalf("code = %s", e.Code)
	}
	var data struct{ Reason string }
	if err := json.Unmarshal(e.Data, &data); err != nil || data.Reason != "no_session" {
		t.Errorf("data = %s", e.Data)
	}
	if _, err := os.Stat(p); err != nil {
		t.Error("oturum yokken dosya silindi")
	}
}

func TestFsDeleteRecycleForwarded(t *testing.T) {
	fe := newFSEnv(t, true)
	p := fe.write("geri.txt", "x")
	alt := strings.ReplaceAll(p, `\`, `/`) // kumandanın yazımı; ajan çözüp yardımcıya gerçek yolu verir
	fe.helper.results["fs.recycle"] = fmt.Sprintf(`{"results":[{"path":%q,"ok":true}]}`, p)
	c := fe.paired()
	r := resultOf(t, c.call("fs.delete", map[string]any{"paths": []string{alt}, "permanent": false}))
	call := fe.helper.lastCall()
	if call.method != "fs.recycle" {
		t.Fatalf("yardımcı çağrısı = %+v", call)
	}
	var sent struct{ Paths []string }
	json.Unmarshal([]byte(call.params), &sent)
	if len(sent.Paths) != 1 || sent.Paths[0] != p {
		t.Errorf("yardımcıya giden yollar = %q", sent.Paths)
	}
	res := r["results"].([]any)
	if len(res) != 1 || res[0].(map[string]any)["path"] != alt || res[0].(map[string]any)["ok"] != true {
		t.Errorf("results = %v", res)
	}
}

func TestFsDeleteRecycleForbiddenNotForwarded(t *testing.T) {
	fe := newFSEnv(t, true)
	secret := fe.write(`Gizli\a.txt`, "x")
	c := fe.paired()
	r := resultOf(t, c.call("fs.delete", map[string]any{"paths": []string{secret}, "permanent": false}))
	res := r["results"].([]any)[0].(map[string]any)
	if res["ok"] != false || res["code"] != protocol.CodePermissionDenied {
		t.Errorf("sonuç = %v", res)
	}
	if call := fe.helper.lastCall(); call.method == "fs.recycle" {
		t.Error("yasak yol yardımcıya iletildi")
	}
}

func TestFsDeletePermanentPartial(t *testing.T) {
	fe := newFSEnv(t, false)
	secret := fe.write(`Gizli\anahtar.bin`, "x")
	ok := fe.write("silinecek.txt", "x")
	c := fe.paired()
	r := resultOf(t, c.call("fs.delete", map[string]any{"paths": []string{secret, ok, filepath.Join(fe.root, "yok")}, "permanent": true}))
	res := r["results"].([]any)
	want := []struct {
		ok   bool
		code any
	}{{false, protocol.CodePermissionDenied}, {true, nil}, {false, protocol.CodeNotFound}}
	for i, w := range want {
		m := res[i].(map[string]any)
		if m["ok"] != w.ok || m["code"] != w.code {
			t.Errorf("sonuç %d = %v", i, m)
		}
	}
	if _, err := os.Stat(secret); err != nil {
		t.Error("yasak dosya silindi")
	}
	if _, err := os.Stat(ok); !os.IsNotExist(err) {
		t.Error("dosya silinmedi")
	}
}

func TestCapabilitiesFsRecycleNoSession(t *testing.T) {
	fe := newFSEnv(t, false)
	c := fe.paired()
	cp, _ := caps(t, resultOf(t, c.call("device.capabilities", map[string]any{})))
	if cp["fs.read"] != "available" || cp["fs.search"] != "available" || cp["fs.write"] != "available" || cp["fs.recycle"] != "no_session" {
		t.Errorf("oturumsuz = %v", cp)
	}
	fe.sess.set(fe.helper)
	if _, err := c.read(3e9); err != nil { // capabilitiesChanged olayı
		t.Fatal(err)
	}
	cp, _ = caps(t, resultOf(t, c.call("device.capabilities", map[string]any{})))
	if cp["fs.recycle"] != "available" {
		t.Errorf("oturumlu = %v", cp)
	}
}

func TestFilesRouteUsesPairedToken(t *testing.T) {
	fe := newFSEnv(t, false)
	p := fe.write("indir.txt", "içerik")
	tok := pairViaQR(t, fe.env)
	hc := pinnedClient(fe.id.Fingerprint)
	get := func() int {
		req, _ := http.NewRequest("GET", fe.srv.URL+"/files/download?"+url.Values{"path": {p}}.Encode(), nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		resp, err := hc.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		return resp.StatusCode
	}
	if s := get(); s != 200 {
		t.Fatalf("eşleşmiş token → %d", s)
	}
	fe.store.Remove(phoneID)
	if s := get(); s != 401 {
		t.Errorf("iptal edilen token → %d", s)
	}
}

// Uzun adlı çok girdili klasörün yanıtı 1 MiB mesaj sınırını (§1) aşmamalı:
// liste kesilir ve truncated işaretlenir.
func TestFitListingRespectsMessageLimit(t *testing.T) {
	long := strings.Repeat("ğ", 120) // UTF-8'de 240 bayt
	var l fsops.Listing
	l.Path = `C:\Windows\WinSxS`
	l.Entries = []fsops.Entry{}
	for i := 0; i < 10000; i++ {
		l.Entries = append(l.Entries, fsops.Entry{Name: fmt.Sprintf("%s-%05d", long, i), Type: "file"})
	}
	got := fitListing(l, protocol.MaxMessageBytes)
	b, err := protocol.Encode(protocol.Message{Kind: protocol.KindResponse, ID: 1 << 40, Result: mustRaw(t, got)})
	if err != nil {
		t.Fatal(err)
	}
	if len(b) > protocol.MaxMessageBytes {
		t.Fatalf("yanıt %d bayt", len(b))
	}
	if !got.Truncated || len(got.Entries) == 0 || len(got.Entries) >= 10000 {
		t.Fatalf("truncated=%v girdi=%d", got.Truncated, len(got.Entries))
	}
	small := fsops.Listing{Path: `C:\`, Entries: l.Entries[:3]}
	if r := fitListing(small, protocol.MaxMessageBytes); r.Truncated || len(r.Entries) != 3 {
		t.Errorf("küçük liste değişti: %+v", r)
	}
}

func mustRaw(t *testing.T, v any) json.RawMessage {
	t.Helper()
	b, err := json.Marshal(v)
	if err != nil {
		t.Fatal(err)
	}
	return b
}

func TestFsSearch(t *testing.T) {
	fe := newFSEnv(t, false)
	want := fe.write(`klasor\Rapor.txt`, "abc")
	fe.write(`Gizli\rapor.txt`, "")
	c := fe.paired()
	r := resultOf(t, c.call("fs.search", map[string]any{"path": fe.root, "query": "rapor"}))
	es := r["entries"].([]any)
	if len(es) != 1 || r["truncated"] != false {
		t.Fatalf("search = %v", r)
	}
	if e := es[0].(map[string]any); e["path"] != want || e["name"] != "Rapor.txt" || e["size"] != float64(3) {
		t.Errorf("girdi = %v", e)
	}
	if e := errorOf(t, c.call("fs.search", map[string]any{"path": fe.root, "query": " "})); e.Code != protocol.CodeInvalidParams {
		t.Errorf("boş sorgu: %s", e.Code)
	}
	if e := errorOf(t, c.call("fs.search", map[string]any{"path": filepath.Join(fe.root, "Gizli"), "query": "rapor"})); e.Code != protocol.CodePermissionDenied {
		t.Errorf("yasak: %s", e.Code)
	}
}

func TestBeginSearchCancelsPrevious(t *testing.T) {
	c := &conn{wire: &wire{ctx: t.Context()}}
	first, done1 := c.beginSearch()
	defer done1()
	second, done2 := c.beginSearch()
	defer done2()
	if first.Err() == nil || second.Err() != nil {
		t.Errorf("ilk %v, ikinci %v", first.Err(), second.Err())
	}
}
