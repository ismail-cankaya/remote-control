package helper

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"image"
	"image/color"
	"image/png"
	"log/slog"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
)

type fakeMedia struct {
	info     MediaInfo
	art      []byte
	artErr   error
	artBlock chan struct{} // doluysa kapak okuması bunu bekler
	err      error
	artReads atomic.Int32
	calls    []string
	pos      time.Duration
}

func (f *fakeMedia) Now(context.Context) (MediaInfo, error) { return f.info, f.err }

func (f *fakeMedia) Art() (MediaInfo, []byte, error) {
	info, art, err := f.info, f.art, f.artErr
	f.artReads.Add(1)
	if f.artBlock != nil {
		<-f.artBlock
	}
	return info, art, err
}

func (f *fakeMedia) Control(_ context.Context, a string, p time.Duration) error {
	f.calls, f.pos = append(f.calls, a), p
	return f.err
}

func pngOf(t *testing.T, w, h int, c color.Color) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	for y := range h {
		for x := range w {
			img.Set(x, y, c)
		}
	}
	var b bytes.Buffer
	if err := png.Encode(&b, img); err != nil {
		t.Fatal(err)
	}
	return b.Bytes()
}

func mediaCall(t *testing.T, f *fakeMedia, log *bytes.Buffer) func(method, params string) (map[string]any, *protocol.Error) {
	h := WithMedia(f, slog.New(slog.NewTextHandler(log, nil)), Handler(&fakeOps{volume: 7}, 1, "u"))
	return func(method, params string) (map[string]any, *protocol.Error) {
		t.Helper()
		v, perr := h(context.Background(), method, json.RawMessage(params))
		if perr != nil {
			return nil, perr
		}
		b, err := json.Marshal(v)
		if err != nil {
			t.Fatal(err)
		}
		var m map[string]any
		if err := json.Unmarshal(b, &m); err != nil {
			t.Fatal(err)
		}
		return m, nil
	}
}

func TestMediaGet(t *testing.T) {
	var log bytes.Buffer
	f := &fakeMedia{
		info: MediaInfo{Title: " Gizli\n\u202eŞarkı ", Artist: strings.Repeat("ğ", 400), Status: "playing",
			Position: 61 * time.Second, Duration: 3 * time.Minute, Controls: MediaControls{Pause: true, Seek: true}},
		art: pngOf(t, 1200, 600, color.RGBA{200, 10, 10, 255}),
	}
	call := mediaCall(t, f, &log)
	m, perr := call("media.get", `{}`)
	if perr != nil {
		t.Fatal(perr)
	}
	if m["active"] != true || m["title"] != "Gizli  Şarkı" || m["positionMs"] != 61000.0 || m["durationMs"] != 180000.0 ||
		len([]rune(m["artist"].(string))) != maxMediaText {
		t.Errorf("medya = %v", m)
	}
	if c := m["controls"].(map[string]any); c["pause"] != true || c["seek"] != true || c["next"] != false {
		t.Errorf("işlemler = %v", c)
	}
	for range 200 { // kapak arka planda gelir
		if m, _ = call("media.get", `{}`); m["art"] != nil {
			break
		}
		time.Sleep(10 * time.Millisecond)
	}
	if m["art"] == nil {
		t.Fatal("kapak gelmedi")
	}
	a, perr := call("media.art", `{"id":"`+m["art"].(string)+`"}`)
	if perr != nil {
		t.Fatal(perr)
	}
	raw, _ := base64.StdEncoding.DecodeString(a["data"].(string))
	img, kind, err := image.Decode(bytes.NewReader(raw))
	if err != nil || kind != "jpeg" || img.Bounds().Dx() != artSide || img.Bounds().Dy() != artSide/2 {
		t.Fatalf("kapak: %v %v %v", kind, err, img)
	}
	if r, _, _, _ := img.At(100, 100).RGBA(); r>>8 < 180 {
		t.Errorf("kapak rengi bozuk: %d", r>>8)
	}
	if _, perr := call("media.art", `{"id":"eski"}`); perr == nil || perr.Code != protocol.CodeNotFound {
		t.Errorf("eski kapak = %v", perr)
	}
	if strings.Contains(log.String(), "Gizli") {
		t.Error("parça adı günlüğe yazıldı")
	}
	f.err = ErrNoMedia
	if m, perr := call("media.get", `{}`); perr != nil || m["active"] != false || m["title"] != nil {
		t.Errorf("medya yokken = %v %v", m, perr)
	}
	f.err = errors.New("bozuk")
	for range 3 {
		if _, perr := call("media.get", `{}`); perr == nil || perr.Code != protocol.CodeUnavailable {
			t.Errorf("hata = %v", perr)
		}
	}
	if n := strings.Count(log.String(), "okunamadı"); n != 1 {
		t.Errorf("aynı hata günlüğe %d kez yazıldı", n)
	}
	if m, perr := call("audio.get", `{}`); perr != nil || m["volume"] != 7.0 {
		t.Errorf("diğer metotlar geçmeli: %v %v", m, perr)
	}
}

func TestMediaArtRefresh(t *testing.T) {
	f := &fakeMedia{info: MediaInfo{Title: "a", Status: "playing"}}
	now := time.Now()
	h := &mediaHub{ops: f, now: func() time.Time { return now }}
	ask := func() string {
		t.Helper()
		s, err := h.get(context.Background(), slog.New(slog.DiscardHandler))
		if err != nil {
			t.Fatal(err)
		}
		return s.Art
	}
	// get, istekten sonra arka plandaki okumanın bitmesini bekleyip sonucu döner.
	get := func() string {
		t.Helper()
		ask()
		for range 200 {
			h.mu.Lock()
			reading, id := h.reading, h.artID
			h.mu.Unlock()
			if !reading {
				return id
			}
			time.Sleep(5 * time.Millisecond)
		}
		t.Fatal("kapak okuması bitmedi")
		return ""
	}
	if get() != "" {
		t.Error("kapak yokken kimlik verildi")
	}
	f.art = pngOf(t, 10, 10, color.White) // kapak addan sonra geldi
	now = now.Add(2 * time.Second)
	first := get()
	if first == "" {
		t.Fatal("geç gelen kapak okunmadı")
	}
	now = now.Add(9 * time.Second)
	reads := f.artReads.Load()
	if get(); f.artReads.Load() != reads {
		t.Error("yerleşen kapak her seferinde yeniden okundu")
	}
	now = now.Add(artRefresh)
	f.art, f.artErr = nil, errors.New("süre doldu")
	if got := get(); f.artReads.Load() != reads+1 || got != first {
		t.Errorf("okuma hatasında eldeki kapak kalmalı: %q", got)
	}
	f.info.Title, f.art, f.artErr = "b", pngOf(t, 10, 10, color.Black), nil
	second := get()
	if second == "" || second == first {
		t.Errorf("yeni parçanın kapağı = %q", second)
	}
	f.info.Title, f.art = "c", []byte("resim değil")
	if get() != "" {
		t.Error("çözülemeyen kapak bildirildi")
	}

	// Takılan okuma ne bilgiyi ne denetimi bekletir; sonucu artık başka çalan parçaya yazılmaz.
	f.info.Title, f.art, f.artBlock = "d", pngOf(t, 10, 10, color.White), make(chan struct{})
	reads = f.artReads.Load()
	ask()
	for f.artReads.Load() == reads {
		time.Sleep(time.Millisecond)
	}
	f.info.Title = "e"
	for range 5 {
		ask()
	}
	if f.artReads.Load() != reads+1 {
		t.Error("takılan okuma sürerken yenisi başladı")
	}
	close(f.artBlock)
	for range 200 {
		h.mu.Lock()
		reading, id := h.reading, h.artID
		h.mu.Unlock()
		if id != "" {
			t.Fatal("önceki parçanın kapağı yeni parçaya yazıldı")
		}
		if !reading {
			return
		}
		time.Sleep(5 * time.Millisecond)
	}
	t.Error("okuma bitmedi")
}

func TestMediaControl(t *testing.T) {
	f := &fakeMedia{}
	call := mediaCall(t, f, &bytes.Buffer{})
	for _, p := range []string{`{}`, `{"action":"stop"}`, `{"action":"seek"}`, `{"action":"seek","positionMs":-1}`,
		`{"action":"seek","positionMs":9223372036854775807}`, `{"action":"seek","positionMs":1.5}`, `[]`} {
		if _, perr := call("media.control", p); perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("%s: %v", p, perr)
		}
	}
	if len(f.calls) != 0 {
		t.Fatalf("geçersiz istek oynatıcıya gitti: %v", f.calls)
	}
	if _, perr := call("media.control", `{"action":"seek","positionMs":90500}`); perr != nil || f.pos != 90500*time.Millisecond {
		t.Errorf("sarma: %v %v", perr, f.pos)
	}
	for err, code := range map[error]string{
		ErrNoMedia: protocol.CodeNotFound, ErrMediaRefused: protocol.CodeUnavailable, errors.New("x"): protocol.CodeUnavailable,
	} {
		f.err = err
		if _, perr := call("media.control", `{"action":"next"}`); perr == nil || perr.Code != code {
			t.Errorf("%v: %v", err, perr)
		}
	}
}

func TestLivePosition(t *testing.T) {
	now := time.Now()
	for _, c := range []struct {
		name     string
		pos, dur time.Duration
		updated  time.Time
		rate     float64
		playing  bool
		want     time.Duration
	}{
		{"çalıyor", 10 * time.Second, time.Minute, now.Add(-5 * time.Second), 1, true, 15 * time.Second},
		{"hızlı", 10 * time.Second, time.Minute, now.Add(-5 * time.Second), 2, true, 20 * time.Second},
		{"durdu", 10 * time.Second, time.Minute, now.Add(-5 * time.Second), 1, false, 10 * time.Second},
		{"zaman yok", 10 * time.Second, time.Minute, time.Unix(0, 0), 1, true, 10 * time.Second},
		{"sonu aşmaz", 50 * time.Second, time.Minute, now.Add(-time.Hour), 1, true, time.Minute},
		{"eksi", -time.Second, time.Minute, now, 1, false, 0},
	} {
		if got := livePosition(c.pos, c.dur, c.updated, now, c.rate, c.playing); got != c.want {
			t.Errorf("%s: %v, beklenen %v", c.name, got, c.want)
		}
	}
}

func TestShrinkArtRejectsHugeImage(t *testing.T) {
	// 60 000 × 60 000 bildiren küçük PNG: çözülmeden reddedilmeli.
	b := pngOf(t, 1, 1, color.White)
	copy(b[16:24], []byte{0, 0, 0xEA, 0x60, 0, 0, 0xEA, 0x60})
	if _, err := shrinkArt(b); err == nil {
		t.Error("dev görsel kabul edildi")
	}
}
