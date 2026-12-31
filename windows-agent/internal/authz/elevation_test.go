package authz

import (
	"context"
	"errors"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/audit"
	"remotecontrol/windows-agent/internal/db"
)

const secret = "Gizli-Parola-123"

var phone = Subject{ID: "telefon", Name: "Telefon"}

type rig struct {
	*Manager
	t      *testing.T
	db     *db.DB
	mu     sync.Mutex
	clock  time.Time
	user   string
	method string
	idle   time.Duration
	events chan string
	ask    func(context.Context, string) error
	need   bool // yönetici hesabı gerekli
}

const adminUser = `PC\anne`

func (r *rig) VerifyAdmin(account, password string) (string, error) {
	if password != secret {
		return "", errors.New("yanlış: " + password)
	}
	if account != adminUser {
		return "", ErrNotAdmin
	}
	return "sid-anne", nil
}

func (r *rig) now() time.Time { r.mu.Lock(); defer r.mu.Unlock(); return r.clock }
func (r *rig) add(d time.Duration) {
	r.mu.Lock()
	r.clock = r.clock.Add(d)
	r.mu.Unlock()
}

func (r *rig) Verify(user, password string) error {
	if user != `PC\ismail` || password != secret {
		return errors.New("yanlış: " + password)
	}
	return nil
}

func (r *rig) open() {
	r.t.Helper()
	l, err := audit.Open(r.db, r.now)
	if err != nil {
		r.t.Fatal(err)
	}
	r.Manager, err = NewManager(Options{DB: r.db, Audit: l, Verifier: r, Now: r.now, Grace: 30 * time.Millisecond,
		Method: func() string { return r.method },
		Idle:   func() time.Duration { return r.idle },
		ConsoleUser: func() (string, error) {
			if r.user == "" {
				return "", ErrNoSession
			}
			return r.user, nil
		},
		Confirm:     func(ctx context.Context, v string) error { return r.ask(ctx, v) },
		NeedAccount: func(string) bool { return r.need },
		Admins:      r,
		Changed:     func(id string, st Status, reason string) { r.events <- id + " " + reason },
	})
	if err != nil {
		r.t.Fatal(err)
	}
}

func newRig(t *testing.T) *rig {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	r := &rig{t: t, db: d, clock: time.UnixMilli(1_800_000_000_000), user: `PC\ismail`, method: "password",
		idle: DefaultIdle, events: make(chan string, 50)}
	r.open()
	r.Connected(phone.ID)
	return r
}

func (r *rig) begin(password string) error {
	_, err := r.Begin(context.Background(), phone, &password, 0)
	return err
}

func (r *rig) event(want string) {
	r.t.Helper()
	select {
	case got := <-r.events:
		if got != want {
			r.t.Fatalf("olay %q, beklenen %q", got, want)
		}
	case <-time.After(5 * time.Second):
		r.t.Fatalf("olay gelmedi: %q", want)
	}
}

func (r *rig) log(action, result string) (n int) {
	r.t.Helper()
	if err := r.db.QueryRow(`SELECT count(*) FROM audit_log WHERE action = ? AND result = ?`, action, result).Scan(&n); err != nil {
		r.t.Fatal(err)
	}
	return n
}

func TestOnlyTouchExtendsIdle(t *testing.T) {
	r := newRig(t)
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	r.event("telefon begun")
	r.add(9 * time.Minute)
	if st := r.Status(phone.ID); !st.Active || st.Remaining != time.Minute {
		t.Fatalf("durum %+v", st)
	}
	if st := r.Touch(phone.ID); st.Remaining != 10*time.Minute {
		t.Fatalf("dokunuş uzatmadı: %+v", st)
	}
	for range 3 { // durum sormak ve yetkili istek süreyi uzatmaz
		r.add(3 * time.Minute)
		r.Status(phone.ID)
		if err := r.Require(context.Background(), phone, "x.y"); err != nil {
			t.Fatal(err)
		}
	}
	r.add(time.Minute)
	if err := r.Require(context.Background(), phone, "x.y"); !errors.Is(err, ErrAdminRequired) {
		t.Fatalf("süre dolduktan sonra: %v", err)
	}
	r.event("telefon idle")
	if r.log("x.y", "allowed") != 3 || r.log("x.y", "denied") != 1 {
		t.Fatal("günlük eksik")
	}
}

func TestIdleTimerFiresByItself(t *testing.T) {
	r := newRig(t)
	r.idle = time.Hour
	if _, err := r.Begin(context.Background(), phone, new(secret), 20*time.Millisecond); err != nil {
		t.Fatal(err)
	}
	r.event("telefon begun")
	r.add(time.Second)
	r.event("telefon idle")
}

func TestClientOnlyShortensIdle(t *testing.T) {
	r := newRig(t)
	st, err := r.Begin(context.Background(), phone, new(secret), time.Hour)
	if err != nil || st.Idle != 10*time.Minute {
		t.Fatalf("%+v %v", st, err)
	}
	if st, _ = r.Begin(context.Background(), phone, nil, 5*time.Minute); st.Idle != 5*time.Minute {
		t.Fatalf("%+v", st)
	}
}

func TestLockoutSurvivesRestartAndClockChange(t *testing.T) {
	r := newRig(t)
	for want := 4; want >= 0; want-- {
		var bp *BadPasswordError
		if err := r.begin("yanlış"); !errors.As(err, &bp) || bp.Remaining != want {
			t.Fatalf("err=%v want=%d", err, want)
		}
		if want == 2 {
			r.open() // hizmet yeniden başladı: sayaç sürer
			r.Connected(phone.ID)
		}
	}
	r.add(-24 * time.Hour) // saat geri alındı
	r.open()
	r.Connected(phone.ID)
	var lo *LockedOutError
	if err := r.begin(secret); !errors.As(err, &lo) || lo.RetryAfter != LockoutDuration {
		t.Fatalf("kilit: %v", err)
	}
	other := Subject{ID: "tablet", Name: "Tablet"}
	r.Connected(other.ID)
	if _, err := r.Begin(context.Background(), other, new(secret), 0); err != nil {
		t.Fatalf("kilit öteki cihaza geçti: %v", err)
	}
	r.add(LockoutDuration)
	if err := r.begin(secret); err != nil {
		t.Fatalf("kilit bitince: %v", err)
	}
}

func TestDisconnectGrace(t *testing.T) {
	r := newRig(t)
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	r.event("telefon begun")
	r.Disconnected(phone.ID)
	r.Connected(phone.ID) // hemen döndü
	time.Sleep(80 * time.Millisecond)
	if !r.Active(phone.ID) {
		t.Fatal("dönen cihazın yetkisi kapandı")
	}
	r.Disconnected(phone.ID)
	r.event("telefon disconnected")
	if err := r.begin(secret); !errors.Is(err, ErrDisconnected) {
		t.Fatalf("bağlı olmayan cihaz: %v", err)
	}
}

func TestLocalSessionEndsWithItsConnection(t *testing.T) {
	r := newRig(t)
	a, b := Subject{ID: "local:1", LockKey: "local", Local: true}, Subject{ID: "local:2", LockKey: "local", Local: true}
	r.Connected(a.ID)
	r.Connected(b.ID)
	if _, err := r.Begin(context.Background(), a, new(secret), 0); err != nil {
		t.Fatal(err)
	}
	if r.Active(b.ID) {
		t.Fatal("yetki öteki yerel bağlantıya geçti")
	}
	r.Disconnected(a.ID)
	if r.Active(a.ID) {
		t.Fatal("yetki bağlantıyla bitmeliydi")
	}
}

func TestEndLocalKeepsPhones(t *testing.T) {
	r := newRig(t)
	pc := Subject{ID: "local:1", LockKey: "local", Local: true}
	r.Connected(pc.ID)
	if _, err := r.Begin(context.Background(), pc, new(secret), 0); err != nil {
		t.Fatal(err)
	}
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	r.EndLocal()
	if r.Active(pc.ID) || !r.Active(phone.ID) {
		t.Fatal("yalnız bilgisayardaki yetki kapanmalı")
	}
}

func TestEndsWhenWindowsUserChanges(t *testing.T) {
	r := newRig(t)
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	r.SessionChanged() // yalnız kilitlendi
	if !r.Active(phone.ID) {
		t.Fatal("kilitlenince kapandı")
	}
	r.user = `PC\misafir`
	r.SessionChanged()
	if r.Active(phone.ID) {
		t.Fatal("kullanıcı değişti, yetki sürdü")
	}
}

func TestNothingWorksWithoutAudit(t *testing.T) {
	r := newRig(t)
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	if _, err := r.db.Exec(`DROP TABLE audit_log`); err != nil {
		t.Fatal(err)
	}
	if err := r.Require(context.Background(), phone, "x.y"); !errors.Is(err, ErrAuditUnavailable) {
		t.Fatalf("günlüksüz işlem: %v", err)
	}
	r.End(phone.ID)
	if err := r.begin(secret); !errors.Is(err, ErrAuditUnavailable) || r.Active(phone.ID) {
		t.Fatalf("günlüksüz Yönetici Modu: %v", err)
	}
	m, err := NewManager(Options{Verifier: r})
	if err != nil {
		t.Fatal(err)
	}
	m.Connected(phone.ID)
	if _, err := m.Begin(context.Background(), phone, new(secret), 0); !errors.Is(err, ErrAuditUnavailable) {
		t.Fatalf("veritabanısız: %v", err)
	}
}

func TestPromptBlocksInputAndSecondRequest(t *testing.T) {
	r := newRig(t)
	r.method = "prompt"
	entered, answer := make(chan struct{}), make(chan error)
	r.ask = func(context.Context, string) error { close(entered); return <-answer }
	done := make(chan error)
	go func() { _, err := r.Begin(context.Background(), phone, nil, 0); done <- err }()
	<-entered
	if !r.Prompting() {
		t.Fatal("soru açıkken Prompting olmalı")
	}
	if _, err := r.Begin(context.Background(), phone, nil, 0); !errors.Is(err, ErrBusy) {
		t.Fatalf("ikinci istek: %v", err)
	}
	r.Disconnected(phone.ID) // onaydan önce koptu
	answer <- nil
	if err := <-done; !errors.Is(err, ErrDisconnected) || r.Active(phone.ID) || r.Prompting() {
		t.Fatalf("kopan cihaza yetki verildi: %v", err)
	}
}

func TestPasswordIsNeverStored(t *testing.T) {
	r := newRig(t)
	err := r.begin(secret + "x")
	if err == nil || strings.Contains(err.Error(), secret) {
		t.Fatalf("hata: %v", err)
	}
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	var n int
	if err := r.db.QueryRow(`SELECT count(*) FROM audit_log WHERE instr(client_id || client_name || action || result || detail, ?)`, secret).Scan(&n); err != nil || n != 0 {
		t.Fatalf("parola günlükte: %d %v", n, err)
	}
	if r.log("elevation.begin", "denied") != 1 || r.log("elevation.begin", "allowed") != 1 {
		t.Fatal("denemeler günlükte değil")
	}
}

func TestPolicyRejectsDuplicateAndUnknown(t *testing.T) {
	p := Policy{}.Add(Paired, "a.b")
	if p["yok"] != Unlisted {
		t.Fatal("listede olmayan metot izinli")
	}
	defer func() {
		if recover() == nil {
			t.Fatal("yinelenen metot kabul edildi")
		}
	}()
	p.Add(Admin, "a.b")
}

func (r *rig) beginAs(account, password string) error {
	_, err := r.BeginAs(context.Background(), phone, account, &password, 0)
	return err
}

func TestLimitedAccount(t *testing.T) {
	r := newRig(t)
	r.need = true
	asked := false
	r.ask = func(context.Context, string) error { asked = true; return nil }
	if err := r.begin(secret); !errors.Is(err, ErrAccountRequired) {
		t.Fatalf("kendi parolası: %v", err)
	}
	r.method = "prompt"
	if _, err := r.Begin(context.Background(), phone, nil, 0); !errors.Is(err, ErrAccountRequired) || asked {
		t.Fatalf("onay sorusu: %v %v", err, asked)
	}
	if err := r.beginAs(`PC\ismail`, secret); !errors.Is(err, ErrNotAdmin) {
		t.Fatalf("yönetici olmayan hesap: %v", err)
	}
	var bp *BadPasswordError
	if err := r.beginAs(adminUser, "x"); !errors.As(err, &bp) || bp.Remaining != MaxPasswordAttempts-2 {
		t.Fatalf("yanlış parola: %v", err)
	}
	if r.Active(phone.ID) {
		t.Fatal("yetki açıldı")
	}
	r.user = "" // oturum açma ekranı
	if err := r.beginAs(adminUser, secret); err != nil || !r.Active(phone.ID) {
		t.Fatalf("yönetici hesabı: %v", err)
	}
	r.EndUnproven("")
	if !r.Active(phone.ID) {
		t.Fatal("yönetici hesabıyla açılan yetki kapandı")
	}
	r.End(phone.ID)
	for range MaxPasswordAttempts {
		_ = r.beginAs(adminUser, "x")
	}
	var lo *LockedOutError
	if err := r.beginAs(adminUser, secret); !errors.As(err, &lo) {
		t.Fatalf("kilit: %v", err)
	}
}

func TestNewLimitEndsOtherSessions(t *testing.T) {
	r := newRig(t)
	tablet := Subject{ID: "tablet", Name: "Tablet"}
	r.Connected(tablet.ID)
	if err := r.begin(secret); err != nil {
		t.Fatal(err)
	}
	if _, err := r.Begin(context.Background(), tablet, new(secret), 0); err != nil {
		t.Fatal(err)
	}
	r.EndUnproven(phone.ID)
	if !r.Active(tablet.ID) {
		t.Fatal("sınır yokken kapandı")
	}
	r.need = true
	r.EndUnproven(phone.ID)
	if r.Active(tablet.ID) || !r.Active(phone.ID) {
		t.Fatal("sınırı koyanınki sürmeli, öteki kapanmalı")
	}
}

func TestLimitDuringPrompt(t *testing.T) {
	r := newRig(t)
	r.method = "prompt"
	r.ask = func(context.Context, string) error { r.need = true; return nil }
	if _, err := r.Begin(context.Background(), phone, nil, 0); !errors.Is(err, ErrAccountRequired) || r.Active(phone.ID) {
		t.Fatalf("onay sürerken konan sınır: %v", err)
	}
}

func TestParentPassword(t *testing.T) {
	r := newRig(t)
	set := false
	r.o.ParentSet = func() bool { return set }
	r.o.Parent = func(p string) error {
		if p != "ebeveyn" {
			return errors.New("yanlış")
		}
		return nil
	}
	set = true
	var bp *BadPasswordError
	if err := r.begin("ebeveyn"); !errors.As(err, &bp) || r.ParentAccepted() {
		t.Fatalf("sınır yokken ebeveyn parolası geçti: %v", err)
	}
	r.need = true
	if !r.ParentAccepted() {
		t.Fatal("ebeveyn parolası kabul edilmeli")
	}
	if err := r.begin(secret); !errors.As(err, &bp) || bp.Remaining != MaxPasswordAttempts-2 {
		t.Fatalf("oturum parolası: %v", err)
	}
	if err := r.begin("ebeveyn"); err != nil || !r.Active(phone.ID) {
		t.Fatalf("ebeveyn parolası: %v", err)
	}
	r.EndUnproven("")
	if !r.Active(phone.ID) {
		t.Fatal("ebeveyn parolasıyla açılan yetki kapandı")
	}
	r.End(phone.ID)
	set = false
	if err := r.begin("ebeveyn"); !errors.Is(err, ErrAccountRequired) {
		t.Fatalf("ebeveyn parolası kalkınca: %v", err)
	}
}

func TestTryCountsAndLocks(t *testing.T) {
	r := newRig(t)
	bad := func() error { return errors.New("yanlış") }
	var bp *BadPasswordError
	for i := range MaxPasswordAttempts {
		if err := r.Try("ekran", bad); !errors.As(err, &bp) || bp.Remaining != MaxPasswordAttempts-1-i {
			t.Fatalf("deneme %d: %v", i, err)
		}
	}
	var lo *LockedOutError
	if err := r.Try("ekran", func() error { t.Fatal("kilitliyken denendi"); return nil }); !errors.As(err, &lo) {
		t.Fatalf("kilit: %v", err)
	}
	if err := r.begin(secret); err != nil {
		t.Fatalf("ekrandaki denemeler telefonu kilitledi: %v", err)
	}
	r.add(LockoutDuration)
	if err := r.Try("ekran", func() error { return ErrBlank }); !errors.Is(err, ErrBlank) {
		t.Fatalf("boş parola: %v", err)
	}
	if err := r.Try("ekran", func() error { return nil }); err != nil {
		t.Fatal(err)
	}
	if err := r.Try("ekran", bad); !errors.As(err, &bp) || bp.Remaining != MaxPasswordAttempts-1 {
		t.Fatalf("doğru parola sayacı sıfırlamalı: %v", err)
	}
}
