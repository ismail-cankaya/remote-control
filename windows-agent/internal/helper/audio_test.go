package helper

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

func quiet() *slog.Logger { return slog.New(slog.NewTextHandler(io.Discard, nil)) }

type fakeAudio struct {
	yes, timedOut bool
	active        bool
	viewer        string
}

func (f *fakeAudio) ConfirmAudio(v string, _ time.Duration) (bool, bool, error) {
	f.viewer = v
	return f.yes, f.timedOut, nil
}

func (f *fakeAudio) AudioIndicator(a bool, v string) error {
	f.active, f.viewer = a, v
	return nil
}

// pushSource testin verdiği parçaları yayar.
func pushSource(ch <-chan []byte, stopped chan<- struct{}) AudioSource {
	return func(ctx context.Context, emit func([]byte)) error {
		defer close(stopped)
		for {
			select {
			case <-ctx.Done():
				return ctx.Err()
			case p := <-ch:
				emit(p)
			}
		}
	}
}

func TestAudioBufferReadsNewDataAndSkipsWhenLate(t *testing.T) {
	ch, stopped := make(chan []byte), make(chan struct{})
	b := newAudioBuffer(pushSource(ch, stopped), quiet())
	var wg sync.WaitGroup
	wg.Go(func() { ch <- []byte{1, 2, 3, 4} })
	got, next, err := b.read(t.Context(), 0)
	wg.Wait()
	if err != nil || !bytes.Equal(got, []byte{1, 2, 3, 4}) {
		t.Fatalf("ilk okuma: %v %v", got, err)
	}
	ch <- []byte{5, 6, 7, 8}
	got, next, err = b.read(t.Context(), next)
	if err != nil || !bytes.Equal(got, []byte{5, 6, 7, 8}) {
		t.Fatalf("ikinci okuma: %v %v", got, err)
	}
	// Geciken okuyucu yalnız son audioKeep kadarını alır.
	ch <- make([]byte, audioKeep)
	ch <- bytes.Repeat([]byte{9}, 400)
	deadline := time.Now().Add(2 * time.Second)
	for b.mu.Lock(); b.end != next+audioKeep+400 && time.Now().Before(deadline); b.mu.Lock() {
		b.mu.Unlock()
		time.Sleep(time.Millisecond)
	}
	b.mu.Unlock()
	got, _, err = b.read(t.Context(), next)
	if err != nil || len(got) != audioKeep || got[len(got)-1] != 9 {
		t.Fatalf("geç okuma: %d bayt, %v", len(got), err)
	}
	// Okuyan kalmayınca yakalama durur.
	select {
	case <-stopped:
	case <-time.After(2 * audioIdle):
		t.Fatal("yakalama durmadı")
	}
}

func TestAudioReadReportsCaptureFailure(t *testing.T) {
	src := func(context.Context, func([]byte)) error { return errors.New("aygıt yok") }
	h := WithAudioStream(&fakeAudio{}, src, quiet(), nil)
	if _, perr := h(t.Context(), "audio.read", json.RawMessage(`{"after":0}`)); perr == nil || perr.Code != protocol.CodeUnavailable {
		t.Fatalf("hata beklenirdi: %v", perr)
	}
}

func TestAudioReadIsEmptyWhenSilent(t *testing.T) {
	ch, stopped := make(chan []byte), make(chan struct{})
	b := newAudioBuffer(pushSource(ch, stopped), quiet())
	got, next, err := b.read(t.Context(), 0)
	if err != nil || len(got) != 0 || next != AudioFrameBytes {
		t.Fatalf("%v %d %v", got, next, err)
	}
}

func TestAudioConfirmAndIndicator(t *testing.T) {
	f := &fakeAudio{}
	passed := ""
	h := WithAudioStream(f, nil, quiet(), func(_ context.Context, m string, _ json.RawMessage) (any, *protocol.Error) {
		passed = m
		return nil, nil
	})
	call := func(m, p string) any {
		t.Helper()
		r, perr := h(t.Context(), m, json.RawMessage(p))
		if perr != nil {
			t.Fatal(perr)
		}
		return r
	}
	if r := call("audio.confirm", `{"viewer":"Telefon"}`).(confirmResult); r.Approved || r.Reason != "rejected" || f.viewer != "Telefon" {
		t.Fatalf("ret: %+v", r)
	}
	f.timedOut = true
	if r := call("audio.confirm", `{}`).(confirmResult); r.Approved || r.Reason != "timeout" {
		t.Fatalf("süre: %+v", r)
	}
	f.yes = true
	if r := call("audio.confirm", `{}`).(confirmResult); !r.Approved {
		t.Fatalf("onay: %+v", r)
	}
	if call("audio.indicator", `{"active":true,"viewer":"A"}`); !f.active || f.viewer != "A" {
		t.Fatal("gösterge açılmadı")
	}
	if call("audio.get", `{}`); passed != "audio.get" {
		t.Fatal("ses düzeyi metotları sonraki işleyiciye geçmeli")
	}
}
