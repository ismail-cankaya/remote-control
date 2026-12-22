package helper

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/driversetup"
)

// VIIPER kendi varsayılan kapılarında (3241, 3242) bütün ağ arayüzlerini dinler; bizim
// başlattığımız ayrı kapılarda ve yalnız bu bilgisayarı dinler.
const (
	viiperAPI        = "127.0.0.1:47811"
	viiperUSB        = "127.0.0.1:47812"
	viiperDefaultAPI = "127.0.0.1:3242"
	viiperDefaultUSB = "127.0.0.1:3241"
	viiperStartWait  = 5 * time.Second
)

// WindowsViiper, VIIPER'ı bu sürecin ömrüne bağlı başlatır: rc-session çıkınca o da kapanır.
type WindowsViiper struct {
	Log *slog.Logger

	mu     sync.Mutex
	job    windows.Handle
	exited chan struct{} // bizim başlattığımız süreç; nil: başlatılmadı
}

func listening(addr string) bool {
	c, err := net.DialTimeout("tcp", addr, 200*time.Millisecond)
	if err != nil {
		return false
	}
	c.Close()
	return true
}

// viiperExe önce bizim kurduğumuzu (Program Files, yalnız yönetici yazar), yoksa kullanıcının
// kendi kurduğunu bulur.
func viiperExe() (string, error) {
	if self, err := os.Executable(); err == nil {
		p := filepath.Join(filepath.Dir(self), driversetup.DirName, driversetup.ViiperExe)
		if st, err := os.Stat(p); err == nil && st.Mode().IsRegular() {
			return p, nil
		}
	}
	if dir := os.Getenv("LOCALAPPDATA"); dir != "" {
		p := filepath.Join(dir, "VIIPER", "viiper.exe")
		if st, err := os.Stat(p); err == nil && st.Mode().IsRegular() {
			return p, nil
		}
	}
	if p, err := exec.LookPath("viiper.exe"); err == nil {
		return p, nil
	}
	return "", ErrNotInstalled
}

func (w *WindowsViiper) Ensure(ctx context.Context) (string, string, error) {
	w.mu.Lock()
	defer w.mu.Unlock()
	exe, err := viiperExe()
	if err != nil {
		return "", "", err
	}
	if listening(viiperAPI) {
		return viiperAPI, viiperUSB, nil
	}
	if err := w.start(exe); err != nil {
		return "", "", err
	}
	t := time.NewTimer(viiperStartWait)
	defer t.Stop()
	for {
		if listening(viiperAPI) {
			return viiperAPI, viiperUSB, nil
		}
		select {
		case <-ctx.Done():
			return "", "", ctx.Err()
		case <-t.C:
			return "", "", errors.New("VIIPER süresinde açılmadı")
		case <-w.exited:
			// Oturum açılışında başlatılmış başka bir örnek yenisine izin vermemiş olabilir; ağa
			// açıksa servis onu kullanmaz.
			if listening(viiperDefaultAPI) {
				return viiperDefaultAPI, viiperDefaultUSB, nil
			}
			return "", "", errors.New("VIIPER hemen kapandı")
		case <-time.After(50 * time.Millisecond):
		}
	}
}

func (w *WindowsViiper) start(exe string) error {
	if w.exited != nil {
		select {
		case <-w.exited:
		default:
			return nil // hâlâ açılıyor
		}
	}
	if w.job == 0 {
		job, err := windows.CreateJobObject(nil, nil)
		if err != nil {
			return err
		}
		info := windows.JOBOBJECT_EXTENDED_LIMIT_INFORMATION{}
		info.BasicLimitInformation.LimitFlags = windows.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
		if _, err := windows.SetInformationJobObject(job, windows.JobObjectExtendedLimitInformation,
			uintptr(unsafe.Pointer(&info)), uint32(unsafe.Sizeof(info))); err != nil {
			windows.CloseHandle(job)
			return err
		}
		w.job = job
	}
	cmd := exec.Command(exe, "server", "--api.addr", viiperAPI, "--usb.addr", viiperUSB, "--no-tray")
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: windows.CREATE_NO_WINDOW}
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("VIIPER başlatılamadı: %w", err)
	}
	if h, err := windows.OpenProcess(windows.PROCESS_SET_QUOTA|windows.PROCESS_TERMINATE, false, uint32(cmd.Process.Pid)); err == nil {
		if err := windows.AssignProcessToJobObject(w.job, h); err != nil {
			w.Log.Warn("VIIPER iş nesnesine eklenemedi", "err", err)
		}
		windows.CloseHandle(h)
	}
	exited := make(chan struct{})
	w.exited = exited
	w.Log.Info("VIIPER başlatıldı", "pid", cmd.Process.Pid)
	go func() {
		err := cmd.Wait()
		w.Log.Info("VIIPER kapandı", "err", err)
		close(exited)
	}()
	return nil
}
