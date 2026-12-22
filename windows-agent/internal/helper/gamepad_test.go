package helper

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeViiper struct{ err error }

func (f fakeViiper) Ensure(context.Context) (string, string, error) {
	return "127.0.0.1:1", "127.0.0.1:2", f.err
}

func TestGamepadViiper(t *testing.T) {
	log := slog.New(slog.NewTextHandler(io.Discard, nil))
	next := func(context.Context, string, json.RawMessage) (any, *protocol.Error) { return "next", nil }
	for _, tc := range []struct {
		err  error
		want string
		code string
	}{
		{nil, `{"api":"127.0.0.1:1","installed":true,"usb":"127.0.0.1:2"}`, ""},
		{ErrNotInstalled, `{"installed":false}`, ""},
		{errors.New("x"), "", protocol.CodeUnavailable},
	} {
		res, perr := WithGamepad(fakeViiper{tc.err}, log, next)(context.Background(), "gamepad.viiper", nil)
		if tc.code != "" {
			if perr == nil || perr.Code != tc.code {
				t.Errorf("%v: %+v", tc.err, perr)
			}
			continue
		}
		if b, _ := json.Marshal(res); perr != nil || string(b) != tc.want {
			t.Errorf("%v: %s %+v", tc.err, b, perr)
		}
	}
	if res, _ := WithGamepad(fakeViiper{}, log, next)(context.Background(), "session.info", nil); res != "next" {
		t.Error("diğer istekler geçmeli")
	}
}
