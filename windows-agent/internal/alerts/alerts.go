// Package alerts, bilgisayarın uyarılarını (dolan disk, azalan pil) kumandaya uzun
// yoklamayla verir: GET /alerts (protocol/README.md §13, ADR-0050).
package alerts

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"log/slog"
	"net/http"
	"slices"
	"strconv"
	"strings"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/sysinfo"
)

// Uyarı türleri.
const (
	KindDisk    = "disk"
	KindBattery = "battery"
	// KindRule: bir otomasyon çalıştı (ADR-0055).
	KindRule = "rule"
	// KindMessage: kumandanın okumadığı mesaj var (ADR-0066). Konuşma başına yalnız sonuncusu durur.
	KindMessage = "message"
	// KindClock: süre sınırı olan bilgisayarın saati beklenmedik değişti (ADR-0068).
	KindClock = "clock"
	// KindAsk: bilgisayardaki kişi ek süre istiyor (ADR-0068). Yanıtlanınca silinir.
	KindAsk = "ask"
	// KindParent: ebeveyn parolası sıfırlandı ya da karartma ekranı kapatıldı (ADR-0070).
	KindParent = "parent"
	// KindGuard: Güvenlik ağı durdu ya da uygulanamıyor (ADR-0085). Yalnız yöneticisine gider.
	KindGuard = "guard"
	// KindLock: ayar kilidi (ADR-0107). Yalnız yönetenlere gider.
	KindLock = "lock"
)

const (
	checkEvery = time.Minute
	// idleAfter süresince kimse yoklamazsa disk ve pile bakılmaz.
	idleAfter = 15 * time.Minute
	maxWait   = 4 * time.Minute
	keep      = 50
	keepFor   = 24 * time.Hour
	// diskFloor, büyük disklerde "az yer" sınırıdır; küçük disklerde sınır %10'dur.
	diskFloor = 10 << 30
)

// batteryLevels, pil boşalırken uyarı verilen yüzdelerdir.
var batteryLevels = []int{20, 10}

// Alert tek uyarıdır; kullanılmayan alanlar gönderilmez.
type Alert struct {
	ID      uint64    `json:"id"`
	Kind    string    `json:"kind"`
	At      time.Time `json:"at"`
	Mount   string    `json:"mount,omitempty"`
	Label   string    `json:"label,omitempty"`
	Free    uint64    `json:"freeBytes,omitempty"`
	Percent int       `json:"percent,omitempty"`
	Name    string    `json:"name,omitempty"`
	// ExitCode biten işlemin çıkış kodudur; 0 gönderilmez.
	ExitCode uint32 `json:"exitCode,omitempty"`

	// Account ek süre isteyen hesaptır; Name uygulama (boş: bilgisayarın tamamı), Request istek.
	Account string `json:"account,omitempty"`
	Request int64  `json:"request,omitempty"`

	// Forward: saat ileri alındı (KindClock).
	Forward bool `json:"forward,omitempty"`

	// What, KindParent'ta ne olduğudur: "reset", "closed", "off" (Minutes) ya da "account". KindAsk'ta
	// "app": Name için izin isteniyor; "task": Name görevi bitti. KindGuard'da ne olduğudur.
	What    string `json:"what,omitempty"`
	Minutes int    `json:"minutes,omitempty"`

	// Action çalışan otomasyonun eylemi, Failed yapılamadığıdır.
	Action string `json:"action,omitempty"`
	Failed bool   `json:"failed,omitempty"`

	// MessageID okunmamış en yeni mesaj, Count okunmamış sayısı, Text onun başıdır (sıkı modda boş).
	MessageID int64  `json:"messageId,omitempty"`
	Count     int    `json:"count,omitempty"`
	Text      string `json:"text,omitempty"`

	// client doluysa uyarı yalnız o kumandayadır.
	client string
}

// Options, bağımlılıklardır.
type Options struct {
	// Auth eşleştirme token'ını kumanda kimliğine çevirir.
	Auth    func(token string) (clientID string, ok bool)
	Disks   func() []sysinfo.Disk
	Battery func() *sysinfo.Battery
	// WaitExit işlem bitişini izler (process.WaitExit).
	WaitExit WaitFunc
	// HideText true dönerse mesajın metni verilmez (sıkı mod); nil olabilir.
	HideText func() bool
	Now      func() time.Time
	Log      *slog.Logger
}

// Hub uyarıları üretir, son bir günü bellekte tutar ve bekleyen kumandalara verir.
type Hub struct {
	o Options
	// epoch, ajanın her başlayışında değişir: numaralar baştan başladığını kumanda böyle anlar.
	epoch string
	poke  chan struct{}

	mu       sync.Mutex
	last     uint64
	list     []Alert
	changed  chan struct{} // yeni uyarıda kapanır ve yenilenir
	lastPoll time.Time
	waiting  map[string]*waiter
	lowDisks map[string]bool
	// batteryAt, pil boşalırken uyarısı verilen son düzeydir; 0: yok.
	batteryAt int
	jobs      map[jobKey]*waiter
	// messages kumanda → okunmamış mesaj uyarısı; okununca silinir, eskimez.
	messages map[string]Alert
	// asks istek → bekleyen ek süre isteği.
	asks map[int64]Alert
}

type waiter struct{ cancel context.CancelFunc }

// New uyarı merkezini kurar.
func New(o Options) *Hub {
	if o.Now == nil {
		o.Now = time.Now
	}
	b := make([]byte, 8)
	_, _ = rand.Read(b)
	return &Hub{
		o: o, epoch: hex.EncodeToString(b), poke: make(chan struct{}, 1), changed: make(chan struct{}),
		waiting: map[string]*waiter{}, lowDisks: map[string]bool{},
		jobs: map[jobKey]*waiter{}, messages: map[string]Alert{}, asks: map[int64]Alert{},
	}
}

// Run, ctx bitene dek dakikada bir denetler.
func (h *Hub) Run(ctx context.Context) {
	t := time.NewTicker(checkEvery)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
		case <-h.poke:
		}
		h.mu.Lock()
		idle := h.o.Now().Sub(h.lastPoll) > idleAfter
		h.mu.Unlock()
		if !idle {
			h.check()
		}
	}
}

func (h *Hub) check() {
	disks, bat := h.o.Disks(), h.o.Battery()
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, d := range disks {
		limit := min(d.TotalBytes/10, diskFloor)
		switch {
		case d.FreeBytes < limit && !h.lowDisks[d.Mount]:
			h.lowDisks[d.Mount] = true
			h.add(Alert{Kind: KindDisk, Mount: d.Mount, Label: d.Label, Free: d.FreeBytes})
		case d.FreeBytes > limit+limit/5: // sınırda gidip gelirken yinelenmesin
			delete(h.lowDisks, d.Mount)
		}
	}
	if bat == nil {
		return
	}
	if bat.Charging || bat.Percent > batteryLevels[0]+5 {
		h.batteryAt = 0
		return
	}
	for i := len(batteryLevels) - 1; i >= 0; i-- { // en düşük düzey önce
		l := batteryLevels[i]
		if bat.Percent <= l {
			if h.batteryAt == 0 || l < h.batteryAt {
				h.batteryAt = l
				h.add(Alert{Kind: KindBattery, Percent: bat.Percent})
			}
			return
		}
	}
}

// RuleRan çalışan otomasyonu bildirir.
func (h *Hub) RuleRan(action string, failed bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.add(Alert{Kind: KindRule, Action: action, Failed: failed})
}

// ClockChanged saatin beklenmedik değiştiğini bildirir.
func (h *Hub) ClockChanged(forward bool) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.add(Alert{Kind: KindClock, Forward: forward})
}

// ParentAlert ebeveynin bilmesi gereken olayı bildirir: "reset" parola sıfırlandı, "closed" account
// hesabında karartma ekranı kapatıldı, "off" servis minutes dakika kapalı kaldı, "account" sınırı
// olmayan yeni hesap (ADR-0075).
func (h *Hub) ParentAlert(what, account string, minutes int) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.add(Alert{Kind: KindParent, What: what, Account: account, Minutes: minutes})
}

// GuardAlert Güvenlik ağının yöneticilerine what'ı bildirir ("stopped", "removed" ya da motorun kendi
// uyarısı).
func (h *Hub) GuardAlert(clients []string, what string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, c := range clients {
		h.add(Alert{Kind: KindGuard, What: what, client: c})
	}
}

// SetAsk bekleyen ek süre isteğini bildirir; kapalı telefon açılınca da görür. what boşsa
// süre isteniyor; "app": name için izin, "task": name görevi bitti, onay bekliyor.
func (h *Hub) SetAsk(id int64, account, name, what string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	h.asks[id] = h.stamp(Alert{Kind: KindAsk, Request: id, Account: account, Name: name, What: what})
	h.wake()
}

// ClearAsk yanıtlanan ya da düşen isteği kaldırır.
func (h *Hub) ClearAsk(id int64) {
	h.mu.Lock()
	defer h.mu.Unlock()
	delete(h.asks, id)
}

// SetMessage kumandanın okumadığı en yeni mesajı uyarı yapar; öncekinin yerine geçer.
func (h *Hub) SetMessage(client string, messageID int64, count int, text string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	if h.messages[client].MessageID == messageID {
		return
	}
	h.messages[client] = h.stamp(Alert{Kind: KindMessage, MessageID: messageID, Count: count, Text: text})
	h.wake()
}

// ClearMessage mesajlar okununca uyarıyı kaldırır.
func (h *Hub) ClearMessage(client string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	delete(h.messages, client)
}

// add h.mu altında çağrılır.
// LockAlert kilidi yönetenlere what'ı bildirir: "ask" account hesabındaki kişi izin istiyor, "open"
// kilit bilgisayarda kaldırıldı.
func (h *Hub) LockAlert(clients []string, what, account string) {
	h.mu.Lock()
	defer h.mu.Unlock()
	for _, c := range clients {
		h.add(Alert{Kind: KindLock, What: what, Account: account, client: c})
	}
}

func (h *Hub) add(a Alert) {
	h.list = append(h.list, h.stamp(a))
	if len(h.list) > keep {
		h.list = slices.Delete(h.list, 0, len(h.list)-keep)
	}
	h.wake()
}

// stamp h.mu altında çağrılır.
func (h *Hub) stamp(a Alert) Alert {
	h.last++
	a.ID, a.At = h.last, h.o.Now().UTC().Truncate(time.Second)
	return a
}

// wake bekleyen istekleri uyandırır; h.mu altında çağrılır.
func (h *Hub) wake() {
	close(h.changed)
	h.changed = make(chan struct{})
}

// since h.mu altında çağrılır.
func (h *Hub) since(client string, after uint64, kinds []string) []Alert {
	out := []Alert{}
	for _, a := range h.list {
		if (a.client == "" || a.client == client) && a.ID > after && slices.Contains(kinds, a.Kind) && h.o.Now().Sub(a.At) < keepFor {
			out = append(out, a)
		}
	}
	if slices.Contains(kinds, KindAsk) {
		for _, a := range h.asks {
			if a.ID > after {
				out = append(out, a)
			}
		}
	}
	if a, ok := h.messages[client]; ok && a.ID > after && slices.Contains(kinds, KindMessage) {
		if h.o.HideText != nil && h.o.HideText() {
			a.Text = ""
		}
		out = append(out, a)
	}
	return out
}

func writeErr(w http.ResponseWriter, status int, code, msg string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]string{"code": code, "message": msg})
}

// ServeHTTP GET /alerts?epoch=&after=&kinds=disk,battery&wait=240
func (h *Hub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	tok, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	var client string
	if ok && tok != "" {
		client, ok = h.o.Auth(tok)
	}
	if !ok || tok == "" {
		writeErr(w, http.StatusUnauthorized, protocol.CodeUnauthorized, "Eşleşme gerekli")
		return
	}
	if r.Method != http.MethodGet {
		writeErr(w, http.StatusMethodNotAllowed, protocol.CodeInvalidParams, "Desteklenmeyen yöntem")
		return
	}
	q := r.URL.Query()
	after, _ := strconv.ParseUint(q.Get("after"), 10, 64)
	if q.Get("epoch") != h.epoch {
		after = 0
	}
	secs, err := strconv.Atoi(q.Get("wait"))
	if err != nil || secs < 0 {
		writeErr(w, http.StatusBadRequest, protocol.CodeInvalidParams, "Geçersiz wait")
		return
	}
	wait := min(time.Duration(min(secs, 3600))*time.Second, maxWait)
	kinds := strings.Split(q.Get("kinds"), ",")

	// Kumanda başına tek bekleyen: ağ değişince eskisi asılı kalmasın.
	ctx, cancel := context.WithTimeout(r.Context(), wait)
	defer cancel()
	h.mu.Lock()
	if old := h.waiting[client]; old != nil {
		old.cancel()
	}
	me := &waiter{cancel}
	h.waiting[client] = me
	first := h.o.Now().Sub(h.lastPoll) > idleAfter
	h.lastPoll = h.o.Now()
	h.mu.Unlock()
	defer func() {
		h.mu.Lock()
		defer h.mu.Unlock()
		if h.waiting[client] == me {
			delete(h.waiting, client)
		}
	}()
	if first {
		select {
		case h.poke <- struct{}{}:
		default:
		}
	}

	var out []Alert
	var last uint64
	for {
		h.mu.Lock()
		out, last = h.since(client, after, kinds), h.last
		ch := h.changed
		h.lastPoll = h.o.Now()
		h.mu.Unlock()
		if len(out) > 0 {
			break
		}
		select {
		case <-ch:
			continue
		case <-ctx.Done():
		}
		break
	}
	if r.Context().Err() != nil {
		return
	}
	// Beklerken eşleştirme kaldırılmış olabilir.
	if _, ok := h.o.Auth(tok); !ok {
		writeErr(w, http.StatusUnauthorized, protocol.CodeUnauthorized, "Eşleşme gerekli")
		return
	}
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]any{"epoch": h.epoch, "last": last, "alerts": out})
}
