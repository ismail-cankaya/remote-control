package service

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"testing"
	"time"

	"golang.org/x/sys/windows/svc"
)

func runHandler(t *testing.T, worker Worker, send func(chan<- svc.ChangeRequest)) (exitCode uint32, logs string, states []svc.State) {
	t.Helper()
	var buf bytes.Buffer
	h := &handler{log: slog.New(slog.NewTextHandler(&buf, nil)), worker: worker}
	req := make(chan svc.ChangeRequest, 1)
	status := make(chan svc.Status, 10)
	done := make(chan uint32, 1)
	go func() {
		_, code := h.Execute(nil, req, status)
		done <- code
	}()
	if send != nil {
		send(req)
	}
	select {
	case exitCode = <-done:
	case <-time.After(5 * time.Second):
		t.Fatal("Execute 5 sn içinde dönmedi")
	}
	close(status)
	for s := range status {
		states = append(states, s.State)
	}
	return exitCode, buf.String(), states
}

func TestHandlerStopCancelsWorker(t *testing.T) {
	workerSawCancel := make(chan struct{})
	worker := func(ctx context.Context, _ *slog.Logger) error {
		<-ctx.Done()
		close(workerSawCancel)
		return nil
	}
	code, logs, states := runHandler(t, worker, func(req chan<- svc.ChangeRequest) {
		req <- svc.ChangeRequest{Cmd: svc.Stop}
	})

	select {
	case <-workerSawCancel:
	default:
		t.Fatal("worker iptal edilmedi")
	}
	if code != 0 {
		t.Errorf("çıkış kodu = %d, want 0", code)
	}
	for _, want := range []string{"servis başladı", "version=0.1.0", "servis durdu"} {
		if !strings.Contains(logs, want) {
			t.Errorf("loglarda %q yok:\n%s", want, logs)
		}
	}
	wantStates := []svc.State{svc.StartPending, svc.Running, svc.StopPending}
	if len(states) != len(wantStates) {
		t.Fatalf("durumlar = %v, want %v", states, wantStates)
	}
	for i := range wantStates {
		if states[i] != wantStates[i] {
			t.Fatalf("durumlar = %v, want %v", states, wantStates)
		}
	}
}

func TestHandlerShutdownStops(t *testing.T) {
	worker := func(ctx context.Context, _ *slog.Logger) error { <-ctx.Done(); return nil }
	code, logs, _ := runHandler(t, worker, func(req chan<- svc.ChangeRequest) {
		req <- svc.ChangeRequest{Cmd: svc.Shutdown}
	})
	if code != 0 || !strings.Contains(logs, "servis durdu") {
		t.Fatalf("code=%d logs=%s", code, logs)
	}
}

func TestHandlerWorkerErrorExitsNonZero(t *testing.T) {
	worker := func(context.Context, *slog.Logger) error { return errors.New("patladı") }
	code, logs, _ := runHandler(t, worker, nil)
	if code == 0 {
		t.Error("worker hata verince sıfır olmayan çıkış kodu bekleniyordu")
	}
	if !strings.Contains(logs, "patladı") {
		t.Errorf("hata loglanmadı:\n%s", logs)
	}
}
