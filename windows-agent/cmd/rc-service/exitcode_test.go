package main

import (
	"errors"
	"fmt"
	"testing"

	"remotecontrol/windows-agent/internal/service"
)

// Kurulum paketi (installer/remote-control.iss) bu kodlara göre davranır: değiştirilirse
// oradaki eşleme de güncellenmeli.
func TestExitCodes(t *testing.T) {
	cases := []struct {
		err  error
		want int
	}{
		{nil, 0},
		{errors.New("x"), 1},
		{service.ErrNotInstalled, 3},
		{fmt.Errorf("sarılı: %w", service.ErrMarkedForDelete), 4},
		{service.ErrAccessDenied, 5},
		{service.ErrAlreadyInstalled, 6},
	}
	for _, c := range cases {
		if got := exitCode(c.err); got != c.want {
			t.Errorf("exitCode(%v) = %d, want %d", c.err, got, c.want)
		}
	}
}
