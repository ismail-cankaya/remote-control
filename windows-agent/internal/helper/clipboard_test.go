package helper

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"strings"
	"testing"

	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/protocol"
)

type fakeClipboard struct {
	image   clipboard.Image
	reads   int
	content clipboard.Content
	err     error
	sets    []string
}

func (f *fakeClipboard) Get(allow bool) (clipboard.Content, error) {
	c := f.content
	if c.Sensitive && !allow {
		c.Text = ""
	}
	return c, f.err
}
func (f *fakeClipboard) GetImage() (clipboard.Image, error) {
	f.reads++
	return f.image, f.err
}
func (f *fakeClipboard) SetImage(b []byte) error {
	f.image = clipboard.Image{PNG: b}
	return f.err
}
func (f *fakeClipboard) Set(text string, sensitive bool) error {
	f.sets = append(f.sets, fmt.Sprint(text, "|", sensitive))
	return f.err
}

func TestPanoMetotları(t *testing.T) {
	f := &fakeClipboard{}
	changes := clipboard.NewChanges()
	var log bytes.Buffer
	h := WithClipboard(f, changes, slog.New(slog.NewTextHandler(&log, nil)), Handler(&fakeOps{volume: 7}, 1, "u"))
	call := func(method, params string) (string, *protocol.Error) {
		r, perr := h(context.Background(), method, json.RawMessage(params))
		b, _ := json.Marshal(r)
		return string(b), perr
	}
	for _, tc := range []struct {
		c            clipboard.Content
		params, want string
	}{
		{clipboard.Content{}, `{}`, `{"empty":true}`},
		{clipboard.Content{Text: "gizli-metin"}, `{}`, `{"sensitive":false,"text":"gizli-metin"}`},
		{clipboard.Content{Text: "gizli-metin", Sensitive: true}, `{}`, `{"sensitive":true}`},
		{clipboard.Content{Text: "gizli-metin", Sensitive: true}, `{"allowSensitive":true}`, `{"sensitive":true,"text":"gizli-metin"}`},
	} {
		f.content = tc.c
		if got, perr := call("clipboard.get", tc.params); perr != nil || got != tc.want {
			t.Errorf("get %s = %s, %v", tc.params, got, perr)
		}
	}
	changes.Mark(true)
	if got, perr := call("clipboard.wait", `{"after":0}`); perr != nil || got != `{"id":1,"image":false,"local":true}` {
		t.Errorf("wait = %s, %v", got, perr)
	}
	if _, perr := call("clipboard.wait", `{"after":"x"}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Errorf("geçersiz after: %v", perr)
	}
	for _, p := range []string{`{"text":"a\nb"}`, `{"text":"gizli-metin","sensitive":true}`} {
		if _, perr := call("clipboard.set", p); perr != nil {
			t.Fatal(perr)
		}
	}
	if len(f.sets) != 2 || f.sets[0] != "a\nb|false" || f.sets[1] != "gizli-metin|true" {
		t.Fatalf("yazılan = %q", f.sets)
	}
	big, _ := json.Marshal(map[string]string{"text": strings.Repeat("ş", clipboard.MaxBytes/2+1)})
	for _, p := range []string{`{}`, `{"text":""}`, `{"text":3}`, `{"text":"a\u0000"}`, string(big), `{"text":"a","sensitive":1}`} {
		if _, perr := call("clipboard.set", p); perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("geçersiz params kabul edildi: %.40s", p)
		}
	}
	for err, reason := range map[error]string{
		clipboard.ErrBusy: `{"reason":"busy"}`, clipboard.ErrTooLarge: `{"reason":"too_large"}`, errors.New("x"): ``,
	} {
		f.err = err
		if _, perr := call("clipboard.get", `{}`); perr == nil || perr.Code != protocol.CodeUnavailable || string(perr.Data) != reason {
			t.Errorf("%v → %+v", err, perr)
		}
		_, _ = call("clipboard.set", `{"text":"gizli-metin"}`)
	}
	if strings.Contains(log.String(), "gizli") {
		t.Fatalf("pano metni günlükte: %s", log.String())
	}
	if got, perr := call("audio.get", `{}`); perr != nil || !strings.Contains(got, "7") {
		t.Fatalf("diğer metotlar: %s %v", got, perr)
	}
}
