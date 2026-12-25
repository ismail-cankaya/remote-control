package helper

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen/input"
)

type fakeOps struct {
	mu         sync.Mutex
	locks      int
	volume     int
	muted      bool
	keys       []uint16
	combos     [][]string
	logoffs    []bool
	window     string
	failVol    error
	recycled   []string
	recycleErr map[string]error
	indicator  []string

	confirms        []string
	confirmAns      bool
	confirmTimedOut bool
}

func (f *fakeOps) ScreenIndicator(active, recording bool, viewer string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	if active && recording {
		f.indicator = append(f.indicator, "rec "+viewer)
	} else if active {
		f.indicator = append(f.indicator, "on "+viewer)
	} else {
		f.indicator = append(f.indicator, "off")
	}
	return nil
}

func (f *fakeOps) ConfirmElevation(viewer string, timeout time.Duration) (bool, bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.confirms = append(f.confirms, viewer)
	return f.confirmAns, f.confirmTimedOut, nil
}

func (f *fakeOps) Keys(codes []string) error {
	if len(codes) == 0 || codes[0] == "Yok" {
		return input.ErrCombo
	}
	f.combos = append(f.combos, codes)
	return nil
}

func (f *fakeOps) Monitors() (any, error) {
	return []map[string]any{{"index": 0, "name": "D1", "primary": true}}, nil
}

func (f *fakeOps) Recycle(p string) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.recycled = append(f.recycled, p)
	return f.recycleErr[p]
}

func (f *fakeOps) Lock() error { f.mu.Lock(); f.locks++; f.mu.Unlock(); return nil }
func (f *fakeOps) Volume() (int, bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return f.volume, f.muted, f.failVol
}
func (f *fakeOps) SetVolume(v int) error { f.mu.Lock(); f.volume = v; f.mu.Unlock(); return nil }
func (f *fakeOps) SetMuted(m bool) error { f.mu.Lock(); f.muted = m; f.mu.Unlock(); return nil }
func (f *fakeOps) MediaKey(vk uint16) error {
	f.mu.Lock()
	f.keys = append(f.keys, vk)
	f.mu.Unlock()
	return nil
}
func (f *fakeOps) Logoff(force bool) error {
	f.mu.Lock()
	f.logoffs = append(f.logoffs, force)
	f.mu.Unlock()
	return nil
}
func (f *fakeOps) ActiveWindow() string { return f.window }

func call(t *testing.T, h ipc.Handler, method, params string) (string, *protocol.Error) {
	t.Helper()
	if params == "" {
		params = "{}"
	}
	res, perr := h(context.Background(), method, json.RawMessage(params))
	if perr != nil {
		return "", perr
	}
	b, err := json.Marshal(res)
	if err != nil {
		t.Fatal(err)
	}
	return string(b), nil
}

func TestHandlerDispatch(t *testing.T) {
	ops := &fakeOps{volume: 35, window: "Belge1 - Word"}
	h := Handler(ops, 1, "İsmail")
	if got, _ := call(t, h, "session.info", ""); got != `{"sessionId":1,"user":"İsmail","activeWindow":"Belge1 - Word"}` {
		t.Errorf("session.info = %s", got)
	}
	ops.window = ""
	if got, _ := call(t, h, "session.info", ""); got != `{"sessionId":1,"user":"İsmail","activeWindow":null}` {
		t.Errorf("boş pencere = %s", got)
	}
	if _, perr := call(t, h, "session.lock", ""); perr != nil || ops.locks != 1 {
		t.Errorf("lock = %v, %d", perr, ops.locks)
	}
	if got, _ := call(t, h, "audio.get", ""); got != `{"volume":35,"muted":false}` {
		t.Errorf("audio.get = %s", got)
	}
	if got, _ := call(t, h, "audio.set", `{"volume":60}`); got != `{"volume":60,"muted":false}` {
		t.Errorf("audio.set = %s", got)
	}
	if got, _ := call(t, h, "audio.mute", `{"muted":true}`); got != `{"volume":60,"muted":true}` {
		t.Errorf("audio.mute = %s", got)
	}
	if _, perr := call(t, h, "audio.mediaKey", `{"key":"next"}`); perr != nil {
		t.Errorf("mediaKey = %v", perr)
	}
	if _, perr := call(t, h, "foo.bar", ""); perr == nil || perr.Code != protocol.CodeUnknownMethod {
		t.Errorf("bilinmeyen = %v", perr)
	}
}

func TestAudioErrorIsUnavailable(t *testing.T) {
	ops := &fakeOps{failVol: errors.New("aygıt yok")}
	if _, perr := call(t, Handler(ops, 1, "x"), "audio.get", ""); perr == nil || perr.Code != protocol.CodeUnavailable {
		t.Errorf("err = %v", perr)
	}
}

func TestVolumeRangeValidated(t *testing.T) {
	ops := &fakeOps{volume: 35}
	h := Handler(ops, 1, "x")
	for _, p := range []string{`{"volume":-1}`, `{"volume":101}`, `{"volume":"50"}`, `{}`, `{"volume":50.5}`} {
		if _, perr := call(t, h, "audio.set", p); perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("%s: err = %v", p, perr)
		}
	}
	if _, perr := call(t, h, "audio.mute", `{}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Errorf("mute eksik: %v", perr)
	}
	if ops.volume != 35 {
		t.Errorf("geçersiz istek sesi değiştirdi: %d", ops.volume)
	}
}

func TestMediaKeyMapping(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "x")
	want := map[string]uint16{"playPause": 0xB3, "next": 0xB0, "previous": 0xB1, "stop": 0xB2}
	for key, vk := range want {
		ops.keys = nil
		if _, perr := call(t, h, "audio.mediaKey", `{"key":"`+key+`"}`); perr != nil {
			t.Fatalf("%s: %v", key, perr)
		}
		if len(ops.keys) != 1 || ops.keys[0] != vk {
			t.Errorf("%s → %v, want %#x", key, ops.keys, vk)
		}
	}
	ops.keys = nil
	if _, perr := call(t, h, "audio.mediaKey", `{"key":"volumeUp"}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Errorf("bilinmeyen tuş: %v", perr)
	}
	if len(ops.keys) != 0 {
		t.Error("bilinmeyen tuş gönderildi")
	}
}

func TestInputKeys(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "x")
	if _, perr := call(t, h, "input.keys", `{"keys":["ControlLeft","KeyC"]}`); perr != nil {
		t.Fatal(perr)
	}
	if len(ops.combos) != 1 || strings.Join(ops.combos[0], "+") != "ControlLeft+KeyC" {
		t.Errorf("bileşim = %v", ops.combos)
	}
	for _, p := range []string{`{}`, `{"keys":"KeyA"}`, `{"keys":[1]}`, `{"keys":[]}`, `{"keys":["Yok"]}`} {
		if _, perr := call(t, h, "input.keys", p); perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("%s: %v", p, perr)
		}
	}
}

func TestLogoffRepliesBeforeLoggingOff(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "x")
	if _, perr := call(t, h, "session.logoff", `{"force":true}`); perr != nil {
		t.Fatal(perr)
	}
	ops.mu.Lock()
	immediate := len(ops.logoffs)
	ops.mu.Unlock()
	if immediate != 0 {
		t.Error("oturum yanıttan önce kapatılmamalı")
	}
	deadline := time.Now().Add(3 * time.Second)
	for {
		ops.mu.Lock()
		n := len(ops.logoffs)
		ops.mu.Unlock()
		if n == 1 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("oturum kapatılmadı")
		}
		time.Sleep(10 * time.Millisecond)
	}
	if !ops.logoffs[0] {
		t.Error("force iletilmedi")
	}
}

func TestCoreAudioReadWriteSameValue(t *testing.T) {
	a := newCoreAudio()
	defer a.close()
	level, err := a.scalar()
	if err != nil {
		t.Skipf("ses uç noktası yok: %v", err)
	}
	if err := a.setScalar(level); err != nil {
		t.Fatal(err)
	}
	again, err := a.scalar()
	if err != nil || again != level {
		t.Errorf("seviye %v → %v (%v)", level, again, err)
	}
	muted, err := a.muted()
	if err != nil {
		t.Fatal(err)
	}
	if err := a.setMuted(muted); err != nil {
		t.Fatal(err)
	}
}

func TestHelperExitsWhenPipeCloses(t *testing.T) {
	tu, _ := windows.GetCurrentProcessToken().GetTokenUser()
	sid, _ := tu.User.Sid.Copy()
	name := ipc.RandomName()
	l, err := ipc.Listen(name, sid)
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	done := make(chan error, 1)
	go func() {
		done <- Run(context.Background(), name, Handler(&fakeOps{}, 1, "x"), func(ipc.ServerInfo) error { return nil })
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := l.Accept(ctx, uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := conn.Call(ctx, "session.lock", nil); err != nil {
		t.Fatal(err)
	}
	conn.Close()
	select {
	case <-done:
	case <-time.After(3 * time.Second):
		t.Fatal("yardımcı boru kapanınca çıkmadı")
	}
}

func TestRecycleDispatch(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "x")
	got, perr := call(t, h, "fs.recycle", `{"paths":["C:\\a\\b.txt","D:\\klasör"]}`)
	if perr != nil {
		t.Fatal(perr)
	}
	want := `{"results":[{"path":"C:\\a\\b.txt","ok":true},{"path":"D:\\klasör","ok":true}]}`
	if got != want {
		t.Errorf("fs.recycle = %s\nwant %s", got, want)
	}
	if len(ops.recycled) != 2 || ops.recycled[0] != `C:\a\b.txt` || ops.recycled[1] != `D:\klasör` {
		t.Errorf("Recycle çağrıları = %q", ops.recycled)
	}
}

func TestRecycleParamsValidated(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "x")
	many := make([]string, 501)
	for i := range many {
		many[i] = `C:\a`
	}
	b, _ := json.Marshal(map[string]any{"paths": many})
	for _, p := range []string{
		`{}`,
		`{"paths":[]}`,
		`{"paths":"C:\\a"}`,
		`{"paths":[1]}`,
		`{"paths":["göreli\\yol"]}`,
		`{"paths":["C:\\a\\..\\b"]}`,
		`{"paths":["\\\\sunucu\\pay"]}`,
		string(b),
	} {
		if _, perr := call(t, h, "fs.recycle", p); perr == nil || perr.Code != protocol.CodeInvalidParams {
			t.Errorf("%s → %v", p, perr)
		}
	}
	if len(ops.recycled) != 0 {
		t.Errorf("geçersiz istekte Recycle çağrıldı: %q", ops.recycled)
	}
}

func TestRecycleErrorMapping(t *testing.T) {
	ops := &fakeOps{recycleErr: map[string]error{
		`C:\yok`:   ErrRecycleNotFound,
		`C:\kilit`: ErrRecycleDenied,
		`C:\garip`: errors.New("beklenmeyen"),
	}}
	h := Handler(ops, 1, "x")
	got, perr := call(t, h, "fs.recycle", `{"paths":["C:\\yok","C:\\kilit","C:\\garip","C:\\tamam"]}`)
	if perr != nil {
		t.Fatal(perr)
	}
	want := `{"results":[{"path":"C:\\yok","ok":false,"code":"not_found"},{"path":"C:\\kilit","ok":false,"code":"permission_denied"},{"path":"C:\\garip","ok":false,"code":"unavailable"},{"path":"C:\\tamam","ok":true}]}`
	if got != want {
		t.Errorf("sonuç = %s\nwant %s", got, want)
	}
}

// Windows, geri dönüşüm kutusu olmayan sürücüde, kutu kapalıyken veya dosya
// kutudan büyükse FOF_NOCONFIRMATION ile sormadan kalıcı siler; ön denetim
// bunları "unavailable" yapar (ADR-0023: sessizce kalıcı silme yok).
func TestRecyclePrecheck(t *testing.T) {
	const mb = 1 << 20
	cases := []struct {
		name  string
		fixed bool
		nuke  bool
		max   int64
		size  int64
		ok    bool
	}{
		{"sabit disk, sınır içinde", true, false, 100 * mb, 10 * mb, true},
		{"sınır bilinmiyor", true, false, -1, 10 * mb, true},
		{"çıkarılabilir sürücü", false, false, 100 * mb, 1, false},
		{"kutu kapalı", true, true, 100 * mb, 1, false},
		{"kutudan büyük", true, false, 100 * mb, 101 * mb, false},
		{"boyut ölçülemedi", true, false, 100 * mb, -1, false},
	}
	for _, c := range cases {
		err := recyclePrecheck(c.fixed, c.nuke, c.max, c.size)
		if (err == nil) != c.ok {
			t.Errorf("%s: err = %v", c.name, err)
		}
		if err != nil && !errors.Is(err, ErrRecycleUnavailable) {
			t.Errorf("%s: err = %v, want ErrRecycleUnavailable", c.name, err)
		}
	}
}

func TestScreenIndicatorAndMonitors(t *testing.T) {
	ops := &fakeOps{}
	h := Handler(ops, 1, "İsmail")
	if _, perr := call(t, h, "screen.indicator", `{"active":true,"viewer":"Telefon"}`); perr != nil {
		t.Fatal(perr)
	}
	if _, perr := call(t, h, "screen.indicator", `{"active":false}`); perr != nil {
		t.Fatal(perr)
	}
	if _, perr := call(t, h, "screen.indicator", `{"active":true,"recording":true,"viewer":"T"}`); perr != nil {
		t.Fatal(perr)
	}
	if _, perr := call(t, h, "screen.indicator", `{"viewer":"x"}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Errorf("active yok = %v", perr)
	}
	if len(ops.indicator) != 3 || ops.indicator[2] != "rec T" || ops.indicator[0] != "on Telefon" || ops.indicator[1] != "off" {
		t.Errorf("gösterge = %v", ops.indicator)
	}
	if got, _ := call(t, h, "screen.monitors", ""); got != `{"monitors":[{"index":0,"name":"D1","primary":true}]}` {
		t.Errorf("screen.monitors = %s", got)
	}
}

func TestScreenConfirm(t *testing.T) {
	ops := &fakeOps{confirmAns: true}
	h := Handler(ops, 1, "İsmail")
	if got, _ := call(t, h, "screen.confirm", `{"viewer":"Telefon"}`); got != `{"approved":true}` {
		t.Errorf("onay = %s", got)
	}
	ops.confirmAns = false
	if got, _ := call(t, h, "screen.confirm", `{"viewer":"Telefon"}`); got != `{"approved":false,"reason":"rejected"}` {
		t.Errorf("red = %s", got)
	}
	ops.confirmTimedOut = true
	if got, _ := call(t, h, "screen.confirm", `{"viewer":"Telefon"}`); got != `{"approved":false,"reason":"timeout"}` {
		t.Errorf("zaman aşımı = %s", got)
	}
	if _, perr := call(t, h, "screen.confirm", `{"viewer":3}`); perr == nil || perr.Code != protocol.CodeInvalidParams {
		t.Errorf("geçersiz viewer = %v", perr)
	}
	if len(ops.confirms) != 3 || ops.confirms[0] != "Telefon" {
		t.Errorf("sorular = %v", ops.confirms)
	}
}
