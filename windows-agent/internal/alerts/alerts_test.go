package alerts

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strconv"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/sysinfo"
)

const gb = 1 << 30

type fake struct {
	mu    sync.Mutex
	disks []sysinfo.Disk
	bat   *sysinfo.Battery
	now   time.Time
	auth  bool
}

func (f *fake) set(fn func()) { f.mu.Lock(); defer f.mu.Unlock(); fn() }

func newHub(t *testing.T) (*Hub, *fake, *httptest.Server) {
	t.Helper()
	f := &fake{now: time.Date(2026, 12, 23, 10, 0, 0, 0, time.UTC), auth: true}
	h := New(Options{
		Auth: func(tok string) (string, bool) {
			f.mu.Lock()
			defer f.mu.Unlock()
			return "telefon-" + tok, f.auth && tok != "kötü"
		},
		Disks:   func() []sysinfo.Disk { f.mu.Lock(); defer f.mu.Unlock(); return f.disks },
		Battery: func() *sysinfo.Battery { f.mu.Lock(); defer f.mu.Unlock(); return f.bat },
		Now:     func() time.Time { f.mu.Lock(); defer f.mu.Unlock(); return f.now },
	})
	srv := httptest.NewServer(h)
	t.Cleanup(srv.Close)
	return h, f, srv
}

type reply struct {
	Epoch  string
	Last   uint64
	Alerts []Alert
}

func get(t *testing.T, srv *httptest.Server, tok, query string) (int, reply) {
	t.Helper()
	req, _ := http.NewRequest("GET", srv.URL+"/alerts?"+query, nil)
	req.Header.Set("Authorization", "Bearer "+tok)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Error(err)
		return 0, reply{}
	}
	defer resp.Body.Close()
	var r reply
	_ = json.NewDecoder(resp.Body).Decode(&r)
	return resp.StatusCode, r
}

func TestDiskAlertOncePerEpisode(t *testing.T) {
	h, f, _ := newHub(t)
	step := func(free uint64) int {
		f.set(func() { f.disks = []sysinfo.Disk{{Mount: "C:", TotalBytes: 500 * gb, FreeBytes: free}} })
		h.check()
		return len(h.list)
	}
	for i, s := range []struct {
		free uint64
		want int
	}{{20 * gb, 0}, {9 * gb, 1}, {8 * gb, 1}, {11 * gb, 1}, {9 * gb, 1}, {13 * gb, 1}, {9 * gb, 2}} {
		if n := step(s.free); n != s.want {
			t.Fatalf("%d. adım: %d uyarı, beklenen %d", i, n, s.want)
		}
	}
	// Küçük diskte sınır %10.
	f.set(func() { f.disks = []sysinfo.Disk{{Mount: "E:", TotalBytes: 30 * gb, FreeBytes: 5 * gb}} })
	h.check()
	if len(h.list) != 2 {
		t.Fatal("30 GB diskte 5 GB boş yer az değildir")
	}
}

func TestBatteryLevels(t *testing.T) {
	h, f, _ := newHub(t)
	for i, s := range []struct {
		percent  int
		charging bool
		want     int
	}{{50, false, 0}, {20, false, 1}, {15, false, 1}, {10, false, 2}, {5, false, 2}, {6, true, 2}, {8, false, 3}, {19, false, 3}, {30, false, 3}, {18, false, 4}} {
		f.set(func() { f.bat = &sysinfo.Battery{Percent: s.percent, Charging: s.charging} })
		h.check()
		if len(h.list) != s.want {
			t.Fatalf("%d. adım (%d%%): %d uyarı, beklenen %d", i, s.percent, len(h.list), s.want)
		}
	}
}

func TestLongPoll(t *testing.T) {
	h, f, srv := newHub(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go h.Run(ctx)
	f.set(func() { f.bat = &sysinfo.Battery{Percent: 9} })
	// İlk yoklama denetimi hemen başlatır.
	code, r := get(t, srv, "a", "kinds=disk,battery&wait=5")
	if code != 200 || len(r.Alerts) != 1 || r.Alerts[0].Percent != 9 || r.Last != 1 {
		t.Fatalf("%d %+v", code, r)
	}
	q := "epoch=" + r.Epoch + "&after=1&kinds=disk"
	if _, r := get(t, srv, "a", q+"&wait=0"); len(r.Alerts) != 0 {
		t.Fatalf("görülen uyarı yinelendi: %+v", r)
	}
	if _, r := get(t, srv, "a", "epoch=eski&after=99&kinds=battery&wait=0"); len(r.Alerts) != 1 {
		t.Fatal("ajan yeniden başlamışsa numara yok sayılmalı")
	}
	if _, r := get(t, srv, "a", "kinds=disk&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("istenmeyen tür geldi")
	}
	f.set(func() { f.now = f.now.Add(25 * time.Hour) })
	if _, r := get(t, srv, "a", "kinds=battery&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("bir günden eski uyarı geldi")
	}
	// Aynı kumandanın yeni isteği eskisini bitirir.
	done := make(chan int, 1)
	go func() { c, _ := get(t, srv, "a", q+"&wait=30"); done <- c }()
	for start := time.Now(); ; time.Sleep(5 * time.Millisecond) {
		h.mu.Lock()
		n := len(h.waiting)
		h.mu.Unlock()
		if n == 1 {
			break
		}
		if time.Since(start) > 5*time.Second {
			t.Fatal("istek beklemeye geçmedi")
		}
	}
	get(t, srv, "a", q+"&wait=0")
	select {
	case c := <-done:
		if c != 200 {
			t.Fatal(c)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("eski istek asılı kaldı")
	}
}

func TestAuthAndParams(t *testing.T) {
	_, f, srv := newHub(t)
	if c, _ := get(t, srv, "kötü", "wait=0"); c != 401 {
		t.Fatal(c)
	}
	if c, _ := get(t, srv, "a", "wait=x"); c != 400 {
		t.Fatal(c)
	}
	f.set(func() { f.auth = false })
	if c, _ := get(t, srv, "a", "wait=0"); c != 401 {
		t.Fatal(c)
	}
}

func TestOtomasyonHaberi(t *testing.T) {
	h, _, srv := newHub(t)
	h.RuleRan("lock", false)
	h.RuleRan("sleep", true)
	if _, r := get(t, srv, "a", "wait=0&kinds=disk"); len(r.Alerts) != 0 {
		t.Fatalf("istemeyen kumanda aldı: %+v", r.Alerts)
	}
	_, r := get(t, srv, "a", "wait=0&kinds=rule")
	if len(r.Alerts) != 2 || r.Alerts[0].Action != "lock" || r.Alerts[0].Failed || !r.Alerts[1].Failed {
		t.Fatalf("uyarılar = %+v", r.Alerts)
	}
}

// Okunmamış mesaj uyarısı: konuşma başına son hâli, eskimeden, yalnız sahibine.
// Ek süre isteği kapalı telefona da ulaşır, yanıtlanınca kalkar.
func TestAskAlert(t *testing.T) {
	h, f, srv := newHub(t)
	h.SetAsk(4, "cocuk", "Oyun", "")
	for range keep + 5 {
		h.RuleRan("lock", false)
	}
	f.set(func() { f.now = f.now.Add(20 * time.Hour) })
	for _, c := range []string{"a", "b"} {
		_, r := get(t, srv, c, "kinds=ask&wait=0")
		if len(r.Alerts) != 1 || r.Alerts[0].Request != 4 || r.Alerts[0].Account != "cocuk" || r.Alerts[0].Name != "Oyun" {
			t.Fatalf("%+v", r.Alerts)
		}
	}
	h.ClearAsk(4)
	if _, r := get(t, srv, "a", "kinds=ask&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("yanıtlanan istek kaldı")
	}
}

func TestMessageAlert(t *testing.T) {
	h, f, srv := newHub(t)
	hide := false
	h.o.HideText = func() bool { return hide }
	h.SetMessage("telefon-a", 7, 1, "ilk")
	h.SetMessage("telefon-a", 9, 2, "ikinci")
	h.SetMessage("telefon-a", 9, 2, "ikinci")
	for range keep + 5 {
		h.RuleRan("lock", false)
	}
	f.set(func() { f.now = f.now.Add(3 * 24 * time.Hour) })
	_, r := get(t, srv, "a", "kinds=message&wait=0")
	if len(r.Alerts) != 1 || r.Alerts[0].MessageID != 9 || r.Alerts[0].Count != 2 || r.Alerts[0].Text != "ikinci" {
		t.Fatalf("%+v", r.Alerts)
	}
	hide = true
	if _, r := get(t, srv, "a", "kinds=message&wait=0"); r.Alerts[0].Text != "" {
		t.Fatal("sıkı modda metin")
	}
	if _, r := get(t, srv, "b", "kinds=message&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("başkasına gitti")
	}
	if _, r2 := get(t, srv, "a", "epoch="+r.Epoch+"&after="+strconv.FormatUint(r.Last, 10)+"&kinds=message&wait=0"); len(r2.Alerts) != 0 {
		t.Fatal("yinelendi")
	}
	h.ClearMessage("telefon-a")
	if _, r := get(t, srv, "a", "kinds=message&wait=0"); len(r.Alerts) != 0 {
		t.Fatal("okunan kaldı")
	}
}

// Güvenlik ağı uyarısı yalnız yöneticisine gider.
func TestGuardAlert(t *testing.T) {
	h := New(Options{})
	h.GuardAlert([]string{"tel"}, "stopped")
	if got := h.since("tel", 0, []string{KindGuard}); len(got) != 1 || got[0].What != "stopped" {
		t.Errorf("yönetici: %+v", got)
	}
	if got := h.since("tablet", 0, []string{KindGuard}); len(got) != 0 {
		t.Errorf("öteki kumanda: %+v", got)
	}
	if got := h.since("tel", 0, []string{KindDisk}); len(got) != 0 {
		t.Errorf("istenmeyen tür: %+v", got)
	}
}
