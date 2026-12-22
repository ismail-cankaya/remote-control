// Package winlist, oturumdaki açık pencereleri listeler, öne getirir ve kapatır (ADR-0037).
package winlist

import (
	"errors"
	"fmt"
	"path/filepath"
	"strconv"
	"strings"
	"unicode"
)

const (
	// Sınırlar (protocol/README.md §5.12).
	MaxWindows  = 200
	MaxTitleLen = 260
)

var (
	// ErrNotFound: pencere kapanmış ya da kimliği artık başka pencereye ait.
	ErrNotFound = errors.New("pencere yok")
	// ErrElevated: pencere yönetici olarak çalışıyor, Windows izin vermedi.
	ErrElevated = errors.New("yönetici penceresi")
	// ErrNotForeground: Windows pencereyi öne getirmedi.
	ErrNotForeground = errors.New("pencere öne gelmedi")
)

// Raw, Windows'tan okunan pencere bilgisidir.
type Raw struct {
	HWND       uintptr
	PID        uint32
	Start      uint64 // işlemin başlangıcı (FILETIME); okunamadıysa 0
	Title      string
	Class      string
	Visible    bool
	Cloaked    bool // başka sanal masaüstünde ya da askıya alınmış Store uygulaması
	Tool       bool // WS_EX_TOOLWINDOW
	AppWindow  bool // WS_EX_APPWINDOW
	NoActivate bool // WS_EX_NOACTIVATE
	Owned      bool
	Minimized  bool
	Active     bool
	AUMID      string
	Exe        string
}

// Window, kumandaya giden kayıttır.
type Window struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	App       string `json:"app"`
	AppID     string `json:"appId,omitempty"`
	Active    bool   `json:"active"`
	Minimized bool   `json:"minimized"`
}

var shellClasses = map[string]bool{
	// Başlat, Arama ve giriş paneli; Store uygulamaları ApplicationFrameWindow ile görünür.
	"Windows.UI.Core.CoreWindow": true,
	"Progman":                    true, "WorkerW": true, "Shell_TrayWnd": true, "Shell_SecondaryTrayWnd": true,
}

// OnTaskbar: pencere görev çubuğunda görünür mü? Kural Alt+Tab'ınkine yakındır.
func OnTaskbar(w Raw) bool {
	if !w.Visible || w.Cloaked || strings.TrimSpace(w.Title) == "" || shellClasses[w.Class] {
		return false
	}
	if w.AppWindow {
		return true
	}
	return !w.Tool && !w.Owned && !w.NoActivate
}

// id: tutamaç, işlem numarası ve işlem başlangıcı. Tutamaç yeniden kullanılsa da eski
// kimlik yeni pencereyi göstermez.
func (w Raw) id() string { return fmt.Sprintf("%x-%x-%x", w.HWND, w.PID, w.Start) }

func parseID(s string) (hwnd uintptr, pid uint32, start uint64, ok bool) {
	p := strings.Split(s, "-")
	if len(p) != 3 {
		return 0, 0, 0, false
	}
	h, e1 := strconv.ParseUint(p[0], 16, 64)
	i, e2 := strconv.ParseUint(p[1], 16, 32)
	st, e3 := strconv.ParseUint(p[2], 16, 64)
	if e1 != nil || e2 != nil || e3 != nil || h == 0 || i == 0 {
		return 0, 0, 0, false
	}
	return uintptr(h), uint32(i), st, true
}

// system, işletim sistemi çağrılarıdır; testlerde sahtesi kullanılır.
type system interface {
	// Windows üst düzey pencereleri Z sırasıyla (en üstteki başta) döner.
	Windows() ([]Raw, error)
	// Owner pencerenin işlemini döner; pencere yoksa ok false.
	Owner(hwnd uintptr) (pid uint32, start uint64, ok bool)
	Activate(hwnd uintptr) error
	Close(hwnd uintptr) error
	// Description, .exe'nin sürüm bilgisindeki program adıdır; yoksa "".
	Description(exe string) string
}

// AppLookup pencereyi yüklü uygulamayla eşler; bilinmiyorsa ok false.
type AppLookup func(aumid, exe string) (id, name string, ok bool)

// Manager pencere işlemlerini yapar.
type Manager struct {
	sys    system
	lookup AppLookup
}

// List görev çubuğundaki pencereleri, en son kullanılan başta döner.
func (m *Manager) List() ([]Window, error) {
	raw, err := m.sys.Windows()
	if err != nil {
		return nil, err
	}
	out := []Window{}
	for _, r := range raw {
		if !OnTaskbar(r) {
			continue
		}
		w := Window{ID: r.id(), Title: clean(r.Title), Active: r.Active, Minimized: r.Minimized}
		if id, name, ok := m.lookup(r.AUMID, r.Exe); ok {
			w.AppID, w.App = id, name
		} else {
			w.App = clean(m.appName(r))
		}
		if out = append(out, w); len(out) == MaxWindows {
			break
		}
	}
	return out, nil
}

func (m *Manager) appName(r Raw) string {
	if r.Exe == "" || strings.EqualFold(filepath.Base(r.Exe), "ApplicationFrameHost.exe") {
		return "" // Store uygulamasının çerçevesi; adı başlıkta zaten var
	}
	if d := strings.TrimSpace(m.sys.Description(r.Exe)); d != "" {
		return d
	}
	return strings.TrimSuffix(filepath.Base(r.Exe), filepath.Ext(r.Exe))
}

// find kimliği yeniden denetler.
func (m *Manager) find(id string) (uintptr, error) {
	hwnd, pid, start, ok := parseID(id)
	if !ok {
		return 0, ErrNotFound
	}
	p, s, ok := m.sys.Owner(hwnd)
	if !ok || p != pid || s != start {
		return 0, ErrNotFound
	}
	return hwnd, nil
}

// Activate pencereyi öne getirir; küçültülmüşse geri açar.
func (m *Manager) Activate(id string) error {
	h, err := m.find(id)
	if err != nil {
		return err
	}
	return m.sys.Activate(h)
}

// Close pencerenin çarpısına basmakla aynıdır; kapanması beklenmez.
func (m *Manager) Close(id string) error {
	h, err := m.find(id)
	if err != nil {
		return err
	}
	return m.sys.Close(h)
}

func clean(s string) string {
	s = strings.TrimSpace(strings.Map(func(r rune) rune {
		if unicode.IsControl(r) {
			return ' '
		}
		return r
	}, strings.ToValidUTF8(s, "")))
	if r := []rune(s); len(r) > MaxTitleLen {
		s = string(r[:MaxTitleLen])
	}
	return s
}
