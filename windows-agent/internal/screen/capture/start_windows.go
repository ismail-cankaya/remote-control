//go:build windows

package capture

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

// WindowsStarter, FFmpeg'i verilen masaüstünde (STARTUPINFO.lpDesktop) başlatır. Süreç bir iş
// nesnesine (KILL_ON_JOB_CLOSE) konur: çağıran süreç ölürse FFmpeg de ölür. stdout borudan
// okunur; stderr'in ilk 4 KiB'ı saklanır ve günlüğe yazılır.
func WindowsStarter(log *slog.Logger) Starter {
	return func(ctx context.Context, exe string, args []string, desktop string) (Proc, error) {
		if desktop == "" {
			desktop = `winsta0\default`
		}
		return startWindows(exe, args, desktop, log)
	}
}

type winProc struct {
	h      windows.Handle
	job    windows.Handle
	stdout *os.File
	errBuf *limitedBuf
	errC   chan struct{}
	once   sync.Once
}

func (p *winProc) Stdout() io.Reader { return p.stdout }

func (p *winProc) Stderr() string {
	<-p.errC
	return p.errBuf.String()
}

func (p *winProc) Wait() error {
	ev, err := windows.WaitForSingleObject(p.h, windows.INFINITE)
	p.once.Do(func() {
		<-p.errC
		_ = p.stdout.Close()
		windows.CloseHandle(p.job)
	})
	if err != nil {
		return err
	}
	if ev != windows.WAIT_OBJECT_0 {
		return errors.New("beklenmeyen bekleme sonucu")
	}
	return nil
}

func (p *winProc) Kill() error {
	err := windows.TerminateProcess(p.h, 1)
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		err = nil // zaten çıkmış
	}
	return err
}

// limitedBuf ilk n baytı tutar, gerisini atar.
type limitedBuf struct {
	mu sync.Mutex
	b  []byte
	n  int
}

func (l *limitedBuf) Write(p []byte) (int, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	if room := l.n - len(l.b); room > 0 {
		if len(p) < room {
			room = len(p)
		}
		l.b = append(l.b, p[:room]...)
	}
	return len(p), nil
}

func (l *limitedBuf) String() string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return string(l.b)
}

func inheritablePipe() (r, w *os.File, rh, wh windows.Handle, err error) {
	sa := &windows.SecurityAttributes{InheritHandle: 1}
	sa.Length = uint32(unsafe.Sizeof(*sa))
	if err = windows.CreatePipe(&rh, &wh, sa, 0); err != nil {
		return
	}
	return os.NewFile(uintptr(rh), "r"), os.NewFile(uintptr(wh), "w"), rh, wh, nil
}

func startWindows(exe string, args []string, desktop string, log *slog.Logger) (Proc, error) {
	outR, outW, outRH, outWH, err := inheritablePipe()
	if err != nil {
		return nil, fmt.Errorf("stdout borusu: %w", err)
	}
	errR, errW, errRH, errWH, err := inheritablePipe()
	if err != nil {
		outR.Close()
		outW.Close()
		return nil, fmt.Errorf("stderr borusu: %w", err)
	}
	// Okuma uçları çocuğa geçmez.
	_ = windows.SetHandleInformation(outRH, windows.HANDLE_FLAG_INHERIT, 0)
	_ = windows.SetHandleInformation(errRH, windows.HANDLE_FLAG_INHERIT, 0)
	closeAll := func() { outR.Close(); outW.Close(); errR.Close(); errW.Close() }

	nul, err := windows.CreateFile(windows.StringToUTF16Ptr("NUL"), windows.GENERIC_READ,
		windows.FILE_SHARE_READ|windows.FILE_SHARE_WRITE,
		&windows.SecurityAttributes{Length: uint32(unsafe.Sizeof(windows.SecurityAttributes{})), InheritHandle: 1},
		windows.OPEN_EXISTING, 0, 0)
	if err != nil {
		closeAll()
		return nil, fmt.Errorf("NUL: %w", err)
	}
	defer windows.CloseHandle(nul)

	// Yalnız bu üç tutamaç miras alınır.
	attrs, err := windows.NewProcThreadAttributeList(1)
	if err != nil {
		closeAll()
		return nil, err
	}
	defer attrs.Delete()
	handles := []windows.Handle{nul, outWH, errWH}
	if err := attrs.Update(windows.PROC_THREAD_ATTRIBUTE_HANDLE_LIST, unsafe.Pointer(&handles[0]),
		uintptr(len(handles))*unsafe.Sizeof(handles[0])); err != nil {
		closeAll()
		return nil, fmt.Errorf("tutamaç listesi: %w", err)
	}

	parts := []string{syscall.EscapeArg(exe)}
	for _, a := range args {
		parts = append(parts, syscall.EscapeArg(a))
	}
	cmdline, err := windows.UTF16PtrFromString(strings.Join(parts, " "))
	if err != nil {
		closeAll()
		return nil, err
	}
	app, _ := windows.UTF16PtrFromString(exe)
	dir, _ := windows.UTF16PtrFromString(filepath.Dir(exe))
	desk, _ := windows.UTF16PtrFromString(desktop)

	si := &windows.StartupInfoEx{ProcThreadAttributeList: attrs.List()}
	si.Cb = uint32(unsafe.Sizeof(*si))
	si.Desktop = desk
	si.Flags = windows.STARTF_USESTDHANDLES
	si.StdInput = nul
	si.StdOutput = outWH
	si.StdErr = errWH

	job, err := windows.CreateJobObject(nil, nil)
	if err != nil {
		closeAll()
		return nil, fmt.Errorf("iş nesnesi: %w", err)
	}
	info := windows.JOBOBJECT_EXTENDED_LIMIT_INFORMATION{}
	info.BasicLimitInformation.LimitFlags = windows.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
	if _, err := windows.SetInformationJobObject(job, windows.JobObjectExtendedLimitInformation,
		uintptr(unsafe.Pointer(&info)), uint32(unsafe.Sizeof(info))); err != nil {
		windows.CloseHandle(job)
		closeAll()
		return nil, fmt.Errorf("iş nesnesi sınırı: %w", err)
	}

	var pi windows.ProcessInformation
	flags := uint32(windows.CREATE_NO_WINDOW | windows.EXTENDED_STARTUPINFO_PRESENT | windows.CREATE_SUSPENDED)
	if err := windows.CreateProcess(app, cmdline, nil, nil, true, flags, nil, dir, &si.StartupInfo, &pi); err != nil {
		windows.CloseHandle(job)
		closeAll()
		return nil, fmt.Errorf("CreateProcess: %w", err)
	}
	if err := windows.AssignProcessToJobObject(job, pi.Process); err != nil {
		_ = windows.TerminateProcess(pi.Process, 1)
		windows.CloseHandle(pi.Thread)
		windows.CloseHandle(pi.Process)
		windows.CloseHandle(job)
		closeAll()
		return nil, fmt.Errorf("iş nesnesine atama: %w", err)
	}
	_, _ = windows.ResumeThread(pi.Thread)
	windows.CloseHandle(pi.Thread)
	// Yazma uçları yalnız çocukta kalır; kapanınca okuma EOF verir.
	outW.Close()
	errW.Close()

	p := &winProc{h: pi.Process, job: job, stdout: outR, errBuf: &limitedBuf{n: 4096}, errC: make(chan struct{})}
	go func() {
		_, _ = io.Copy(p.errBuf, errR)
		errR.Close()
		if s := strings.TrimSpace(p.errBuf.String()); s != "" && log != nil {
			log.Warn("ffmpeg stderr", "desktop", desktop, "text", s)
		}
		close(p.errC)
	}()
	return p, nil
}
