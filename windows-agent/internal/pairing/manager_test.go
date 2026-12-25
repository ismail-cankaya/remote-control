package pairing

import (
	"bytes"
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"testing"
	"time"
)

type fakeClock struct{ t time.Time }

func (c *fakeClock) now() time.Time      { return c.t }
func (c *fakeClock) add(d time.Duration) { c.t = c.t.Add(d) }

var phone = Client{ID: "7f3c9a2e-0b1d-4c5e-9f8a-1a2b3c4d5e6f", Name: "Çağrı'nın Telefonu", Platform: "android"}

func newTest(t *testing.T) (*Manager, *fakeClock, Offer) {
	t.Helper()
	clk := &fakeClock{t: time.Date(2026, 12, 11, 10, 0, 0, 0, time.UTC)}
	m := NewManager([32]byte{1, 2, 3}, clk.now, rand.Reader)
	o, err := m.Start()
	if err != nil {
		t.Fatal(err)
	}
	if len(o.Code) != 6 || len(o.QRSecret) != 43 || !o.ExpiresAt.Equal(clk.t.Add(5*time.Minute)) {
		t.Fatalf("Offer = %+v", o)
	}
	return m, clk, o
}

func wrongCode(code string) string {
	if code == "000000" {
		return "000001"
	}
	return "000000"
}

func drain(m *Manager) []Event {
	var out []Event
	for {
		select {
		case e := <-m.Events():
			out = append(out, e)
		default:
			return out
		}
	}
}

func TestClaimWithQRSecret(t *testing.T) {
	m, _, o := newTest(t)
	if _, err := m.Claim(o.QRSecret, phone); err != nil {
		t.Fatal(err)
	}
}

func TestClaimRejectsCode(t *testing.T) {
	m, _, o := newTest(t)
	var w *WrongSecretError
	if _, err := m.Claim(o.Code, phone); !errors.As(err, &w) || w.Remaining != 4 {
		t.Fatalf("kod Claim'de geçmemeli: %v", err)
	}
}

func TestBeginRejectsQRSecret(t *testing.T) {
	m, _, o := newTest(t)
	var w *WrongSecretError
	if _, _, err := m.Begin(o.QRSecret, phone); !errors.As(err, &w) {
		t.Fatalf("QR sırrı Begin'de geçmemeli: %v", err)
	}
}

func TestFiveWrongAttemptsInvalidate(t *testing.T) {
	m, _, o := newTest(t)
	for want := 4; want >= 0; want-- {
		var w *WrongSecretError
		_, _, err := m.Begin(wrongCode(o.Code), phone)
		if !errors.As(err, &w) || w.Remaining != want {
			t.Fatalf("kalan %d bekleniyordu: %v", want, err)
		}
	}
	if _, _, err := m.Begin(o.Code, phone); !errors.Is(err, ErrTooManyAttempts) {
		t.Fatalf("6. deneme: %v, want ErrTooManyAttempts", err)
	}
	if _, err := m.Claim(o.QRSecret, phone); !errors.Is(err, ErrTooManyAttempts) {
		t.Fatalf("QR sırrı da geçersiz olmalı: %v", err)
	}
}

func TestExpiresAfterFiveMinutes(t *testing.T) {
	m, clk, o := newTest(t)
	clk.add(4*time.Minute + 59*time.Second)
	if _, _, err := m.Begin(wrongCode(o.Code), phone); errors.Is(err, ErrExpired) {
		t.Fatal("4:59'da süresi dolmamalı")
	}
	clk.add(time.Second)
	if _, err := m.Claim(o.QRSecret, phone); !errors.Is(err, ErrExpired) {
		t.Fatalf("5:00'da: %v, want ErrExpired", err)
	}
}

func TestSingleUse(t *testing.T) {
	m, _, o := newTest(t)
	if _, err := m.Claim(o.QRSecret, phone); err != nil {
		t.Fatal(err)
	}
	if _, err := m.Claim(o.QRSecret, phone); !errors.Is(err, ErrNoSession) {
		t.Fatalf("ikinci Claim: %v, want ErrNoSession", err)
	}
}

func TestNoSessionBeforeStart(t *testing.T) {
	m := NewManager([32]byte{}, time.Now, rand.Reader)
	if _, err := m.Claim("x", phone); !errors.Is(err, ErrNoSession) {
		t.Fatalf("%v", err)
	}
}

func TestStartReplacesPrevious(t *testing.T) {
	m, _, old := newTest(t)
	o2, err := m.Start()
	if err != nil {
		t.Fatal(err)
	}
	var w *WrongSecretError
	if _, err := m.Claim(old.QRSecret, phone); !errors.As(err, &w) && old.QRSecret != o2.QRSecret {
		t.Fatalf("eski sır geçmemeli: %v", err)
	}
	if _, err := m.Claim(o2.QRSecret, phone); err != nil {
		t.Fatalf("yeni sır: %v", err)
	}
}

func TestBeginWhileSASPendingIsBusy(t *testing.T) {
	m, _, o := newTest(t)
	if _, _, err := m.Begin(o.Code, phone); err != nil {
		t.Fatal(err)
	}
	if _, _, err := m.Begin(o.Code, phone); !errors.Is(err, ErrBusy) {
		t.Fatalf("ikinci Begin: %v, want ErrBusy", err)
	}
	if _, err := m.Claim(o.QRSecret, phone); !errors.Is(err, ErrBusy) {
		t.Fatalf("SAS sürerken Claim: %v, want ErrBusy", err)
	}
}

func TestRevealTwiceIsBadState(t *testing.T) {
	m, _, o := newTest(t)
	f, _, err := m.Begin(o.Code, phone)
	if err != nil {
		t.Fatal(err)
	}
	nc := make([]byte, 32)
	if _, _, err := f.Reveal(nc); err != nil {
		t.Fatal(err)
	}
	if _, _, err := f.Reveal(nc); !errors.Is(err, ErrBadState) {
		t.Fatalf("ikinci Reveal: %v, want ErrBadState", err)
	}
	if _, _, err := f.Reveal(nc[:5]); !errors.Is(err, ErrBadState) {
		t.Fatalf("kısa nonce: %v", err)
	}
}

func TestConfirmBeforeRevealIsBadState(t *testing.T) {
	m, _, o := newTest(t)
	f, _, _ := m.Begin(o.Code, phone)
	if _, err := f.Confirm(context.Background()); !errors.Is(err, ErrBadState) {
		t.Fatalf("%v, want ErrBadState", err)
	}
}

func TestSASFlowMatchesVector(t *testing.T) {
	var basic sasVector
	for _, v := range loadSASVectors(t) {
		if v.Description == "Temel SAS" {
			basic = v
		}
	}
	var fp [32]byte
	copy(fp[:], mustHex(t, basic.Fingerprint))
	clk := &fakeClock{t: time.Now()}
	m := NewManager(fp, clk.now, rand.Reader)
	o, _ := m.Start()
	m.rnd = bytes.NewReader(mustHex(t, basic.Na)) // Begin'in üreteceği Na = vektörün Na'sı
	f, commit, err := m.Begin(o.Code, Client{ID: basic.ClientID, Name: "x", Platform: "android"})
	if err != nil {
		t.Fatal(err)
	}
	if hex.EncodeToString(commit[:]) != basic.Commitment {
		t.Fatalf("commitment = %x", commit)
	}
	na, sas, err := f.Reveal(mustHex(t, basic.Nc))
	if err != nil {
		t.Fatal(err)
	}
	if hex.EncodeToString(na) != basic.Na || sas != basic.SAS {
		t.Fatalf("na/sas = %x/%s, want %s/%s", na, sas, basic.Na, basic.SAS)
	}
	evs := drain(m)
	if len(evs) != 1 || evs[0].Kind != EventSASPending || evs[0].SAS != basic.SAS || evs[0].Client.ID != basic.ClientID {
		t.Fatalf("olaylar = %+v", evs)
	}
}

func startSAS(t *testing.T) (*Manager, *Flow) {
	t.Helper()
	m, _, o := newTest(t)
	f, _, err := m.Begin(o.Code, phone)
	if err != nil {
		t.Fatal(err)
	}
	if _, _, err := f.Reveal(make([]byte, 32)); err != nil {
		t.Fatal(err)
	}
	return m, f
}

func TestApproveCompletes(t *testing.T) {
	m, f := startSAS(t)
	go func() {
		time.Sleep(20 * time.Millisecond)
		if err := m.Decide(true); err != nil {
			t.Error(err)
		}
	}()
	c, err := f.Confirm(context.Background())
	if err != nil || c.ID != phone.ID {
		t.Fatalf("Confirm = %+v %v", c, err)
	}
	evs := drain(m)
	if last := evs[len(evs)-1]; last.Kind != EventCompleted || last.Client.Name != phone.Name {
		t.Fatalf("son olay = %+v", last)
	}
	if _, _, err := m.Begin("123456", phone); !errors.Is(err, ErrNoSession) {
		t.Fatalf("oturum tüketilmeli: %v", err)
	}
}

func TestDecideBeforeConfirmIsKept(t *testing.T) {
	m, f := startSAS(t)
	if err := m.Decide(true); err != nil {
		t.Fatal(err)
	}
	if _, err := f.Confirm(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestRejectInvalidatesSession(t *testing.T) {
	m, f := startSAS(t)
	m.Decide(false)
	if _, err := f.Confirm(context.Background()); !errors.Is(err, ErrRejected) {
		t.Fatalf("%v, want ErrRejected", err)
	}
	evs := drain(m)
	if last := evs[len(evs)-1]; last.Kind != EventFailed || last.Reason != "rejected" {
		t.Fatalf("son olay = %+v", last)
	}
	if _, _, err := m.Begin("123456", phone); !errors.Is(err, ErrNoSession) {
		t.Fatalf("oturum bitmeli: %v", err)
	}
}

func TestConfirmContextTimeoutInvalidates(t *testing.T) {
	m, f := startSAS(t)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
	defer cancel()
	if _, err := f.Confirm(ctx); !errors.Is(err, ErrTimeout) {
		t.Fatalf("%v, want ErrTimeout", err)
	}
	evs := drain(m)
	if last := evs[len(evs)-1]; last.Reason != "timeout" {
		t.Fatalf("son olay = %+v", last)
	}
	if err := m.Decide(true); !errors.Is(err, ErrBadState) {
		t.Fatalf("zaman aşımından sonra Decide: %v", err)
	}
}

func TestAbortEndsSession(t *testing.T) {
	m, f := startSAS(t)
	f.Abort()
	if _, err := f.Confirm(context.Background()); err == nil {
		t.Fatal("iptal edilmiş akış onaylanmamalı")
	}
	if _, _, err := m.Begin("123456", phone); !errors.Is(err, ErrNoSession) {
		t.Fatalf("%v", err)
	}
}

func TestCancelWakesConfirm(t *testing.T) {
	m, f := startSAS(t)
	go func() { time.Sleep(20 * time.Millisecond); m.Cancel() }()
	if _, err := f.Confirm(context.Background()); !errors.Is(err, ErrNoSession) {
		t.Fatalf("%v, want ErrNoSession", err)
	}
	evs := drain(m)
	if last := evs[len(evs)-1]; last.Reason != "cancelled" {
		t.Fatalf("son olay = %+v", last)
	}
}

func TestStaleFlowCannotAffectNewSession(t *testing.T) {
	m, f := startSAS(t)
	o2, _ := m.Start() // eski akış geçersiz
	if _, err := f.Confirm(context.Background()); !errors.Is(err, ErrNoSession) {
		t.Fatalf("eski akış: %v", err)
	}
	f.Abort() // yeni oturumu etkilememeli
	if _, err := m.Claim(o2.QRSecret, phone); err != nil {
		t.Fatalf("yeni oturum etkilendi: %v", err)
	}
}
