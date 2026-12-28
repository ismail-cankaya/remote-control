package agent

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/db"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/parent"
)

// oldDB 6.4.3'ten kalan veritabanıdır.
func oldDB(t *testing.T) (string, *db.DB) { t.Helper(); return oldVersionDB(t, "6.4.3") }

func oldVersionDB(t *testing.T, version string) (string, *db.DB) {
	t.Helper()
	dir := t.TempDir()
	d, err := db.Open(filepath.Join(dir, "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	raw, err := os.ReadFile("testdata/balance-" + version + ".sql")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := d.Exec(string(raw)); err != nil {
		t.Fatal(err)
	}
	return dir, d
}

func openLimits(t *testing.T, dir string, d *db.DB, addr string) *limits {
	t.Helper()
	az, err := authz.NewManager(authz.Options{DB: d})
	if err != nil {
		t.Fatal(err)
	}
	l := &limits{}
	hooks := balanceHooks{event: func(digitalbalance.Event) {}, changed: func() {}, state: func() {}}
	opt := Options{DataDir: dir, FakeElevation: true, BalanceAddr: addr}
	if err := l.open(opt, d, az, func() bool { return true }, hooks, slog.New(slog.DiscardHandler)); err != nil {
		t.Fatal(err)
	}
	return l
}

func runBridge(t *testing.T, b *digitalbalance.Bridge) (stop func()) {
	t.Helper()
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { defer close(done); b.Run(ctx) }()
	stop = func() { cancel(); <-done }
	for end := time.Now().Add(10 * time.Second); b.Info().State != digitalbalance.StateReady; time.Sleep(10 * time.Millisecond) {
		if time.Now().After(end) {
			stop()
			t.Fatalf("motor hazır olmadı: %+v", b.Info())
		}
	}
	return stop
}

func startEngine(t *testing.T, data string) string {
	t.Helper()
	exe := os.Getenv("DIGITAL_BALANCE_ENGINE")
	if exe == "" {
		t.Skip("DIGITAL_BALANCE_ENGINE verilmedi")
	}
	cmd := exec.Command(exe, "--data", data)
	in, err := cmd.StdinPipe()
	if err != nil {
		t.Fatal(err)
	}
	out, err := cmd.StdoutPipe()
	if err != nil {
		t.Fatal(err)
	}
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { in.Close(); _ = cmd.Wait() })
	addr, err := bufio.NewReader(out).ReadString('\n')
	if err != nil {
		t.Fatal(err)
	}
	return strings.TrimSpace(addr)
}

// Güncellemeden sonra, eklenti kurulmadan: parola ve Yönetici Modu'nun koruması sürer.
func TestOldBalanceBeforePlugin(t *testing.T) {
	dir, d := oldDB(t)
	l := openLimits(t, dir, d, "")
	if !l.parentSet() || l.checkParent("anne-parolası") != nil || l.checkParent("baska") == nil {
		t.Error("ebeveyn parolası kayboldu")
	}
	if key, err := l.parent.QuickKey("c:telefon"); err != nil || len(key) == 0 {
		t.Error("telefonun onay anahtarı kayboldu", err)
	}
	if !l.balance.AnyLimits() || !l.balance.Limited(fakeKid) || !l.balance.Shared(fakeAdmin) || l.allowed(fakeKid) {
		t.Errorf("koruma kalktı: %+v", l.balance.Accounts())
	}
	var version int
	if err := d.QueryRow(`SELECT version FROM schema_versions WHERE module = 'balance'`).Scan(&version); err != nil || version != 17 {
		t.Errorf("6.4.3 bu veritabanını açamaz: şema %d %v", version, err)
	}
}

// Eklenti kurulunca süreler, kurallar ve profiller motora geçer; ikinci kurulumda eski sınırlar dönmez.
func TestBalanceMovesToEngine(t *testing.T) {
	data := t.TempDir()
	addr := startEngine(t, data)
	dir, d := oldDB(t)
	before, err := parent.Export(d)
	if err != nil {
		t.Fatal(err)
	}
	l := openLimits(t, dir, d, addr)
	stop := runBridge(t, l.balance)
	defer func() { stop() }()
	raw, err := l.balance.Call(t.Context(), "balance.get", digitalbalance.From{Admin: true}, nil)
	if err != nil {
		t.Fatal(err)
	}
	if out := os.Getenv("BALANCE_STATE_OUT"); out != "" { // elle karşılaştırma için
		state := map[string]json.RawMessage{"get": raw}
		for i := range 2 {
			w, err := l.balance.Call(t.Context(), "balance.week", digitalbalance.From{Admin: true}, json.RawMessage(fmt.Sprintf(`{"sid":%q,"back":%d}`, fakeKid, i)))
			if err != nil {
				t.Fatal(err)
			}
			state[fmt.Sprintf("week%d", i)] = w
		}
		b, _ := json.Marshal(state)
		if err := os.WriteFile(out, b, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	for _, want := range []string{"Ayşe Çağla", `"age":"8-12"`, `"minutes":90`, `"dayMinutes":[60,60,60,60,60,120,0]`, `"offDays":[7]`, `"category":"game"`,
		"Kitap oku", `"from":"17:00"`, `"every":45`, `"mode":"approve"`, `"rule":"block"`, `"first":"2027-01-22"`, `"shared":true`, "start:ders"} {
		if !strings.Contains(string(raw), want) {
			t.Errorf("%s taşınmadı", want)
		}
	}
	if moved, err := parent.Moved(d); !moved || err != nil {
		t.Error("taşındığı yazılmadı", err)
	}
	if after, err := parent.Export(d); err != nil || !reflect.DeepEqual(before, after) {
		t.Error("eski kopya değişti", err)
	}
	if !l.parentSet() || !l.balance.AnyLimits() || !l.balance.Limited(fakeKid) || !l.balance.Shared(fakeAdmin) {
		t.Errorf("koruma: %+v", l.balance.Accounts())
	}

	// Aynı motora yeniden bağlanınca bir şey değişmez.
	if _, err := l.balance.Call(t.Context(), "balance.kidSave", digitalbalance.From{Admin: true}, json.RawMessage(`{"name":"Yeni Çocuk"}`)); err != nil {
		t.Fatal(err)
	}
	stop()
	l = openLimits(t, dir, d, addr)
	if !l.balance.Limited(fakeKid) { // motor yanıt vermeden de bilinir
		t.Error("son bilinen sınırlar okunmadı")
	}
	stop = runBridge(t, l.balance)
	if raw, err = l.balance.Call(t.Context(), "balance.get", digitalbalance.From{Admin: true}, nil); err != nil || strings.Count(string(raw), "Ayşe Çağla") != 1 || !strings.Contains(string(raw), "Yeni Çocuk") {
		t.Errorf("yeniden bağlanınca: %v %s", err, raw)
	}
	stop()

	// Eklenti kaldırılıp yeniden kuruldu: boş başlar.
	l = openLimits(t, dir, d, startEngine(t, t.TempDir()))
	stop = runBridge(t, l.balance)
	if raw, err = l.balance.Call(t.Context(), "balance.get", digitalbalance.From{Admin: true}, nil); err != nil || strings.Contains(string(raw), "Ayşe") || l.balance.AnyLimits() {
		t.Errorf("eski sınırlar geri geldi: %v %s", err, raw)
	}
	if !l.parentSet() {
		t.Error("ebeveyn parolası eklentiyle birlikte gitti")
	}
}

// Taşıma yarıda kalırsa "taşındı" yazılmaz ve yeniden denenir.
func TestBalanceMoveFails(t *testing.T) {
	addr := startEngine(t, t.TempDir())
	dir, d := oldDB(t)
	if _, err := d.Exec(`UPDATE balance_rules SET minutes = 1.5 WHERE id = 1`); err != nil {
		t.Fatal(err)
	}
	l := openLimits(t, dir, d, addr)
	ctx, cancel := context.WithTimeout(t.Context(), 1500*time.Millisecond)
	defer cancel()
	l.balance.Run(ctx)
	if moved, err := parent.Moved(d); moved || err != nil {
		t.Fatal("bozuk veri taşındı sayıldı", err)
	}
	if _, err := l.balance.Call(t.Context(), "balance.get", digitalbalance.From{Admin: true}, nil); !errors.Is(err, digitalbalance.ErrNoEngine) {
		t.Errorf("motor eski veri olmadan çalıştı: %v", err)
	}
	if !l.balance.Limited(fakeKid) {
		t.Error("koruma kalktı")
	}
	if _, err := d.Exec(`UPDATE balance_rules SET minutes = 90 WHERE id = 1`); err != nil {
		t.Fatal(err)
	}
	runBridge(t, l.balance)()
	if moved, _ := parent.Moved(d); !moved {
		t.Error("yeniden denenmedi")
	}
}

// Aradaki sürümleri atlayıp 6.5.0'a geçen bilgisayar.
func TestBalanceMovesFromOlder(t *testing.T) {
	for version, want := range map[string][]string{
		"5.0": {`"minutes":60`, `"action":"lock"`},
		"5.5": {`"minutes":90`, `"action":"lock"`, `"from":"09:00"`, `"to":"21:00"`},
	} {
		t.Run(version, func(t *testing.T) {
			addr := startEngine(t, t.TempDir())
			dir, d := oldVersionDB(t, version)
			l := openLimits(t, dir, d, addr)
			if !l.balance.Limited(fakeKid) {
				t.Error("taşınmadan önce koruma yok")
			}
			defer runBridge(t, l.balance)()
			raw, err := l.balance.Call(t.Context(), "balance.get", digitalbalance.From{Admin: true}, nil)
			if err != nil {
				t.Fatal(err)
			}
			for _, w := range want {
				if !strings.Contains(string(raw), w) {
					t.Errorf("%s taşınmadı: %s", w, raw)
				}
			}
			if !l.balance.Limited(fakeKid) {
				t.Error("koruma kalktı")
			}
		})
	}
}
