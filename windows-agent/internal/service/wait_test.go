package service

import (
	"errors"
	"testing"
	"time"
)

func TestRetryWhileRetriesUntilSuccess(t *testing.T) {
	busy := errors.New("meşgul")
	n := 0
	err := retryWhile(func() error {
		n++
		if n < 3 {
			return busy
		}
		return nil
	}, func(err error) bool { return errors.Is(err, busy) }, time.Second, time.Millisecond)
	if err != nil || n != 3 {
		t.Fatalf("err=%v n=%d, want nil 3", err, n)
	}
}

func TestRetryWhileStopsOnOtherError(t *testing.T) {
	other := errors.New("başka")
	n := 0
	err := retryWhile(func() error { n++; return other },
		func(err error) bool { return false }, time.Second, time.Millisecond)
	if !errors.Is(err, other) || n != 1 {
		t.Fatalf("err=%v n=%d, want başka 1", err, n)
	}
}

func TestRetryWhileGivesUpAfterTimeout(t *testing.T) {
	busy := errors.New("meşgul")
	start := time.Now()
	err := retryWhile(func() error { return busy },
		func(err error) bool { return true }, 50*time.Millisecond, 5*time.Millisecond)
	if !errors.Is(err, busy) {
		t.Fatalf("err=%v, want meşgul", err)
	}
	if d := time.Since(start); d < 50*time.Millisecond || d > time.Second {
		t.Fatalf("süre %v", d)
	}
}
