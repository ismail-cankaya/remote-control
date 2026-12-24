package netguard

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"sync"
	"testing"
	"testing/synctest"
	"time"
)

type step struct {
	Name    string
	Request map[string]any
	Result  any
	Error   *Error
}

func vectors(t *testing.T) []step {
	t.Helper()
	b, err := os.ReadFile("../../../protocol/netguard/messages.json")
	if err != nil {
		t.Fatal(err)
	}
	var v struct{ Steps []step }
	if err := json.Unmarshal(b, &v); err != nil || len(v.Steps) == 0 {
		t.Fatal(err, len(v.Steps))
	}
	return v.Steps
}

// engine sahte motordur: reply'nin verdiğini yazar.
type engine struct {
	conn  net.Conn
	reply func(m map[string]any) (result any, err *Error)
	mu    sync.Mutex
	seen  []map[string]any
}

func (e *engine) run() {
	sc := bufio.NewScanner(e.conn)
	for sc.Scan() {
		var m map[string]any
		if json.Unmarshal(sc.Bytes(), &m) != nil {
			continue
		}
		e.mu.Lock()
		e.seen = append(e.seen, m)
		e.mu.Unlock()
		out := map[string]any{"v": 1, "id": m["id"]}
		if r, err := e.reply(m); err != nil {
			out["error"] = err
		} else {
			out["result"] = r
		}
		e.send(out)
	}
}

func (e *engine) send(v any) {
	b, _ := json.Marshal(v)
	_, _ = e.conn.Write(append(b, '\n'))
}

func (e *engine) count(method string) (n int) {
	e.mu.Lock()
	defer e.mu.Unlock()
	for _, m := range e.seen {
		if m["method"] == method {
			n++
		}
	}
	return n
}

func hello(contract, min int) map[string]any {
	return map[string]any{"contract": contract, "minContract": min, "engine": "0.3.0", "features": []string{"sites", "person"}}
}

// Sözleşmedeki her örnek köprüden geçer: istek aynı yazılır, yanıt ve hata aynı okunur.
func TestContract(t *testing.T) {
	steps := vectors(t)
	a, b := net.Pipe()
	var cur step
	e := &engine{conn: b, reply: func(m map[string]any) (any, *Error) {
		want := map[string]any{}
		for _, k := range []string{"method", "from", "params"} {
			if v, ok := cur.Request[k]; ok {
				want[k] = v
			}
		}
		delete(m, "id")
		delete(m, "v")
		if !reflect.DeepEqual(m, want) {
			t.Errorf("%s: yazılan %v, beklenen %v", cur.Name, m, want)
		}
		return cur.Result, cur.Error
	}}
	go e.run()
	l := newLink(a, func(string, json.RawMessage) {})
	defer l.close()
	for _, s := range steps {
		cur = s
		var from From
		raw, _ := json.Marshal(s.Request["from"])
		if err := json.Unmarshal(raw, &from); err != nil {
			t.Fatal(err)
		}
		got, err := l.call(t.Context(), s.Request["method"].(string), from, s.Request["params"])
		if s.Error != nil {
			var ge *Error
			if !errors.As(err, &ge) || ge.Code != s.Error.Code || !reflect.DeepEqual(ge.Data, s.Error.Data) {
				t.Errorf("%s: hata %v, beklenen %v", s.Name, err, s.Error)
			}
			continue
		}
		var v any
		if err != nil || json.Unmarshal(got, &v) != nil || !reflect.DeepEqual(v, s.Result) {
			t.Errorf("%s: %v %s", s.Name, err, got)
		}
	}
}

type world struct {
	b         *Bridge
	mu        sync.Mutex
	engine    *engine
	up        bool
	installed bool
	hello     map[string]any
	managers  []string
	person    string
	alerts    []string
	changed   [][]string
}

func newWorld(file string) *world {
	w := &world{up: true, installed: true, hello: hello(1, 1), managers: []string{"tel"}, person: "kid:1"}
	w.b = New(Options{
		File: file,
		Dial: func(context.Context) (io.ReadWriteCloser, error) {
			w.mu.Lock()
			defer w.mu.Unlock()
			if !w.up {
				return nil, errors.New("yok")
			}
			a, b := net.Pipe()
			w.engine = &engine{conn: b, reply: func(m map[string]any) (any, *Error) {
				w.mu.Lock()
				defer w.mu.Unlock()
				switch m["method"] {
				case methodHello:
					return w.hello, nil
				case methodDevices:
					return map[string]any{"managers": w.managers}, nil
				}
				return map[string]any{}, nil
			}}
			go w.engine.run()
			return a, nil
		},
		Installed: func() bool { w.mu.Lock(); defer w.mu.Unlock(); return w.installed },
		Paired:    func() []Device { return []Device{{"tel", "Telefon"}} },
		People: func() People {
			w.mu.Lock()
			defer w.mu.Unlock()
			return People{List: []Person{{ID: "kid:1", Name: "Ali", Kid: true}}, Current: []string{w.person}}
		},
		Changed: func(to []string) { w.mu.Lock(); w.changed = append(w.changed, to); w.mu.Unlock() },
		Alert: func(to []string, what string) {
			w.mu.Lock()
			w.alerts = append(w.alerts, fmt.Sprint(to, what))
			w.mu.Unlock()
		},
	})
	return w
}

func (w *world) set(f func()) { w.mu.Lock(); f(); w.mu.Unlock() }

// told şimdiye kadarki uyarılardır.
func (w *world) told() []string { w.mu.Lock(); defer w.mu.Unlock(); return slices.Clone(w.alerts) }

func (w *world) stop() {
	w.mu.Lock()
	w.up = false
	e := w.engine
	w.mu.Unlock()
	e.conn.Close()
}

func during(t *testing.T, w *world, f func()) {
	ctx, cancel := context.WithCancel(t.Context())
	done := make(chan struct{})
	go func() { w.b.Run(ctx); close(done) }()
	synctest.Wait()
	f()
	cancel()
	<-done
	synctest.Wait()
}

func TestBridgeStates(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		file := filepath.Join(t.TempDir(), "netguard.json")
		w := newWorld(file)
		during(t, w, func() {
			if i := w.b.Info(); i.State != StateReady || i.Engine != "0.3.0" || !w.b.IsManager("tel") || w.b.IsManager("öteki") || w.b.IsManager("") {
				t.Fatalf("%+v", i)
			}
			if _, err := w.b.Call(t.Context(), "netguard.status", From{ID: "tel"}, nil); err != nil {
				t.Error(err)
			}
			// Kısa kesinti (güncelleme) bildirilmez.
			w.stop()
			time.Sleep(30 * time.Second)
			if _, err := w.b.Call(t.Context(), "netguard.status", From{}, nil); !errors.Is(err, ErrNoEngine) || w.b.Info().State != StateStopped {
				t.Error("durdu", err, w.b.Info())
			}
			w.set(func() { w.up = true })
			time.Sleep(10 * time.Second)
			if w.b.Info().State != StateReady || len(w.told()) != 0 {
				t.Errorf("%+v %v", w.b.Info(), w.told())
			}
			// Uzun kesinti bir kez bildirilir.
			w.stop()
			time.Sleep(time.Hour)
			if want := []string{"[tel]stopped"}; !slices.Equal(w.told(), want) {
				t.Errorf("uyarılar %v", w.told())
			}
		})
		// Ajan yeniden başlayınca da kime bildirileceği bilinir; kaldırılınca bir kez bildirilir.
		w2 := newWorld(file)
		w2.up, w2.installed = false, false
		during(t, w2, func() {
			time.Sleep(time.Hour)
			if want := []string{"[tel]removed"}; !slices.Equal(w2.told(), want) || w2.b.Info().State != StateAbsent {
				t.Errorf("uyarılar %v", w2.told())
			}
		})
		w3 := newWorld(file)
		w3.up, w3.installed = false, false
		during(t, w3, func() {
			time.Sleep(time.Hour)
			if len(w3.told()) != 0 {
				t.Errorf("yeniden bildirildi: %v", w3.told())
			}
		})
	})
}

func TestVersionMismatch(t *testing.T) {
	for want, h := range map[string]map[string]any{"engine": hello(0, 0), "app": hello(9, 2)} {
		synctest.Test(t, func(t *testing.T) {
			w := newWorld("")
			w.hello = h
			during(t, w, func() {
				if i := w.b.Info(); i.State != StateUpdate || i.Update != want {
					t.Errorf("%+v", i)
				}
				if _, err := w.b.Call(t.Context(), "netguard.rules.get", From{ID: "tel"}, nil); !errors.Is(err, ErrUpdate) {
					t.Error(err)
				}
				time.Sleep(time.Hour)
				if len(w.told()) != 0 {
					t.Error("sürüm farkı durma sayıldı")
				}
			})
		})
	}
}

// Yeni sözleşmeyi de eskisini de konuşan motorla eski sürümden konuşulur.
func TestNewerEngineSpeaksOld(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		w := newWorld("")
		w.hello = hello(7, 1)
		during(t, w, func() {
			_, _ = w.b.Call(t.Context(), "netguard.status", From{ID: "tel"}, nil)
			w.engine.mu.Lock()
			last := w.engine.seen[len(w.engine.seen)-1]
			w.engine.mu.Unlock()
			if w.b.Info().State != StateReady || last["v"] != float64(1) {
				t.Errorf("%+v %v", w.b.Info(), last)
			}
		})
	})
}

func TestEvents(t *testing.T) {
	synctest.Test(t, func(t *testing.T) {
		w := newWorld("")
		during(t, w, func() {
			if n := w.engine.count(methodPerson); n != 1 {
				t.Errorf("kişi %d kez yollandı", n)
			}
			w.set(func() { w.managers, w.changed = []string{"tablet"}, nil })
			w.engine.send(map[string]any{"v": 1, "event": eventChanged, "data": map[string]any{}})
			synctest.Wait()
			if !w.b.IsManager("tablet") || w.b.IsManager("tel") {
				t.Error("görev devri görülmedi")
			}
			w.set(func() {
				if !slices.ContainsFunc(w.changed, func(to []string) bool { return slices.Contains(to, "tel") && slices.Contains(to, "tablet") }) {
					t.Errorf("görevi biten öğrenmedi: %v", w.changed)
				}
			})
			if w.engine.count(methodPerson) != 1 {
				t.Error("değişmeyen kişi yeniden yollandı")
			}
			w.set(func() { w.person = "account:2" })
			w.b.Refresh()
			synctest.Wait()
			if w.engine.count(methodPerson) != 2 {
				t.Error("yeni kişi yollanmadı")
			}
			w.engine.send(map[string]any{"v": 1, "event": eventAlert, "data": map[string]any{"what": "vpn"}})
			synctest.Wait()
			if !slices.Equal(w.told(), []string{"[tablet]vpn"}) {
				t.Errorf("uyarı %v", w.told())
			}
		})
	})
}

// TestRealEngine gerçek motorun çekirdeğiyle konuşur: NETGUARD_ENGINE, netguard-testengine'in adresidir.
func TestRealEngine(t *testing.T) {
	addr := os.Getenv("NETGUARD_ENGINE")
	if addr == "" {
		t.Skip("NETGUARD_ENGINE yok")
	}
	b := New(Options{
		Dial:      func(context.Context) (io.ReadWriteCloser, error) { return net.Dial("tcp", addr) },
		Installed: func() bool { return true },
		Paired:    func() []Device { return []Device{{"tel", "Telefon"}, {"tablet", "Tablet"}} },
		Changed:   func([]string) {}, Alert: func([]string, string) {},
	})
	go b.Run(t.Context())
	for end := time.Now().Add(5 * time.Second); b.Info().State != StateReady; time.Sleep(10 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatalf("bağlanamadı: %+v", b.Info())
		}
	}
	call := func(m string, f From, p any) (string, error) {
		r, err := b.Call(t.Context(), m, f, p)
		return string(r), err
	}
	tel := From{ID: "tel", Proof: true}
	if _, err := call("netguard.managers.set", From{Local: true, Proof: true}, Device{"tel", "Telefon"}); err != nil {
		t.Fatal(err)
	}
	seq := time.Now().Unix()
	list := map[string]any{"list": map[string]any{"seq": seq, "mode": "list", "sites": []any{map[string]any{"site": "example.com", "action": "block"}}}}
	if r, err := call("netguard.rules.put", tel, list); err != nil {
		t.Fatal(r, err)
	}
	var ge *Error
	if _, err := call("netguard.rules.put", tel, list); !errors.As(err, &ge) || ge.Code != "stale" || ge.Data["seq"] != float64(seq) {
		t.Errorf("eski liste: %v", err)
	}
	if _, err := call("netguard.rules.get", From{ID: "tablet", Proof: true}, nil); !errors.As(err, &ge) || ge.Code != "forbidden" {
		t.Errorf("yönetici olmayan: %v", err)
	}
	for end := time.Now().Add(5 * time.Second); !b.IsManager("tel"); time.Sleep(10 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatal("yönetici köprüye bildirilmedi")
		}
	}
}
