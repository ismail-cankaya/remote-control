package server

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/coder/websocket"

	"remotecontrol/windows-agent/internal/protocol"
)

// pairToken gerçek eşleştirmeyle token alır.
func (fe *fsEnv) pairToken() string {
	fe.t.Helper()
	o, err := fe.pairing.Start()
	if err != nil {
		fe.t.Fatal(err)
	}
	c := fe.dial()
	c.hello("")
	return resultOf(fe.t, c.call("pairing.claim", claimParams(o.QRSecret)))["token"].(string)
}

func (fe *fsEnv) revoke() {
	fe.t.Helper()
	if ok, err := fe.store.Remove(phoneID); err != nil || !ok {
		fe.t.Fatal(ok, err)
	}
	start := time.Now()
	fe.control.CloseClient(phoneID)
	if d := time.Since(start); d > time.Second {
		fe.t.Errorf("CloseClient kumandayı bekledi: %v", d)
	}
}

// Kapanışı yanıtlamayan kumandanın iptalden sonraki hiçbir isteği çalışmaz; bağlantısı da kesilir.
func TestRevokedClientCannotAct(t *testing.T) {
	fe := newFSEnv(t, false)
	tok := fe.pairToken()
	var cs []*client
	for range 4 {
		c := fe.dial()
		c.hello(tok)
		cs = append(cs, c)
	}
	mkdir := func(c *client, id int, p string) error {
		b, _ := json.Marshal(map[string]any{"path": p})
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		defer cancel()
		return c.c.Write(ctx, websocket.MessageText, fmt.Appendf(nil, `{"id":%d,"method":"fs.mkdir","params":%s}`, id, b))
	}
	resultOf(t, cs[0].call("fs.mkdir", map[string]any{"path": filepath.Join(fe.root, "once")}))
	fe.revoke()

	open := map[int]bool{0: true, 1: true, 2: true, 3: true}
	for k := 0; len(open) > 0; k++ {
		if k == 100 {
			t.Fatalf("iptalden 10 sn sonra açık bağlantı: %v", open)
		}
		for i := range cs {
			if open[i] && mkdir(cs[i], 1000+k, filepath.Join(fe.root, fmt.Sprintf("sonra%d_%d", i, k))) != nil {
				delete(open, i)
			}
		}
		time.Sleep(100 * time.Millisecond)
	}
	made, _ := filepath.Glob(filepath.Join(fe.root, "sonra*"))
	if len(made) != 0 {
		t.Errorf("iptalden sonra çalışan istekler: %d", len(made))
	}
}

func TestRevokeStopsTransfers(t *testing.T) {
	fe := newFSEnv(t, false)
	tok := fe.pairToken()
	h := pinnedClient(fe.id.Fingerprint)
	base := "https" + strings.TrimPrefix(strings.TrimSuffix(fe.url, "/ws"), "wss")
	const size = 64 << 20
	get := func() (*http.Response, error) {
		req, _ := http.NewRequest("GET", base+"/files/download?path="+url.QueryEscape(filepath.Join(fe.root, "buyuk.bin")), nil)
		req.Header.Set("Authorization", "Bearer "+tok)
		return h.Do(req)
	}
	fe.write("buyuk.bin", strings.Repeat("A", size))
	res, err := get()
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	if _, err := io.CopyN(io.Discard, res.Body, 1<<20); err != nil {
		t.Fatal(err)
	}

	target := filepath.Join(fe.root, "yeni.bin")
	pr, pw := io.Pipe()
	put, _ := http.NewRequest("PUT", base+"/files/upload?size=20&path="+url.QueryEscape(target), pr)
	put.Header.Set("Authorization", "Bearer "+tok)
	code := make(chan int, 1)
	go func() {
		r, err := h.Do(put)
		if err != nil {
			code <- 0
			return
		}
		r.Body.Close()
		code <- r.StatusCode
	}()
	if _, err := pw.Write([]byte("0123456789")); err != nil {
		t.Fatal(err)
	}
	time.Sleep(300 * time.Millisecond) // ilk yarı ajana ulaşsın

	fe.revoke()
	go func() {
		_, _ = pw.Write([]byte("abcdefghij"))
		pw.Close()
	}()
	if n, err := io.Copy(io.Discard, res.Body); err == nil || n+1<<20 >= size {
		t.Errorf("indirme iptalden sonra tamamlandı: %d bayt, %v", n, err)
	}
	select {
	case c := <-code:
		if c >= 200 && c < 300 {
			t.Errorf("yükleme iptalden sonra tamamlandı: %d", c)
		}
	case <-time.After(5 * time.Second):
		t.Error("yükleme kesilmedi")
	}
	if _, err := os.Stat(target); err == nil {
		t.Error("iptal edilen kumandanın dosyası oluştu")
	}
	r, err := get()
	if err != nil {
		t.Fatal(err)
	}
	r.Body.Close()
	if r.StatusCode != http.StatusUnauthorized {
		t.Errorf("yeni istek: %d", r.StatusCode)
	}
}

// Ajanın klasörünü içeren klasör silinemez, geri dönüşüme gönderilemez, adı değiştirilemez.
func TestFsProtectedParent(t *testing.T) {
	fe := newFSEnv(t, true)
	key := fe.write(filepath.Join("Gizli", "identity.key"), "SIR")
	c := fe.dial()
	c.hello(fe.pairToken())
	for _, permanent := range []bool{true, false} {
		res := resultOf(t, c.call("fs.delete", map[string]any{"paths": []string{fe.root}, "permanent": permanent}))
		r := res["results"].([]any)[0].(map[string]any)
		if r["ok"] != false || r["code"] != protocol.CodePermissionDenied {
			t.Errorf("permanent=%v: %v", permanent, r)
		}
	}
	if e := errorOf(t, c.call("fs.rename", map[string]any{"path": fe.root, "newName": "Baska"})); e.Code != protocol.CodePermissionDenied {
		t.Errorf("fs.rename: %+v", e)
	}
	if _, err := os.Stat(key); err != nil {
		t.Error("anahtar gitti:", err)
	}
}
