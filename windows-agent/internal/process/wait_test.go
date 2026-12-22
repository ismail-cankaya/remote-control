package process

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"testing"
	"time"
)

func TestWaitExit(t *testing.T) {
	cmd := exec.Command("cmd.exe", "/c", "ping -n 3 127.0.0.1 >nul & exit 7")
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	pid := uint32(cmd.Process.Pid)
	if _, _, err := WaitExit(context.Background(), pid, "notepad.exe"); !errors.Is(err, ErrChanged) {
		t.Fatalf("başka ad: %v", err)
	}
	name, done, err := WaitExit(context.Background(), pid, "CMD.EXE")
	if err != nil || name != "cmd.exe" {
		t.Fatalf("%q %v", name, err)
	}
	_ = cmd.Wait()
	select {
	case e := <-done:
		if !e.OK || e.Code != 7 {
			t.Fatalf("%+v", e)
		}
	case <-time.After(10 * time.Second):
		t.Fatal("bitiş bildirilmedi")
	}
	if _, _, err := WaitExit(context.Background(), 4000004, ""); !errors.Is(err, ErrNotFound) {
		t.Fatal(err)
	}
}

func TestWaitExitCancel(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	_, done, err := WaitExit(ctx, uint32(os.Getpid()), "")
	if err != nil {
		t.Fatal(err)
	}
	cancel()
	if e := <-done; e.OK {
		t.Fatal("iptal bitiş sayılmamalı")
	}
}
