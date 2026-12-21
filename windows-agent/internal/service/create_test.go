//go:build windows

package service

import (
	"errors"
	"fmt"
	"testing"
	"time"

	"golang.org/x/sys/windows"
)

// Install CreateService'i ön OpenService denetimi olmadan çağırır: silinmek üzere
// işaretli kayıt OpenService'te başarılı göründüğü için "zaten kurulu" sanılıyordu.
func TestCreateErr(t *testing.T) {
	cases := []struct {
		in   error
		want error
	}{
		{nil, nil},
		{windows.ERROR_SERVICE_EXISTS, ErrAlreadyInstalled},
		{windows.ERROR_SERVICE_MARKED_FOR_DELETE, ErrMarkedForDelete},
		{windows.ERROR_ACCESS_DENIED, ErrAccessDenied},
	}
	for _, c := range cases {
		if got := createErr(c.in); !errors.Is(got, c.want) || (c.want == nil) != (got == nil) {
			t.Errorf("createErr(%v) = %v, istenen %v", c.in, got, c.want)
		}
	}
	other := createErr(windows.ERROR_INVALID_NAME)
	if other == nil || errors.Is(other, ErrAlreadyInstalled) {
		t.Errorf("diğer hata: %v", other)
	}
}

// İşaretli kayıt kalkınca oluşturma başarılı olur (yeniden deneme).
func TestCreateRetriesWhileMarkedForDelete(t *testing.T) {
	calls := 0
	err := createWithRetry(func() error {
		calls++
		if calls < 3 {
			return fmt.Errorf("CreateService: %w", windows.ERROR_SERVICE_MARKED_FOR_DELETE)
		}
		return nil
	}, time.Second, time.Millisecond)
	if err != nil || calls != 3 {
		t.Fatalf("err=%v calls=%d", err, calls)
	}
	// Normal kurulu kayıt yeniden denenmez.
	calls = 0
	err = createWithRetry(func() error { calls++; return windows.ERROR_SERVICE_EXISTS }, time.Second, time.Millisecond)
	if !errors.Is(err, ErrAlreadyInstalled) || calls != 1 {
		t.Fatalf("err=%v calls=%d", err, calls)
	}
}
