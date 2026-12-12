package process

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"strings"
	"testing"
	"time"

	"golang.org/x/sys/windows"
)

func TestListContainsSelf(t *testing.T) {
	m := NewManager(nil)
	list, err := m.List(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(list) < 10 {
		t.Fatalf("yalnız %d işlem", len(list))
	}
	self := uint32(os.Getpid())
	for _, p := range list {
		if p.PID == self {
			if !strings.HasSuffix(strings.ToLower(p.Name), ".exe") || p.MemoryBytes == 0 {
				t.Errorf("kendi kaydı = %+v", p)
			}
			if p.CPUPercent < 0 || p.CPUPercent > 100 {
				t.Errorf("cpu = %v", p.CPUPercent)
			}
			return
		}
	}
	t.Fatal("kendi süreci listede yok")
}

func TestKillChildProcess(t *testing.T) {
	cmd := exec.Command("ping", "-n", "60", "127.0.0.1")
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	m := NewManager(nil)
	if err := m.Kill(uint32(cmd.Process.Pid), "PING.EXE"); err != nil {
		cmd.Process.Kill()
		t.Fatal(err)
	}
	select {
	case <-done:
	case <-time.After(5 * time.Second):
		cmd.Process.Kill()
		t.Fatal("süreç sonlanmadı")
	}
}

func TestKillProtected(t *testing.T) {
	m := NewManager([]uint32{4242})
	m.terminate = func(windows.Handle) error { t.Fatal("sonlandırma çağrılmamalı"); return nil }
	for _, pid := range []uint32{0, 4, uint32(os.Getpid()), 4242} {
		if err := m.Kill(pid, ""); !errors.Is(err, ErrProtected) {
			t.Errorf("pid %d: err = %v", pid, err)
		}
	}
}

func TestKillCriticalRefused(t *testing.T) {
	m := NewManager(nil)
	// Güvenlik: hata olsa bile kritik işlem gerçekten sonlandırılamaz.
	m.terminate = func(windows.Handle) error { t.Fatal("kritik işlem için sonlandırma çağrıldı"); return nil }
	list, err := m.List(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	var found bool
	for _, p := range list {
		if strings.EqualFold(p.Name, "csrss.exe") {
			found = true
			err := m.Kill(p.PID, "")
			if !errors.Is(err, ErrProtected) && !errors.Is(err, ErrAccessDenied) {
				t.Errorf("csrss %d: err = %v", p.PID, err)
			}
		}
	}
	if !found {
		t.Skip("csrss.exe bulunamadı")
	}
}

func TestKillAgentBinaryNameRefused(t *testing.T) {
	if !isAgentBinary("RC-Session.exe") || !isAgentBinary("rc-service.exe") || isAgentBinary("notepad.exe") {
		t.Error("isAgentBinary")
	}
}

func TestKillUnknownPID(t *testing.T) {
	m := NewManager(nil)
	list, _ := m.List(context.Background())
	used := map[uint32]bool{}
	for _, p := range list {
		used[p.PID] = true
	}
	pid := uint32(4_000_000)
	for used[pid] {
		pid += 4
	}
	if err := m.Kill(pid, ""); !errors.Is(err, ErrNotFound) {
		t.Errorf("err = %v", err)
	}
}

// Liste eskidiyse PID başka bir işleme geçmiş olabilir: beklenen ad uyuşmazsa
// sonlandırılmaz.
func TestKillNameMismatchRefused(t *testing.T) {
	cmd := exec.Command("ping", "-n", "60", "127.0.0.1")
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer cmd.Process.Kill()
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	m := NewManager(nil)
	if err := m.Kill(uint32(cmd.Process.Pid), "notepad.exe"); !errors.Is(err, ErrChanged) {
		t.Fatalf("err = %v, want ErrChanged", err)
	}
	select {
	case <-done:
		t.Fatal("ad uyuşmadığı halde süreç sonlandı")
	case <-time.After(300 * time.Millisecond):
	}
}
