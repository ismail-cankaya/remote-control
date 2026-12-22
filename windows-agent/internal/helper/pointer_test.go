package helper

import (
	"context"
	"encoding/json"
	"errors"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakePointer struct {
	mu     sync.Mutex
	at     [2]float64
	shows  int
	hides  int
	err    error
	hidden chan struct{}
}

func (f *fakePointer) ShowPointer(x, y float64) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.at, f.shows = [2]float64{x, y}, f.shows+1
	return f.err
}

func (f *fakePointer) HidePointer() error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.hides++
	f.hidden <- struct{}{}
	return nil
}

func TestPointerMovesHidesAndTimesOut(t *testing.T) {
	f := &fakePointer{hidden: make(chan struct{}, 4)}
	h := WithPointer(f, quiet(), func(context.Context, string, json.RawMessage) (any, *protocol.Error) { return "next", nil })
	do := func(m, p string) *protocol.Error {
		_, e := h(t.Context(), m, json.RawMessage(p))
		return e
	}
	if e := do("pointer.move", `{"x":0.25,"y":7}`); e != nil || f.at != [2]float64{0.25, 1} {
		t.Fatalf("%v %v", e, f.at)
	}
	do("pointer.hide", `{}`)
	do("pointer.hide", `{}`) // ikinci gizleme etkisiz
	if f.hides != 1 {
		t.Fatalf("gizleme %d", f.hides)
	}
	<-f.hidden
	do("pointer.move", `{"x":0,"y":0}`)
	select {
	case <-f.hidden:
	case <-time.After(2 * pointerIdle):
		t.Fatal("hareketsiz işaretçi gizlenmedi")
	}
	for _, p := range []string{`{}`, `{"x":1}`, `{"x":"a","y":1}`, `[]`} {
		if e := do("pointer.move", p); e == nil || e.Code != protocol.CodeInvalidParams {
			t.Errorf("%s: %v", p, e)
		}
	}
	f.err = errors.New("x")
	if e := do("pointer.move", `{"x":0,"y":0}`); e == nil || e.Code != protocol.CodeUnavailable {
		t.Fatalf("%v", e)
	}
	if r, _ := h(t.Context(), "audio.get", nil); r != "next" {
		t.Fatal("diğer metotlar geçmeli")
	}
}
