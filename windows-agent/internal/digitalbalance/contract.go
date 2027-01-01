// Package digitalbalance, ayrı kurulan Dijital denge motoruyla konuşan köprüdür (ADR-0099). Motorun
// iç kodunu kullanmaz; aradaki tek bağ protocol/digitalbalance'taki sözleşmedir. Süreler, kurallar
// ve ekran motorundur; eşleşme, yetki, parola ve denetim günlüğü buradadır.
package digitalbalance

import (
	"encoding/json"
	"errors"
)

const (
	// Version, köprünün konuştuğu sözleşme sürümüdür; MinVersion desteklediği en eskisi.
	Version    = 1
	MinVersion = 1

	maxMessage = 64 << 20 // taşınan eski veritabanı da tek mesajdır
)

const (
	methodHello    = "balance.hello"
	methodImport   = "balance.import"
	methodHost     = "balance.host"
	methodAccounts = "balance.accounts"
	methodDescribe = "balance.describe"
	methodGet      = "balance.get"
	methodVerify   = "balance.verify" // motorun isteği
	methodSync     = "balance.sync"

	featureSync = "sync" // hello.features

	// MethodPause ve MethodGive kanıtlı hızlı işlemlerdir (From.Proof).
	MethodPause = "balance.pause"
	MethodGive  = "balance.give"

	eventChanged = "balance.changed"
	eventLog     = "balance.event"
)

// Motorun bağlantı durumu.
const (
	StateAbsent  = "absent"  // kurulu değil
	StateStopped = "stopped" // kurulu, çalışmıyor
	StateUpdate  = "update"  // sözleşme sürümleri uyuşmuyor
	StateReady   = "ready"
)

var (
	// ErrNoEngine: motora ulaşılamıyor.
	ErrNoEngine = errors.New("digitalbalance: motor çalışmıyor")
	// ErrUpdate: sözleşme sürümleri uyuşmuyor.
	ErrUpdate = errors.New("digitalbalance: sürümler uyuşmuyor")
)

// From isteği yapandır.
type From struct {
	Local  bool `json:"local,omitempty"` // bilgisayarın başındaki uygulama
	Admin  bool `json:"admin,omitempty"` // Yönetici Modu açık
	Proof  bool `json:"proof,omitempty"` // bu işlem için parola ya da imza doğrulandı
	Bridge bool `json:"bridge,omitempty"`
}

// Error motorun hatasıdır; kodlar bu protokolünkilerle aynıdır.
type Error struct {
	Code    string         `json:"code"`
	Message string         `json:"message"`
	Data    map[string]any `json:"data,omitempty"`
}

func (e *Error) Error() string { return "digitalbalance: " + e.Code + ": " + e.Message }

type message struct {
	V      int             `json:"v"`
	ID     int64           `json:"id,omitempty"`
	Method string          `json:"method,omitempty"`
	From   *From           `json:"from,omitempty"`
	Params json.RawMessage `json:"params,omitempty"`
	Result json.RawMessage `json:"result,omitempty"`
	Error  *Error          `json:"error,omitempty"`
	Event  string          `json:"event,omitempty"`
	Data   json.RawMessage `json:"data,omitempty"`
}

// Host uzaktan kontrolün motora bildirdiği durumudur.
type Host struct {
	ParentSet bool     `json:"parentSet"`
	Opener    string   `json:"opener"`
	Revision  int64    `json:"revision"`
	Language  string   `json:"language"`
	Programs  []string `json:"programs"`
}

// Account yetki kararı için bilinmesi gereken hesaptır.
type Account struct {
	SID     string `json:"sid"`
	Name    string `json:"name"`
	Admin   bool   `json:"admin,omitempty"`
	Kid     bool   `json:"kid,omitempty"`
	Limited bool   `json:"limited,omitempty"` // sınırı ya da çocuk profili var
	Shared  bool   `json:"shared,omitempty"`
	Current bool   `json:"current,omitempty"` // ekranda ya da süresi işliyor
	// Child ortak hesapta kimin kullandığıdır (balance.get): always, off ya da on.
	Child string `json:"child,omitempty"`
}

// Use, bir hesabın bir bilgisayarda bir günde geçen süresidir. Peer ve Name öbür bilgisayardır.
type Use struct {
	SID          string `json:"sid"`
	Peer         string `json:"peer,omitempty"`
	Name         string `json:"name,omitempty"`
	Day          string `json:"day"`
	UsedSeconds  int    `json:"usedSeconds"`
	ExtraSeconds int    `json:"extraSeconds,omitempty"`
}

// Accounts hesaplar ve sınır konup konmadığıdır.
type Accounts struct {
	List []Account `json:"accounts"`
	Any  bool      `json:"any"`
	// ShutdownLock: karartılmış ekranda kapatmak parola ister (motor 1.9).
	ShutdownLock bool `json:"shutdownLock,omitempty"`
}

// Olay türleri (Event.Kind).
const (
	EventReached     = "reached"
	EventAsk         = "ask"
	EventAskDone     = "askDone"
	EventUnlock      = "unlock"
	EventPower       = "power" // karartılmış ekrandan parolayla kapatıldı; Action: shutdown, switch
	EventChildOn     = "childOn"
	EventBadPassword = "badPassword"
	EventShadeClosed = "shadeClosed"
	EventOff         = "off"
	EventNewAccount  = "newAccount"
	EventClock       = "clock"
)

// Event günlüğe yazılacak ve telefonlara bildirilecek olaydır.
type Event struct {
	Kind    string `json:"kind"`
	Account string `json:"account"`
	Kid     string `json:"kid"`
	App     string `json:"app"`
	Action  string `json:"action"`
	JumpMs  int64  `json:"jumpMs"`
	Ask     int64  `json:"ask"`
	Hours   bool   `json:"hours"`
	OffMs   int64  `json:"offMs"`
	NewApp  bool   `json:"newApp"`
	Task    string `json:"task"`
	Again   bool   `json:"again"`
}
