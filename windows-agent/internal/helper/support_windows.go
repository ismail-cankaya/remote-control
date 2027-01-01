//go:build windows

package helper

import (
	"errors"
	"os"
	"os/exec"
	"strings"
	"sync"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/lang"
)

var (
	procGetWindowThreadProcessID = modUser32.NewProc("GetWindowThreadProcessId")
)

const (
	idNo      = 7
	wmCommand = 0x0111
	// callNoticeFor bildirimi süresi, görüşme bittikten sonra simgenin durduğu süredir.
	callNoticeFor = 10 * time.Second
	// appWindowClass, masaüstü uygulamasının gizli penceresidir (desktop-app/windows/runner/tray.cpp).
	appWindowClass = "RemoteControlTray"
)

// callTitles sorunun başlığıdır; dil soru açıkken değişirse DismissCall iki başlığı da arar.
var callTitles = [...]string{"Remote Control — görüşme isteği", "Remote Control — call request"}

// WindowsSupport, [SupportOps]'un Windows uygulamasıdır.
type WindowsSupport struct {
	Notifier *MessageNotifier

	mu     sync.Mutex
	asking bool
	notes  int // görüşme bildirimlerinin sayısı; eski zamanlayıcı yenisini kaldırmasın
}

func (s *WindowsSupport) Locked() bool { return SessionLocked() }

func (s *WindowsSupport) AskCall(body string, timeout time.Duration) (bool, bool, error) {
	s.mu.Lock()
	if s.asking {
		s.mu.Unlock()
		return false, false, errors.New("önceki soru açık")
	}
	s.asking = true
	s.mu.Unlock()
	defer func() {
		s.mu.Lock()
		s.asking = false
		s.mu.Unlock()
	}()
	return askYesNo(lang.T(callTitles[0], callTitles[1]), body, timeout)
}

func (s *WindowsSupport) DismissCall() {
	class, _ := windows.UTF16PtrFromString("#32770")
	// Soru açılmak üzere olabilir: kapanana dek kısa süre denenir.
	for end := time.Now().Add(2 * time.Second); time.Now().Before(end); time.Sleep(50 * time.Millisecond) {
		s.mu.Lock()
		asking := s.asking
		s.mu.Unlock()
		if !asking {
			return
		}
		for _, t := range callTitles {
			title, _ := windows.UTF16PtrFromString(t)
			if hwnd, _, _ := procFindWindowW.Call(uintptr(unsafe.Pointer(class)), uintptr(unsafe.Pointer(title))); hwnd != 0 {
				procPostMessageW.Call(hwnd, wmCommand, idNo, 0)
			}
		}
	}
}

func (s *WindowsSupport) CallIndicator(active bool, name string, media, coming []string, seconds int) error {
	return updateIndicator(func(n *indicatorNote) {
		n.call, n.callName, n.callMedia, n.callComing, n.callIn = active, name, media, coming, seconds
	})
}

func (s *WindowsSupport) CallIndicatorShown() bool { return callShown() }
func (s *WindowsSupport) CallEndPressed() bool     { return ind.endPressed.Load() }

func (s *WindowsSupport) NotifyCall(name, kind string) error {
	text := lang.T("Görüşme bitti", "Call ended")
	switch kind {
	case "starting":
		text = lang.T("Görüşme birazdan başlıyor. Durdurmak için ekranın üstündeki Bitir düğmesine basın.", "A call is about to start. To stop it, press the End button at the top of the screen.")
	case "adding":
		text = lang.T("Görüşmeye ses ya da görüntü ekleniyor. Görüşmeyi bitirmek için ekranın üstündeki Bitir düğmesine basın.", "Sound or video is being added to the call. To end the call, press the End button at the top of the screen.")
	case "started":
		text = lang.T("Görüşme başladı. Bitirmek için ekranın üstündeki Bitir düğmesine basın.", "Call started. To end it, press the End button at the top of the screen.")
	}
	s.mu.Lock()
	s.notes++
	n := s.notes
	s.mu.Unlock()
	if err := s.Notifier.notify("", name, name+lang.T(": görüşme", ": call"), text); err != nil {
		return err
	}
	if kind == "ended" {
		time.AfterFunc(callNoticeFor, func() {
			s.mu.Lock()
			last := s.notes == n
			s.mu.Unlock()
			if last {
				s.Notifier.Clear("")
			}
		})
	}
	return nil
}

func (s *WindowsSupport) OpenCall(ticket string) error {
	exe, err := desktopExe()
	if err != nil {
		return err
	}
	cmd := exec.Command(exe, "--call="+ticket)
	if err := cmd.Start(); err != nil {
		return err
	}
	procAllowSetForegroundWindow.Call(uintptr(cmd.Process.Pid))
	go func() { _ = cmd.Wait() }()
	return nil
}

// KillApp yalnız kurulumun masaüstü uygulamasını, bu oturumdaki penceresinden bulup kapatır.
func (s *WindowsSupport) KillApp() error {
	class, _ := windows.UTF16PtrFromString(appWindowClass)
	hwnd, _, _ := procFindWindowW.Call(uintptr(unsafe.Pointer(class)), 0)
	if hwnd == 0 {
		return errors.New("uygulama penceresi yok")
	}
	var pid uint32
	procGetWindowThreadProcessID.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	h, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION|windows.PROCESS_TERMINATE, false, pid)
	if err != nil {
		return err
	}
	defer windows.CloseHandle(h)
	buf := make([]uint16, windows.MAX_LONG_PATH)
	n := uint32(len(buf))
	if err := windows.QueryFullProcessImageName(h, 0, &buf[0], &n); err != nil {
		return err
	}
	want, err := desktopExe()
	if err != nil {
		return err
	}
	if got := windows.UTF16ToString(buf[:n]); !sameFile(got, want) {
		return errors.New("pencere başka bir programın: " + got)
	}
	return windows.TerminateProcess(h, 1)
}

func sameFile(a, b string) bool {
	if strings.EqualFold(a, b) {
		return true
	}
	x, err := os.Stat(a)
	if err != nil {
		return false
	}
	y, err := os.Stat(b)
	return err == nil && os.SameFile(x, y)
}
