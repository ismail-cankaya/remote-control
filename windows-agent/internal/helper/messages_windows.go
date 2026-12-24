//go:build windows

package helper

import (
	"errors"
	"log/slog"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sync"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
)

// Mesaj bildirimi: saat yanında kumanda başına bir simge ve onun uyarısı. Simge mesajlar
// okununca ya da sağ tıkla kalkar.

var (
	modShell32                   = windows.NewLazySystemDLL("shell32.dll")
	procShellNotifyIconW         = modShell32.NewProc("Shell_NotifyIconW")
	procExtractIconExW           = modShell32.NewProc("ExtractIconExW")
	procLoadIconW                = modUser32.NewProc("LoadIconW")
	procRegisterWindowMessageW   = modUser32.NewProc("RegisterWindowMessageW")
	procAllowSetForegroundWindow = modUser32.NewProc("AllowSetForegroundWindow")
)

const (
	nimAdd        = 0
	nimModify     = 1
	nimDelete     = 2
	nimSetVersion = 4

	nifMessage = 0x01
	nifIcon    = 0x02
	nifTip     = 0x04
	nifInfo    = 0x10
	nifShowTip = 0x80

	niifUser             = 0x04
	niifLargeIcon        = 0x20
	niifRespectQuietTime = 0x80
	notifyIconVersion4   = 4

	wmContextMenu       = 0x007B
	ninSelect           = 0x0400
	ninKeySelect        = 0x0401
	ninBalloonUserClick = 0x0405
	wmNoticeIcon        = 0x8001 // WM_APP + 1
	idiInformation      = 32516
)

type notifyIconData struct {
	size        uint32
	hwnd        uintptr
	id          uint32
	flags       uint32
	callback    uint32
	icon        uintptr
	tip         [128]uint16
	state       uint32
	stateMask   uint32
	info        [256]uint16
	version     uint32
	infoTitle   [64]uint16
	infoFlags   uint32
	guid        windows.GUID
	balloonIcon uintptr
}

// notice bir simgedir; client boşsa görüşme bildirimidir ve tıklanınca yalnız kalkar.
type notice struct {
	client string
	tip    string
}

// MessageNotifier, [MessageOps]'un Windows uygulamasıdır.
type MessageNotifier struct {
	log  *slog.Logger
	open func(clientID string) // tıklanınca; testte sahtesi

	mu          sync.Mutex
	hwnd        uintptr
	taskbar     uint32 // TaskbarCreated: Gezgin yeniden başladı
	small, big  uintptr
	nextID      uint32
	notices     map[uint32]notice
	windowError error
	started     bool
}

func NewMessageNotifier(log *slog.Logger) *MessageNotifier {
	n := &MessageNotifier{log: log, notices: map[uint32]notice{}}
	n.open = n.openChat
	return n
}

// desktopExe, kurulumun masaüstü uygulamasıdır.
func desktopExe() (string, error) {
	self, err := os.Executable()
	if err != nil {
		return "", err
	}
	return filepath.Join(filepath.Dir(self), "app", "rc_desktop.exe"), nil
}

// openChat uygulamayı konuşmayla açar; zaten açıksa ikinci süreç isteği ona iletip biter.
func (n *MessageNotifier) openChat(clientID string) {
	exe, err := desktopExe()
	if err != nil {
		n.log.Warn("masaüstü uygulaması bulunamadı", "err", err)
		return
	}
	cmd := exec.Command(exe, "--chat="+clientID)
	if err := cmd.Start(); err != nil {
		n.log.Warn("masaüstü uygulaması açılamadı", "err", err)
		return
	}
	procAllowSetForegroundWindow.Call(uintptr(cmd.Process.Pid))
	go func() { _ = cmd.Wait() }()
}

func (n *MessageNotifier) data(id uint32) notifyIconData {
	d := notifyIconData{hwnd: n.hwnd, id: id}
	d.size = uint32(unsafe.Sizeof(d))
	return d
}

func shellNotify(op uintptr, d *notifyIconData) bool {
	r, _, _ := procShellNotifyIconW.Call(op, uintptr(unsafe.Pointer(d)))
	return r != 0
}

// putText metni sığdığı kadar yazar; son birim 0 kalır, vekil çift bölünmez.
func putText(dst []uint16, s string) {
	u, err := windows.UTF16FromString(s)
	if err != nil { // içinde 0 var
		return
	}
	k := min(len(u)-1, len(dst)-1)
	if k < len(u)-1 && k > 0 && u[k-1]&0xFC00 == 0xD800 {
		k--
	}
	copy(dst, u[:k])
	dst[k] = 0
}

// add simgeyi ekler; n.mu altında çağrılır.
func (n *MessageNotifier) add(id uint32, tip string) bool {
	d := n.data(id)
	d.flags = nifMessage | nifIcon | nifTip | nifShowTip
	d.callback, d.icon = wmNoticeIcon, n.small
	putText(d.tip[:], tip)
	if !shellNotify(nimAdd, &d) && !shellNotify(nimModify, &d) {
		return false
	}
	d.version = notifyIconVersion4
	shellNotify(nimSetVersion, &d)
	return true
}

func (n *MessageNotifier) find(client string) (uint32, bool) {
	for id, x := range n.notices {
		if x.client == client {
			return id, true
		}
	}
	return 0, false
}

// Notify kumandanın bildirimini gösterir; varsa yenisiyle değiştirir.
func (n *MessageNotifier) Notify(client, name, text string) error {
	return n.notify(client, name, name+lang.T(" — yeni mesaj", " — new message"), text)
}

func (n *MessageNotifier) notify(client, title, tip, text string) error {
	if err := n.start(); err != nil {
		return err
	}
	n.mu.Lock()
	defer n.mu.Unlock()
	id, ok := n.find(client)
	if !ok {
		n.nextID++
		id = n.nextID
	}
	if !n.add(id, tip) {
		return errors.New("simge eklenemedi")
	}
	n.notices[id] = notice{client, tip}
	d := n.data(id)
	d.flags = nifInfo
	d.infoFlags = niifUser | niifRespectQuietTime
	if d.balloonIcon = n.big; n.big != 0 {
		d.infoFlags |= niifLargeIcon
	}
	putText(d.infoTitle[:], title)
	putText(d.info[:], text)
	if !shellNotify(nimModify, &d) {
		return errors.New("uyarı gösterilemedi")
	}
	return nil
}

// Clear kumandanın bildirimini kaldırır.
func (n *MessageNotifier) Clear(client string) {
	n.mu.Lock()
	defer n.mu.Unlock()
	if id, ok := n.find(client); ok {
		n.remove(id)
	}
}

func (n *MessageNotifier) remove(id uint32) {
	d := n.data(id)
	shellNotify(nimDelete, &d)
	delete(n.notices, id)
}

// Close bütün bildirimleri kaldırır ve pencereyi kapatır.
func (n *MessageNotifier) Close() {
	n.mu.Lock()
	defer n.mu.Unlock()
	for id := range n.notices {
		n.remove(id)
	}
	if n.hwnd != 0 {
		procPostMessageW.Call(n.hwnd, wmClose, 0, 0)
	}
}

// start pencereyi ilk bildirimde açar.
func (n *MessageNotifier) start() error {
	n.mu.Lock()
	defer n.mu.Unlock()
	if n.started {
		return n.windowError
	}
	n.started = true
	n.loadIcons()
	ready := make(chan struct{})
	go n.loop(ready)
	<-ready
	return n.windowError
}

func (n *MessageNotifier) loadIcons() {
	if exe, err := desktopExe(); err == nil {
		if p, err := windows.UTF16PtrFromString(exe); err == nil {
			procExtractIconExW.Call(uintptr(unsafe.Pointer(p)), 0, uintptr(unsafe.Pointer(&n.big)), uintptr(unsafe.Pointer(&n.small)), 1)
		}
	}
	if n.small == 0 {
		n.small, _, _ = procLoadIconW.Call(0, idiInformation)
	}
}

// loop pencereyi kendi iş parçacığında açar. ready kapanana dek n.mu start'tadır.
func (n *MessageNotifier) loop(ready chan<- struct{}) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	name, _ := windows.UTF16PtrFromString("TaskbarCreated")
	r, _, _ := procRegisterWindowMessageW.Call(uintptr(unsafe.Pointer(name)))
	n.taskbar = uint32(r)
	class, _ := windows.UTF16PtrFromString("RemoteControlMessages")
	wc := wndClassEx{wndProc: windows.NewCallback(n.wndProc), className: class}
	wc.size = uint32(unsafe.Sizeof(wc))
	if r, _, err := procRegisterClassExW.Call(uintptr(unsafe.Pointer(&wc))); r == 0 && !errors.Is(err, windows.ERROR_CLASS_ALREADY_EXISTS) {
		n.windowError = err
		close(ready)
		return
	}
	hwnd, _, err := procCreateWindowExW.Call(wsExToolWindow, uintptr(unsafe.Pointer(class)), 0, wsPopup, 0, 0, 0, 0, 0, 0, 0, 0)
	if hwnd == 0 {
		n.windowError = err
		close(ready)
		return
	}
	n.hwnd = hwnd
	close(ready)
	var m msg
	for {
		r, _, _ := procGetMessageW.Call(uintptr(unsafe.Pointer(&m)), 0, 0, 0)
		if int32(r) <= 0 {
			return
		}
		procDispatchMessageW.Call(uintptr(unsafe.Pointer(&m)))
	}
}

func (n *MessageNotifier) wndProc(hwnd, m, wp, lp uintptr) uintptr {
	switch {
	case uint32(m) == wmNoticeIcon:
		// NOTIFYICON_VERSION_4: olay LOWORD(lp), simge HIWORD(lp).
		n.event(uint32(lp&0xFFFF), uint32(lp>>16&0xFFFF))
		return 0
	case uint32(m) == wmClose:
		procDestroyWindow.Call(hwnd)
		return 0
	case uint32(m) == wmDestroy:
		procPostQuitMessage.Call(0)
		return 0
	case n.taskbar != 0 && uint32(m) == n.taskbar:
		n.mu.Lock()
		for id, x := range n.notices {
			n.add(id, x.tip)
		}
		n.mu.Unlock()
		return 0
	}
	r, _, _ := procDefWindowProcW.Call(hwnd, m, wp, lp)
	return r
}

func (n *MessageNotifier) event(event, id uint32) {
	n.mu.Lock()
	x, ok := n.notices[id]
	clicked := event == ninSelect || event == ninKeySelect || event == ninBalloonUserClick
	if ok && (event == wmContextMenu || clicked && x.client == "") {
		n.remove(id)
	}
	n.mu.Unlock()
	if ok && clicked && x.client != "" {
		n.open(x.client)
	}
}

// Locked, oturumun kilitli olduğunu ya da durumunun okunamadığını söyler.
func (n *MessageNotifier) Locked() bool { return SessionLocked() }
