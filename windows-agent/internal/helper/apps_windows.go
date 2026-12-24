//go:build windows

package helper

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/apps"
	"remotecontrol/windows-agent/internal/shellcom"
	"remotecontrol/windows-agent/internal/winlist"
)

// maxCachedIcons, bellekte tutulan simge sayısıdır; dolunca baştan başlanır.
const maxCachedIcons = 500

// maxCachedFiles, sürüm bilgisi saklanan .exe sayısıdır.
const maxCachedFiles = 500

// listWait, süren pencere listesinin beklendiği süredir.
const listWait = 2 * time.Second

var errListBusy = errors.New("önceki pencere listesi sürüyor")

// WindowsApps, [AppOps]'un oturumdaki uygulamasıdır.
type WindowsApps struct {
	catalog *apps.Catalog
	windows *winlist.Manager

	// iconSlot aynı anda tek simge okunmasını sağlar; takılan bir dosya yenilerini biriktirmez.
	iconSlot chan struct{}
	// listSlot: takılan bir pencere listesi yenilerini biriktirmez.
	listSlot chan struct{}
	mu       sync.Mutex
	icons    map[string][]byte // nil değer: simge yok
	files    map[string]winlist.FileInfo
}

func NewWindowsApps(log *slog.Logger) *WindowsApps {
	c := apps.NewCatalog(log, apps.Sources()...)
	return &WindowsApps{
		catalog: c, iconSlot: make(chan struct{}, 1), listSlot: make(chan struct{}, 1), icons: map[string][]byte{},
		files: map[string]winlist.FileInfo{},
		windows: winlist.NewManager(func(aumid, exe string) (string, string, bool) {
			a, ok := c.ForWindow(aumid, exe)
			return a.ID, a.Name, ok
		}),
	}
}

func (w *WindowsApps) Apps(refresh bool) ([]apps.App, bool) {
	if refresh {
		w.mu.Lock()
		clear(w.icons)
		w.mu.Unlock()
	}
	return w.catalog.List(refresh)
}

func (w *WindowsApps) Icon(ctx context.Context, id string) ([]byte, error) {
	w.mu.Lock()
	b, ok := w.icons[id]
	w.mu.Unlock()
	if ok {
		return b, nil
	}
	a, ok := w.catalog.Get(id)
	if !ok && !w.catalog.Scanned() {
		return nil, ErrAppsNotReady
	}
	if !ok {
		return nil, ErrAppUnknown
	}
	select {
	case w.iconSlot <- struct{}{}:
	case <-ctx.Done():
		return nil, ctx.Err()
	}
	done := make(chan []byte, 1)
	go func() {
		defer func() { <-w.iconSlot }()
		var png []byte
		shellcom.RunSTA(func() { png, _ = apps.Icon(a) })
		w.mu.Lock()
		if len(w.icons) >= maxCachedIcons {
			clear(w.icons)
		}
		w.icons[id] = png
		w.mu.Unlock()
		done <- png
	}()
	select {
	case png := <-done:
		return png, nil
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (w *WindowsApps) Launch(id string) error {
	a, ok := w.catalog.Get(id)
	if ok {
		return apps.Open(a)
	}
	if !w.catalog.Scanned() {
		w.catalog.List(false)
		return ErrAppsNotReady
	}
	return ErrAppUnknown
}

func (w *WindowsApps) Windows() ([]winlist.Window, error) {
	w.catalog.List(false) // simge eşlemesi için; beklenmez
	select {
	case w.listSlot <- struct{}{}:
	case <-time.After(listWait):
		return nil, errListBusy
	}
	defer func() { <-w.listSlot }()
	return w.windows.List()
}

// fileInfo dosyayı bir kez okur.
func (w *WindowsApps) fileInfo(exe string) winlist.FileInfo {
	key := strings.ToLower(exe)
	w.mu.Lock()
	f, ok := w.files[key]
	w.mu.Unlock()
	if ok {
		return f
	}
	f = winlist.ReadFileInfo(exe)
	w.mu.Lock()
	if len(w.files) >= maxCachedFiles {
		clear(w.files)
	}
	w.files[key] = f
	w.mu.Unlock()
	return f
}

// Front öndeki uygulamadır; masaüstündeyse ok false.
func (w *WindowsApps) Front() (FrontApp, bool) {
	if !w.catalog.Scanned() {
		w.catalog.List(false)
	}
	if shadeInFront() {
		return FrontApp{Shade: true}, true
	}
	f, ok := winlist.Foreground()
	if !ok {
		return FrontApp{}, false
	}
	a, ok := frontApp(f, w.catalog.Match, w.fileInfo)
	a.System = ownFile(f.Exe)
	return a, ok
}

// Resolve listedeki kimliği süre sınırı kimliğine çevirir.
func (w *WindowsApps) Resolve(id string) (FrontApp, error) {
	a, ok := w.catalog.Get(id)
	if ok {
		return listedApp(a, w.fileInfo), nil
	}
	if !w.catalog.Scanned() {
		w.catalog.List(false)
		return FrontApp{}, ErrAppsNotReady
	}
	return FrontApp{}, ErrAppUnknown
}

// Installed listedeki bütün uygulamaların süre sınırı kimlikleridir.
func (w *WindowsApps) Installed() ([]FrontApp, error) {
	list, _ := w.catalog.List(false)
	if !w.catalog.Scanned() {
		return nil, ErrAppsNotReady
	}
	out := make([]FrontApp, 0, len(list))
	for _, a := range list {
		out = append(out, listedApp(a, w.fileInfo))
	}
	return out, nil
}

func (w *WindowsApps) ActivateWindow(id string) error { return w.windows.Activate(id) }
func (w *WindowsApps) CloseWindow(id string) error    { return w.windows.Close(id) }

// ownFile: dosya Windows'un ya da bu programın kendisinin.
func ownFile(exe string) bool {
	win, err := windows.GetSystemWindowsDirectory()
	if err != nil {
		return false
	}
	self, err := os.Executable()
	if err != nil {
		return false
	}
	return systemFile(exe, win, filepath.Dir(self))
}
