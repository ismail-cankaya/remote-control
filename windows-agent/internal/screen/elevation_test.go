package screen

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"slices"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/screen/capture"
)

const secret = "Gizli-Parola-123"

type erig struct {
	*mrig
	logs  *bytes.Buffer
	owner *fakeOwner
}

// newElevRig sahibi yalnız doğru parolayı kabul eden bir yayın açar.
func newElevRig(t *testing.T, hide bool) *erig {
	t.Helper()
	r := &erig{mrig: newManagerRig(t), logs: &bytes.Buffer{}, owner: &fakeOwner{}}
	r.owner.elevate = func(_ context.Context, p *string) error {
		if p == nil || *p != secret {
			return &authz.BadPasswordError{Remaining: 4}
		}
		return nil
	}
	r.m.d.Log = slog.New(slog.NewTextHandler(r.logs, &slog.HandlerOptions{Level: slog.LevelDebug}))
	r.m.d.PromptTimeout = 200 * time.Millisecond
	r.m.d.AllowHiddenIndicator = func() bool { return true }
	r.start(t, hide)
	return r
}

func (r *erig) start(t *testing.T, hide bool) {
	t.Helper()
	if _, err := r.m.Start(context.Background(), r.owner, 0, capture.Low, hide); err != nil {
		t.Fatal(err)
	}
}

func (r *erig) sync(t *testing.T) {
	t.Helper()
	if err := r.m.SyncElevation(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func approvedCalls(p *fakeHelperProc, v string) int {
	calls, _, _ := p.snapshot()
	n := 0
	for _, c := range calls {
		if c == `screen.setApproved {"approved":`+v+`}` {
			n++
		}
	}
	return n
}

func TestElevateAppliesToStream(t *testing.T) {
	r := newElevRig(t, false)
	if err := r.m.Elevate(context.Background(), r.owner, new("yanlış")); !errors.As(err, new(*authz.BadPasswordError)) {
		t.Fatalf("err = %v", err)
	}
	if r.m.Approved() || approvedCalls(r.l.last(), "true") != 0 {
		t.Fatal("yanlış parola yayını onayladı")
	}
	if err := r.m.Elevate(context.Background(), r.owner, new(secret)); err != nil {
		t.Fatal(err)
	}
	if !r.m.Approved() || approvedCalls(r.l.last(), "true") != 1 {
		t.Fatal("yardımcıya setApproved gitmedi")
	}
	waitEvent(t, r.owner, "screen.elevated {}")
	if strings.Contains(r.logs.String(), secret) {
		t.Fatalf("günlükte parola var:\n%s", r.logs.String())
	}
	calls, _, _ := r.l.last().snapshot()
	if strings.Contains(strings.Join(calls, " "), secret) {
		t.Fatal("yardımcıya parola gitti")
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("normal yayında gösterge kapandı: %v", got)
	}
}

func TestElevateWithoutStream(t *testing.T) {
	r := newElevRig(t, false)
	if err := r.m.Elevate(context.Background(), &fakeOwner{}, new(secret)); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("başkasının yayını: %v", err)
	}
	_ = r.m.Stop(r.owner)
	if err := r.m.Elevate(context.Background(), r.owner, new(secret)); !errors.Is(err, ErrNotStreaming) {
		t.Fatalf("yayın yok: %v", err)
	}
}

// Yönetici Modu yayından önce açıldıysa parola penceresi araya girmez.
func TestStreamStartsApprovedWhenElevated(t *testing.T) {
	r := newElevRig(t, false)
	_ = r.m.Stop(r.owner)
	r.owner.set(true)
	r.start(t, true)
	waitEvent(t, r.owner, "screen.elevated {}")
	for _, e := range r.owner.snapshot() {
		if strings.HasPrefix(e, "screen.elevationRequired") {
			t.Fatalf("parola istendi: %s", e)
		}
	}
	r.sync(t)
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":false`) {
		t.Fatalf("gösterge: %v", got)
	}
}

// Süre dolunca yayın sürer; yönetici kontrolü kapanır, gösterge geri gelir, basılı tuş kalmaz.
func TestExpiryKeepsStreamAndRestoresIndicator(t *testing.T) {
	r := newElevRig(t, true)
	waitEvent(t, r.owner, `screen.elevationRequired {"method":"password","reason":"admin_session"}`)
	if err := r.m.Elevate(context.Background(), r.owner, new(secret)); err != nil {
		t.Fatal(err)
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":false`) {
		t.Fatalf("gösterge kapanmadı: %v", got)
	}
	if !strings.Contains(r.logs.String(), "göstergesiz") {
		t.Fatal("göstergesiz yayın günlükte yok")
	}
	r.owner.set(false)
	r.sync(t)
	if !r.m.Active() || r.m.Approved() || approvedCalls(r.l.last(), "false") != 1 {
		t.Fatal("yetki geri alınmadı ya da yayın durdu")
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("gösterge geri gelmedi: %v", got)
	}
	_, notifies, _ := r.l.last().snapshot()
	if !slices.Contains(notifies, `screen.input {"t":"releaseAll"}`) {
		t.Fatalf("tuşlar bırakılmadı: %v", notifies)
	}
}

func TestHiddenIndicatorStaysOnWhenNotApproved(t *testing.T) {
	r := newElevRig(t, true)
	if err := r.m.Elevate(context.Background(), r.owner, new("yanlış")); err == nil {
		t.Fatal("hata bekleniyordu")
	}
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("gösterge kapandı: %v", got)
	}
}

// Gizli gösterge izni yoksa yönetici olarak bağlanma reddedilir; yardımcı hiç başlatılmaz.
func TestHiddenIndicatorNotAllowed(t *testing.T) {
	r := newManagerRig(t)
	r.m.d.AllowHiddenIndicator = func() bool { return false }
	if _, err := r.m.Start(context.Background(), &fakeOwner{elevated: true}, 0, capture.Low, true); !errors.Is(err, ErrIndicatorNotAllowed) {
		t.Fatalf("err = %v", err)
	}
	r.l.mu.Lock()
	n := len(r.l.procs)
	r.l.mu.Unlock()
	if n != 0 {
		t.Fatal("yardımcı başlatıldı")
	}
}

func (u *fakeUserHelper) setConfirm(f func(ctx context.Context) (json.RawMessage, error)) {
	u.mu.Lock()
	u.confirm = f
	u.mu.Unlock()
}

func TestConfirmOnPCAnswers(t *testing.T) {
	r := newElevRig(t, false)
	for _, c := range []struct {
		answer string
		want   error
	}{
		{`{"approved":true}`, nil},
		{`{"approved":false,"reason":"rejected"}`, authz.ErrRejected},
		{`{"approved":false,"reason":"timeout"}`, authz.ErrPromptTimeout},
	} {
		r.user.setConfirm(func(context.Context) (json.RawMessage, error) { return json.RawMessage(c.answer), nil })
		if err := r.m.ConfirmOnPC(context.Background(), "Telefon"); !errors.Is(err, c.want) {
			t.Fatalf("%s: %v", c.answer, err)
		}
	}
	if !slices.Contains(r.user.snapshot(), `screen.confirm {"viewer":"Telefon"}`) {
		t.Fatalf("çağrılar = %v", r.user.snapshot())
	}
	// Yardımcı yanıt vermezse servis kendi süresiyle keser.
	r.user.setConfirm(func(ctx context.Context) (json.RawMessage, error) { <-ctx.Done(); return nil, ctx.Err() })
	if err := r.m.ConfirmOnPC(context.Background(), "Telefon"); !errors.Is(err, authz.ErrPromptTimeout) {
		t.Fatalf("zaman aşımı: %v", err)
	}
	r.m.d.UserHelper = func() UserHelper { return nil }
	if err := r.m.ConfirmOnPC(context.Background(), "Telefon"); !errors.Is(err, authz.ErrNoSession) {
		t.Fatalf("oturum yok: %v", err)
	}
}

// PC'de onay sorusu uzaktan izlenen masaüstünde açılır: soru beklerken giriş PC'ye gitmez
// (kumanda kendi isteğine "Evet" diyemez); basılı tuşlar soru açılmadan bırakılır.
func TestPromptBlocksRemoteInputWhilePending(t *testing.T) {
	r := newElevRig(t, false)
	asked, answer := make(chan struct{}), make(chan json.RawMessage)
	r.user.setConfirm(func(context.Context) (json.RawMessage, error) { close(asked); return <-answer, nil })
	done := make(chan error, 1)
	go func() { done <- r.m.ConfirmOnPC(context.Background(), "Başka kumanda") }()
	<-asked
	a, p := r.m.cur, r.l.last()
	r.m.onInput(a, []byte(`{"t":"button","b":"left","down":true}`))
	_, notifies, _ := p.snapshot()
	if want := []string{`screen.input {"t":"releaseAll"}`}; !slices.Equal(notifies, want) {
		t.Fatalf("soru beklerken giriş iletildi: %v", notifies)
	}
	if r.owner.touches != 0 {
		t.Fatal("düşen giriş süreyi uzattı")
	}
	answer <- json.RawMessage(`{"approved":true}`)
	if err := <-done; err != nil {
		t.Fatal(err)
	}
	r.m.onInput(a, []byte(`{"t":"move","x":0.5,"y":0.5}`))
	_, notifies, _ = p.snapshot()
	if notifies[len(notifies)-1] != `screen.input {"t":"move","x":0.5,"y":0.5}` || r.owner.touches != 1 {
		t.Fatalf("onaydan sonra giriş gitmedi: %v", notifies)
	}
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

// Yetki bildirimi yayını Elevate dönmeden uydursa da kumandaya tek olay gider.
func TestElevatedEventSentOnce(t *testing.T) {
	r := newElevRig(t, false)
	r.owner.elevate = func(context.Context, *string) error {
		r.owner.set(true)
		r.sync(t)
		return nil
	}
	if err := r.m.Elevate(context.Background(), r.owner, new(secret)); err != nil {
		t.Fatal(err)
	}
	n := 0
	for _, e := range r.owner.snapshot() {
		if e == "screen.elevated {}" {
			n++
		}
	}
	if n != 1 {
		t.Fatalf("screen.elevated %d kez gitti", n)
	}
}

// Görüşme sürerken göstergesiz yayın olmaz; bitince eski hâline döner.
func TestCallShowsHiddenIndicator(t *testing.T) {
	r := newElevRig(t, true)
	if err := r.m.Elevate(context.Background(), r.owner, new(secret)); err != nil {
		t.Fatal(err)
	}
	r.m.SetWatched(true)
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("görüşmede gösterge gizli: %v", got)
	}
	r.m.SetWatched(false)
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":false`) {
		t.Fatalf("gösterge eski hâline dönmedi: %v", got)
	}
	// Görüşme sürerken onaylanan yayın da gizlenmez.
	r.owner.set(false)
	r.sync(t)
	r.m.SetWatched(true)
	r.owner.set(true)
	r.sync(t)
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("görüşmede gösterge gizlendi: %v", got)
	}
	// Yetki görüşme sırasında biterse gösterge sonrasında da açık kalır.
	r.owner.set(false)
	r.sync(t)
	r.m.SetWatched(false)
	if got := lastIndicator(r.user); !strings.Contains(got, `"active":true`) {
		t.Fatalf("yetkisiz yayının göstergesi kapandı: %v", got)
	}
}

// Misafirin faresi ve klavyesi bilgisayara gitmez (ADR-0097).
func TestGuestInputIsDropped(t *testing.T) {
	r := newElevRig(t, false)
	r.owner.mu.Lock()
	r.owner.guest = true
	r.owner.mu.Unlock()
	r.m.onInput(r.m.cur, []byte(`{"t":"move","x":0.5,"y":0.5}`))
	if _, notifies, _ := r.l.last().snapshot(); len(notifies) != 0 {
		t.Fatalf("misafirin girişi iletildi: %v", notifies)
	}
}
