package audio

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

type fakeHelper struct {
	mu        sync.Mutex
	approve   bool
	confirms  int
	indicator []bool
}

func (f *fakeHelper) Call(ctx context.Context, method string, params any) (json.RawMessage, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	switch method {
	case "audio.confirm":
		f.confirms++
		return json.Marshal(map[string]bool{"approved": f.approve})
	case "audio.indicator":
		f.indicator = append(f.indicator, params.(map[string]any)["active"].(bool))
		return json.RawMessage(`{}`), nil
	case "audio.read":
		time.Sleep(5 * time.Millisecond)
		return json.Marshal(map[string]any{"data": bytes.Repeat([]byte{7, 0}, 960), "next": params.(map[string]uint64)["after"] + 1920})
	}
	return nil, io.EOF
}

type env struct {
	h       *Handler
	helper  *fakeHelper
	srv     *httptest.Server
	allowed atomic.Bool
	revoked atomic.Bool
	now     atomic.Int64
	paused  atomic.Bool
}

func newEnv(t *testing.T) *env {
	e := &env{helper: &fakeHelper{}}
	e.now.Store(1000)
	e.h = New(Options{
		Auth: func(tok string) (string, string, bool) {
			return "c-" + tok, "Telefon " + tok, tok != "kötü" && !e.revoked.Load()
		},
		Helper:  func() Caller { return e.helper },
		Allowed: e.allowed.Load,
		Paused:  e.paused.Load,
		Now:     func() time.Time { return time.Unix(e.now.Load(), 0) },
		Log:     slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	e.srv = httptest.NewServer(e.h)
	t.Cleanup(e.srv.Close)
	return e
}

func (e *env) get(t *testing.T, tok, query string) *http.Response {
	t.Helper()
	req, _ := http.NewRequest("GET", e.srv.URL+"/audio/stream"+query, nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	res, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { res.Body.Close() })
	return res
}

func (e *env) idle(t *testing.T) {
	t.Helper()
	for range 400 {
		e.h.mu.Lock()
		n := len(e.h.streams)
		e.h.mu.Unlock()
		if n == 0 {
			return
		}
		time.Sleep(5 * time.Millisecond)
	}
	t.Fatal("yayın bitmedi")
}

func TestStreamAsksOnceAndShowsIndicator(t *testing.T) {
	e := newEnv(t)
	e.helper.approve = true
	res := e.get(t, "a", "")
	if res.StatusCode != 200 || res.Header.Get("Audio-Format") != "s16le;rate=48000;channels=2" {
		t.Fatalf("%d %v", res.StatusCode, res.Header)
	}
	buf := make([]byte, silenceFrames*4+1920)
	if _, err := io.ReadFull(res.Body, buf); err != nil || buf[len(buf)-2] != 7 {
		t.Fatalf("ses gelmedi: %v", err)
	}
	res.Body.Close()
	e.idle(t)
	// Kısa kopmadan sonra yeniden sorulmaz; süre dolunca sorulur.
	e.get(t, "a", "").Body.Close()
	e.idle(t)
	if e.helper.confirms != 1 {
		t.Fatalf("soru sayısı %d", e.helper.confirms)
	}
	e.now.Add(int64(grantKeep/time.Second) + 1)
	e.get(t, "a", "").Body.Close()
	e.idle(t)
	e.helper.mu.Lock()
	defer e.helper.mu.Unlock()
	if e.helper.confirms != 2 {
		t.Fatalf("soru sayısı %d", e.helper.confirms)
	}
	if n := len(e.helper.indicator); n < 1 || !e.helper.indicator[0] {
		t.Fatalf("gösterge %v", e.helper.indicator)
	}
}

func TestStreamDenied(t *testing.T) {
	e := newEnv(t)
	for range 2 { // ikincisi sormadan reddedilir
		if res := e.get(t, "a", ""); res.StatusCode != http.StatusForbidden {
			t.Fatalf("%d", res.StatusCode)
		}
	}
	if e.helper.confirms != 1 {
		t.Fatalf("soru sayısı %d", e.helper.confirms)
	}
}

func TestStreamAllowedSettingAndRevocation(t *testing.T) {
	e := newEnv(t)
	e.allowed.Store(true)
	res := e.get(t, "a", "?quality=low")
	if res.StatusCode != 200 || res.Header.Get("Audio-Format") != "s16le;rate=24000;channels=1" || e.helper.confirms != 0 {
		t.Fatalf("%d %v", res.StatusCode, res.Header)
	}
	e.allowed.Store(false) // ayar kapanınca süren yayın biter
	if _, err := io.Copy(io.Discard, res.Body); err != nil {
		t.Logf("kapanış: %v", err)
	}
	e.idle(t)

	e.helper.approve = true
	res = e.get(t, "a", "")
	e.revoked.Store(true) // eşleştirme iptal edilince de biter
	_, _ = io.Copy(io.Discard, res.Body)
	e.idle(t)
}

func TestStreamRejectsBadRequests(t *testing.T) {
	e := newEnv(t)
	e.allowed.Store(true)
	if res := e.get(t, "kötü", ""); res.StatusCode != http.StatusUnauthorized {
		t.Fatalf("%d", res.StatusCode)
	}
	if res := e.get(t, "a", "?quality=x"); res.StatusCode != http.StatusBadRequest {
		t.Fatalf("%d", res.StatusCode)
	}
	for _, tok := range []string{"a", "b", "c"} {
		if res := e.get(t, tok, ""); res.StatusCode != 200 {
			t.Fatalf("%s %d", tok, res.StatusCode)
		}
	}
	if res := e.get(t, "d", ""); res.StatusCode != http.StatusTooManyRequests {
		t.Fatalf("dördüncü dinleyici: %d", res.StatusCode)
	}
	if res := e.get(t, "a", ""); res.StatusCode != 200 { // aynı cihaz eskisinin yerine geçer
		t.Fatalf("yeniden: %d", res.StatusCode)
	}
}

// Görüşme sürerken yayın kopmaz ama bilgisayarın sesi gitmez; bitince sürer.
func TestStreamPausedDuringCall(t *testing.T) {
	e := newEnv(t)
	e.allowed.Store(true)
	e.paused.Store(true)
	res := e.get(t, "a", "")
	buf := make([]byte, 3*silenceFrames*4)
	if _, err := io.ReadFull(res.Body, buf); err != nil || bytes.IndexByte(buf, 7) >= 0 {
		t.Fatalf("görüşmede ses gitmemeli: %v", err)
	}
	e.paused.Store(false)
	for deadline := time.Now().Add(5 * time.Second); ; {
		if _, err := io.ReadFull(res.Body, buf); err != nil || time.Now().After(deadline) {
			t.Fatalf("ses sürmedi: %v", err)
		}
		if bytes.IndexByte(buf, 7) >= 0 {
			return
		}
	}
}

func TestDownmix(t *testing.T) {
	got := Downmix([]byte{4, 0, 8, 0, 4, 0, 8, 0, 0xFC, 0xFF, 0xFC, 0xFF, 0xFC, 0xFF, 0xFC, 0xFF, 1})
	if !bytes.Equal(got, []byte{6, 0, 0xFC, 0xFF}) {
		t.Fatalf("%v", got)
	}
}
