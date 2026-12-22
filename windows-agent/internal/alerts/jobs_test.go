package alerts

import (
	"context"
	"errors"
	"slices"
	"testing"

	"remotecontrol/windows-agent/internal/process"
)

func TestJobAlertOnlyToWatcher(t *testing.T) {
	h, _, srv := newHub(t)
	exits := map[uint32]chan process.Exit{}
	h.o.WaitExit = func(_ context.Context, pid uint32, _ string) (string, <-chan process.Exit, error) {
		if pid == 99 {
			return "", nil, process.ErrNotFound
		}
		exits[pid] = make(chan process.Exit, 1)
		return "render.exe", exits[pid], nil
	}
	if err := h.Watch("telefon-a", 99, ""); !errors.Is(err, process.ErrNotFound) {
		t.Fatal(err)
	}
	for _, pid := range []uint32{7, 5, 5} {
		if err := h.Watch("telefon-a", pid, ""); err != nil {
			t.Fatal(err)
		}
	}
	if w := h.Watched("telefon-a"); !slices.Equal(w, []uint32{5, 7}) || len(h.Watched("telefon-b")) != 0 {
		t.Fatal(w)
	}
	h.Unwatch("telefon-a", 7)
	exits[7] <- process.Exit{OK: true}
	exits[5] <- process.Exit{OK: true, Code: 3}
	_, r := get(t, srv, "a", "kinds=job&wait=10")
	if len(r.Alerts) != 1 || r.Alerts[0].Name != "render.exe" || r.Alerts[0].ExitCode != 3 {
		t.Fatalf("%+v", r)
	}
	if _, r := get(t, srv, "b", "kinds=job&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("başka telefona gitti")
	}
	if len(h.Watched("telefon-a")) != 0 {
		t.Fatal("biten işlem izlenenlerde kaldı")
	}
}

func TestJobLimit(t *testing.T) {
	h, _, _ := newHub(t)
	h.o.WaitExit = func(context.Context, uint32, string) (string, <-chan process.Exit, error) {
		return "x", make(chan process.Exit), nil
	}
	for i := range maxJobs {
		if err := h.Watch("a", uint32(i+1), ""); err != nil {
			t.Fatal(err)
		}
	}
	if err := h.Watch("a", 1000, ""); !errors.Is(err, ErrTooMany) {
		t.Fatal(err)
	}
	if err := h.Watch("b", 1000, ""); err != nil {
		t.Fatal(err)
	}
}
