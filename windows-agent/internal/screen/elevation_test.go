package screen

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/screen/capture"
)

const secret = "Gizli-Parola-123"

type fakeVerifier struct {
	mu    sync.Mutex
	users []string
	good  string
}

func (v *fakeVerifier) Verify(domainUser, password string) error {
	v.mu.Lock()
	v.users = append(v.users, domainUser)
	v.mu.Unlock()
	if password != v.good {
		return errors.New("LogonUserW: kullanıcı adı veya parola yanlış (" + password + ")")
	}
	return nil
}

type fakeClock struct {
	mu sync.Mutex
	t  time.Time
}

func (c *fakeClock) now() time.Time { c.mu.Lock(); defer c.mu.Unlock(); return c.t }
func (c *fakeClock) add(d time.Duration) {
	c.mu.Lock()
	c.t = c.t.Add(d)
	c.mu.Unlock()
}

type erig struct {
	*mrig
	v      *fakeVerifier
	clock  *fakeClock
	method string
	logs   *bytes.Buffer
	owner  *fakeOwner
}

func newElevRig(t *testing.T, method string) *erig {
	t.Helper()
	r := &erig{mrig: newManagerRig(t), v: &fakeVerifier{good: secret}, clock: &fakeClock{t: time.Unix(1_800_000_000, 0)}, method: method, logs: &bytes.Buffer{}, owner: &fakeOwner{}}
	r.m.d.Verifier = r.v
	r.m.d.ConsoleUser = func(uint32) (string, error) { return `PC\ismail`, nil }
	r.m.d.Now = r.clock.now
	r.m.d.ElevationMethod = func() string { return r.method }
	r.m.d.Log = slog.New(slog.NewTextHandler(r.logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	r.m.d.PromptTimeout = 200 * time.Millisecond
	if _, err := r.m.Start(context.Background(), r.owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	return r
}

func pw(s string) *string { return &s }

func approvedCalls(p *fakeHelperProc) int {
	calls, _, _ := p.snapshot()
	n := 0
	for _, c := range calls {
		if c == `screen.setApproved {"approved":true}` {
			n++
		}
	}
	return n
}

func TestPasswordOK(t *testing.T) {
	r := newElevRig(t, "password")
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatal(err)
	}
	if approvedCalls(r.l.last()) != 1 {
		t.Fatal("yardımcıya setApproved gitmedi")
	}
	waitEvent(t, r.owner, "screen.elevated {}")
	if r.v.users[0] != `PC\ismail` {
		t.Fatalf("doğrulanan kullanıcı = %v", r.v.users)
	}
}

func TestPasswordRequired(t *testing.T) {
	r := newElevRig(t, "password")
	if err := r.m.Elevate(context.Background(), r.owner, nil); !errors.Is(err, ErrPasswordRequired) {
		t.Fatalf("err = %v", err)
	}
}

func TestBadPasswordCountsDown(t *testing.T) {
	r := newElevRig(t, "password")
	for want := 4; want >= 0; want-- {
		err := r.m.Elevate(context.Background(), r.owner, pw("yanlış"))
		var bp *BadPasswordError
		if !errors.As(err, &bp) || bp.Remaining != want {
			t.Fatalf("remaining: err = %v, want %d", err, want)
		}
	}
	err := r.m.Elevate(context.Background(), r.owner, pw(secret)) // kilitliyken doğru parola da reddedilir
	var lo *LockedOutError
	if !errors.As(err, &lo) || lo.RetryAfter != 5*time.Minute {
		t.Fatalf("kilit: %v", err)
	}
	// Yayını yeniden başlatmak kilidi sıfırlamaz.
	_ = r.m.Stop(r.owner)
	if _, err := r.m.Start(context.Background(), r.owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	r.clock.add(2 * time.Minute)
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); !errors.As(err, &lo) || lo.RetryAfter != 3*time.Minute {
		t.Fatalf("yeniden başlatma sonrası kilit: %v", err)
	}
	r.clock.add(3 * time.Minute)
	if err := r.m.Elevate(context.Background(), r.owner, pw("yanlış")); !errors.As(err, new(*BadPasswordError)) {
		t.Fatalf("kilit sonrası: %v", err)
	} else {
		var bp *BadPasswordError
		errors.As(err, &bp)
		if bp.Remaining != 4 {
			t.Fatalf("sayaç sıfırlanmadı: %d", bp.Remaining)
		}
	}
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatalf("doğru parola: %v", err)
	}
}

func TestPasswordNeverLogged(t *testing.T) {
	r := newElevRig(t, "password")
	err := r.m.Elevate(context.Background(), r.owner, pw(secret+"x"))
	if err == nil || strings.Contains(err.Error(), secret) {
		t.Fatalf("hata parolayı içeriyor: %v", err)
	}
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(r.logs.String(), secret) {
		t.Fatalf("günlükte parola var:\n%s", r.logs.String())
	}
	calls, _, _ := r.l.last().snapshot()
	for _, c := range calls {
		if strings.Contains(c, secret) {
			t.Fatalf("yardımcıya parola gitti: %s", c)
		}
	}
}

func (u *fakeUserHelper) setConfirm(f func(ctx context.Context) (json.RawMessage, error)) {
	u.mu.Lock()
	u.confirm = f
	u.mu.Unlock()
}

func TestPromptApprovedAndRejected(t *testing.T) {
	r := newElevRig(t, "prompt")
	r.user.setConfirm(func(context.Context) (json.RawMessage, error) {
		return json.RawMessage(`{"approved":false,"reason":"rejected"}`), nil
	})
	if err := r.m.Elevate(context.Background(), r.owner, nil); !errors.Is(err, ErrRejected) {
		t.Fatalf("red: %v", err)
	}
	if approvedCalls(r.l.last()) != 0 {
		t.Fatal("reddedilince onay gitti")
	}
	r.user.setConfirm(func(context.Context) (json.RawMessage, error) { return json.RawMessage(`{"approved":true}`), nil })
	if err := r.m.Elevate(context.Background(), r.owner, pw("yok sayılır")); err != nil {
		t.Fatalf("onay: %v", err)
	}
	if approvedCalls(r.l.last()) != 1 {
		t.Fatal("setApproved gitmedi")
	}
	found := false
	for _, c := range r.user.snapshot() {
		if c == `screen.confirm {"viewer":"Telefon"}` {
			found = true
		}
	}
	if !found {
		t.Fatalf("kullanıcı yardımcısı çağrıları = %v", r.user.snapshot())
	}
	waitEvent(t, r.owner, "screen.elevated {}")
}

func TestPromptTimeout(t *testing.T) {
	r := newElevRig(t, "prompt")
	r.user.setConfirm(func(context.Context) (json.RawMessage, error) {
		return json.RawMessage(`{"approved":false,"reason":"timeout"}`), nil
	})
	if err := r.m.Elevate(context.Background(), r.owner, nil); !errors.Is(err, ErrPromptTimeout) {
		t.Fatalf("zaman aşımı (yardımcı): %v", err)
	}
	// Yardımcı yanıt vermezse servis kendi süresiyle keser.
	r.user.setConfirm(func(ctx context.Context) (json.RawMessage, error) { <-ctx.Done(); return nil, ctx.Err() })
	start := time.Now()
	if err := r.m.Elevate(context.Background(), r.owner, nil); !errors.Is(err, ErrPromptTimeout) {
		t.Fatalf("zaman aşımı (servis): %v", err)
	}
	if time.Since(start) > 3*time.Second {
		t.Fatal("servis süresi uygulanmadı")
	}
}

func TestPromptWithoutUserSession(t *testing.T) {
	r := newElevRig(t, "prompt")
	r.m.d.UserHelper = func() UserHelper { return nil }
	if err := r.m.Elevate(context.Background(), r.owner, nil); !errors.Is(err, ErrNoSession) {
		t.Fatalf("err = %v", err)
	}
}

func TestApprovalDropsWhenStreamEnds(t *testing.T) {
	r := newElevRig(t, "password")
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatal(err)
	}
	if !r.m.Approved() {
		t.Fatal("onaylı değil")
	}
	_ = r.m.Stop(r.owner)
	if r.m.Approved() {
		t.Fatal("yayın bitince onay kalmamalı")
	}
	if _, err := r.m.Start(context.Background(), r.owner, 0, capture.Low, false); err != nil {
		t.Fatal(err)
	}
	if r.m.Approved() || approvedCalls(r.l.last()) != 0 {
		t.Fatal("yeni yayın onaylı başladı")
	}
}

func TestElevateWithoutStream(t *testing.T) {
	r := newElevRig(t, "password")
	if err := r.m.Elevate(context.Background(), &fakeOwner{}, pw(secret)); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başkasının yayını: %v", err)
	}
	_ = r.m.Stop(r.owner)
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("yayın yok: %v", err)
	}
}

// PC'de onay sorusu uzaktan izlenen masaüstünde açılır: soru beklerken kumandanın girişi PC'ye
// gitmez (kumanda kendi isteğine "Evet" diyemez); basılı tuşlar soru açılmadan bırakılır.
func TestPromptBlocksRemoteInputWhilePending(t *testing.T) {
	r := newElevRig(t, "prompt")
	asked := make(chan struct{})
	answer := make(chan json.RawMessage)
	r.user.setConfirm(func(ctx context.Context) (json.RawMessage, error) {
		close(asked)
		return <-answer, nil
	})
	done := make(chan error, 1)
	go func() { done <- r.m.Elevate(context.Background(), r.owner, nil) }()
	<-asked
	a := r.m.cur
	p := r.l.last()
	r.m.onInput(a, []byte(`{"t":"move","x":0.5,"y":0.5}`))
	r.m.onInput(a, []byte(`{"t":"button","b":"left","down":true}`))
	_, notifies, _ := p.snapshot()
	if want := []string{`screen.input {"t":"releaseAll"}`}; !slices.Equal(notifies, want) {
		t.Fatalf("soru beklerken giriş iletildi: %v", notifies)
	}
	answer <- json.RawMessage(`{"approved":true}`)
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	r.m.onInput(a, []byte(`{"t":"move","x":0.5,"y":0.5}`))
	_, notifies, _ = p.snapshot()
	if notifies[len(notifies)-1] != `screen.input {"t":"move","x":0.5,"y":0.5}` {
		t.Fatalf("onaydan sonra giriş gitmedi: %v", notifies)
	}
}

// Gizli gösterge izni yoksa yönetici olarak bağlanma reddedilir; yardımcı hiç başlatılmaz.
func TestHiddenIndicatorNotAllowed(t *testing.T) {
	r := newManagerRig(t)
	r.m.d.AllowHiddenIndicator = func() bool { return false }
	if _, err := r.m.Start(context.Background(), &fakeOwner{}, 0, capture.Low, true); !errors.Is(err, ErrIndicatorNotAllowed) {
		t.Fatalf("err = %v", err)
	}
	r.l.mu.Lock()
	n := len(r.l.procs)
	r.l.mu.Unlock()
	if n != 0 {
		t.Fatal("yardımcı başlatıldı")
	}
}

func hiddenRig(t *testing.T) *erig {
	t.Helper()
	r := &erig{mrig: newManagerRig(t), v: &fakeVerifier{good: secret}, clock: &fakeClock{t: time.Unix(1_800_000_000, 0)}, method: "password", logs: &bytes.Buffer{}, owner: &fakeOwner{}}
	r.m.d.Verifier = r.v
	r.m.d.ConsoleUser = func(uint32) (string, error) { return `PC\ismail`, nil }
	r.m.d.Now = r.clock.now
	r.m.d.ElevationMethod = func() string { return r.method }
	r.m.d.Log = slog.New(slog.NewTextHandler(r.logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	r.m.d.AllowHiddenIndicator = func() bool { return true }
	if _, err := r.m.Start(context.Background(), r.owner, 0, capture.Low, true); err != nil {
		t.Fatal(err)
	}
	return r
}

func lastIndicator(u *fakeUserHelper) string {
	calls := u.snapshot()
	for i := len(calls) - 1; i >= 0; i-- {
		if strings.HasPrefix(calls[i], "screen.indicator") {
			return calls[i]
		}
	}
	return ""
}

// Yönetici bağlantısı: gösterge önce açılır, hemen onay istenir; onaydan sonra gösterge kapanır
// ve göstergesiz yayın günlüğe yazılır.
func TestHiddenIndicatorTurnsOffAfterApproval(t *testing.T) {
	r := hiddenRig(t)
	waitEvent(t, r.owner, `screen.elevationRequired {"method":"password","reason":"admin_session"}`)
	if !strings.Contains(lastIndicator(r.user), `"active":true`) {
		t.Fatalf("gösterge onaydan önce açık olmalı: %v", r.user.snapshot())
	}
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatal(err)
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":false`) {
		t.Fatalf("gösterge kapanmadı: %v", r.user.snapshot())
	}
	if !r.m.Active() {
		t.Fatal("yayın durmamalı")
	}
	if !strings.Contains(r.logs.String(), "göstergesiz") {
		t.Fatalf("günlükte yok: %s", r.logs.String())
	}
}

func TestHiddenIndicatorStaysOnWhenNotApproved(t *testing.T) {
	r := hiddenRig(t)
	if err := r.m.Elevate(context.Background(), r.owner, pw("yanlış")); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("gösterge kapandı: %v", r.user.snapshot())
	}
}

// Normal bağlantıda onay göstergeyi kapatmaz.
func TestNormalSessionApprovalKeepsIndicator(t *testing.T) {
	r := newElevRig(t, "password")
	if err := r.m.Elevate(context.Background(), r.owner, pw(secret)); err != nil {
		t.Fatal(err)
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("gösterge kapandı: %v", r.user.snapshot())
	}
}
