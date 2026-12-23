package server

import (
	"strings"
	"testing"
	"time"
)

func TestInputReleasedWhenConnectionCloses(t *testing.T) {
	pe := newPCEnv(t, true)
	pe.helper.results["input.send"] = `{}`
	idle, c := pe.paired(), pe.paired()
	resultOf(t, c.call("input.send", map[string]any{"events": []any{map[string]any{"t": "button", "b": "left", "down": true}}}))
	if p := pe.helper.lastCall().params; !strings.Contains(p, `"left"`) {
		t.Fatal(p)
	}
	sent := func() int {
		pe.helper.mu.Lock()
		defer pe.helper.mu.Unlock()
		n := 0
		for _, h := range pe.helper.calls {
			if h.method == "input.send" {
				n++
			}
		}
		return n
	}
	// Fareyi hiç kullanmamış bağlantının kapanması ötekinin düğmesini bırakmaz.
	idle.c.CloseNow()
	time.Sleep(100 * time.Millisecond)
	if n := sent(); n != 1 {
		t.Fatal(n)
	}
	c.c.CloseNow()
	for end := time.Now().Add(3 * time.Second); sent() < 2; time.Sleep(10 * time.Millisecond) {
		if time.Now().After(end) {
			t.Fatal("bırakma gönderilmedi")
		}
	}
	if p := pe.helper.lastCall().params; !strings.Contains(p, "releaseAll") {
		t.Fatal(p)
	}
}
