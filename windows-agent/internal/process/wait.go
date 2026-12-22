package process

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

// Exit, bitmesi beklenen işlemin sonucudur; ctx biterse OK false'tur.
type Exit struct {
	OK   bool
	Code uint32
}

// WaitExit işlemi izler ve bitince sonucu kanala yazar. Tutamaç hemen açılır: PID sonradan
// başka işleme geçse de izlenen aynı işlemdir. expectName ve hatalar [Manager.Kill] gibidir.
func WaitExit(ctx context.Context, pid uint32, expectName string) (name string, done <-chan Exit, err error) {
	if pid == 0 {
		return "", nil, ErrProtected
	}
	h, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION|windows.SYNCHRONIZE, false, pid)
	if err != nil {
		switch {
		case errors.Is(err, windows.ERROR_INVALID_PARAMETER):
			return "", nil, ErrNotFound
		case errors.Is(err, windows.ERROR_ACCESS_DENIED):
			return "", nil, ErrAccessDenied
		}
		return "", nil, fmt.Errorf("OpenProcess: %w", err)
	}
	name = nameOf(pid)
	if r, _ := windows.WaitForSingleObject(h, 0); r == windows.WAIT_OBJECT_0 || name == "" {
		windows.CloseHandle(h)
		return "", nil, ErrNotFound
	}
	if expectName != "" && !strings.EqualFold(name, expectName) {
		windows.CloseHandle(h)
		return "", nil, ErrChanged
	}
	ch := make(chan Exit, 1)
	go func() {
		defer windows.CloseHandle(h)
		t := time.NewTicker(time.Second)
		defer t.Stop()
		for {
			select {
			case <-ctx.Done():
				ch <- Exit{}
				return
			case <-t.C:
			}
			if r, _ := windows.WaitForSingleObject(h, 0); r == windows.WAIT_OBJECT_0 {
				var code uint32
				_ = windows.GetExitCodeProcess(h, &code)
				ch <- Exit{OK: true, Code: code}
				return
			}
		}
	}()
	return name, ch, nil
}
