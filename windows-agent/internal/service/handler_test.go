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

	"remotecontrol/windows-agent/internal/version"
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
	for _, want := range []string{"servis başladı", "version=" + version.Version, "servis durdu"} {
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

func TestStopDeadline(t *testing.T) {
	worker := func(ctx context.Context, _ *slog.Logger) error {
		time.Sleep(time.Hour) // ctx'i yok sayan worker
		return nil
	}
	var buf bytes.Buffer
	h := &handler{log: slog.New(slog.NewTextHandler(&buf, nil)), worker: worker, stopTimeout: 100 * time.Millisecond}
	req := make(chan svc.ChangeRequest, 1)
	status := make(chan svc.Status, 10)
	done := make(chan uint32, 1)
	go func() { _, code := h.Execute(nil, req, status); done <- code }()
	req <- svc.ChangeRequest{Cmd: svc.Stop}
	select {
	case code := <-done:
		if code != 1 {
			t.Fatalf("çıkış kodu = %d, want 1", code)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("durdurma süre sınırı uygulanmadı")
	}
	if !strings.Contains(buf.String(), "zamanında durmadı") {
		t.Fatalf("log: %s", buf.String())
	}
}

func TestWorkerNilReturnIsFailure(t *testing.T) {
	worker := func(context.Context, *slog.Logger) error { return nil } // durdurma istenmeden döndü
	code, logs, _ := runHandler(t, worker, nil)
	if code != 1 {
		t.Fatalf("çıkış kodu = %d, want 1 (kurtarma yeniden başlatsın)", code)
	}
	if !strings.Contains(logs, "beklenmedik") {
		t.Fatalf("log: %s", logs)
	}
}

func TestFirewallArgs(t *testing.T) {
	add := strings.Join(firewallArgs("add", 47800, `C:\Program Files\RC\rc-service.exe`), " ")
	for _, want := range []string{"advfirewall firewall add rule", "name=Remote Control Agent", "dir=in", "action=allow",
		"protocol=TCP", "localport=47800", "profile=private", `program=C:\Program Files\RC\rc-service.exe`} {
		if !strings.Contains(add, want) {
			t.Errorf("add argümanları %q içermeli: %s", want, add)
		}
	}
	udp := strings.Join(firewallUDPArgs(`C:\Program Files\RC\rc-service.exe`), " ")
	for _, want := range []string{"advfirewall firewall add rule", "name=Remote Control Agent", "dir=in", "action=allow",
		"protocol=UDP", "profile=private", `program=C:\Program Files\RC\rc-service.exe`} {
		if !strings.Contains(udp, want) {
			t.Errorf("UDP argümanları %q içermeli: %s", want, udp)
		}
	}
	if strings.Contains(udp, "localport") {
		t.Errorf("UDP kuralı port sınırlamamalı (WebRTC geçici portlar): %s", udp)
	}
	del := strings.Join(firewallArgs("delete", 0, ""), " ")
	if del != "advfirewall firewall delete rule name=Remote Control Agent" {
		t.Errorf("delete = %s", del)
	}
}

func TestServiceForwardsSessionChange(t *testing.T) {
	var buf bytes.Buffer
	called := make(chan struct{}, 4)
	h := &handler{
		log:             slog.New(slog.NewTextHandler(&buf, nil)),
		worker:          func(ctx context.Context, _ *slog.Logger) error { <-ctx.Done(); return nil },
		onSessionChange: func() { called <- struct{}{} },
	}
	req := make(chan svc.ChangeRequest, 2)
	status := make(chan svc.Status, 10)
	done := make(chan uint32, 1)
	go func() { _, code := h.Execute(nil, req, status); done <- code }()
	req <- svc.ChangeRequest{Cmd: svc.SessionChange, EventType: 5} // WTS_SESSION_LOGON
	select {
	case <-called:
	case <-time.After(2 * time.Second):
		t.Fatal("onSessionChange çağrılmadı")
	}
	req <- svc.ChangeRequest{Cmd: svc.Stop}
	<-done
	close(status)
	var accepts svc.Accepted
	for s := range status {
		if s.State == svc.Running {
			accepts = s.Accepts
		}
	}
	if accepts&svc.AcceptSessionChange == 0 {
		t.Error("AcceptSessionChange bildirilmedi")
	}
}
