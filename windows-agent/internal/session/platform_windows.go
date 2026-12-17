//go:build windows

package session

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

const noConsoleSession = 0xFFFFFFFF

// WindowsPlatform gerçek WTS çağrılarını yapar; servis (SYSTEM) olarak
// çalışmalıdır (WTSQueryUserToken SeTcbPrivilege ister).
type WindowsPlatform struct{}

func (WindowsPlatform) ConsoleSession() (uint32, *windows.SID, string, bool) {
	id := windows.WTSGetActiveConsoleSessionId()
	if id == noConsoleSession {
		return 0, nil, "", false
	}
	var tok windows.Token
	if err := windows.WTSQueryUserToken(id, &tok); err != nil {
		return 0, nil, "", false // oturumda kullanıcı yok
	}
	defer tok.Close()
	tu, err := tok.GetTokenUser()
	if err != nil {
		return 0, nil, "", false
	}
	sid, err := tu.User.Sid.Copy()
	if err != nil {
		return 0, nil, "", false
	}
	name, _, _, err := sid.LookupAccount("")
	if err != nil {
		name = sid.String()
	}
	return id, sid, name, true
}

func (WindowsPlatform) Launch(sessionID uint32, exe string, args []string) (Process, error) {
	var tok windows.Token
	if err := windows.WTSQueryUserToken(sessionID, &tok); err != nil {
		return nil, fmt.Errorf("WTSQueryUserToken: %w", err)
	}
	defer tok.Close()
	var env *uint16
	if err := windows.CreateEnvironmentBlock(&env, tok, false); err != nil {
		return nil, fmt.Errorf("CreateEnvironmentBlock: %w", err)
	}
	defer windows.DestroyEnvironmentBlock(env)
	return launchWithToken(tok, env, exe, args)
}

// LaunchSystem, exe'yi servisin kendi (SYSTEM) belirtecinin kopyasıyla sessionID oturumunda,
// winsta0\default masaüstünde başlatır (ekran yardımcısı, ADR-0028). Oturumda kullanıcı
// olması gerekmez (oturum açma ekranı). SeTcbPrivilege ister.
func LaunchSystem(sessionID uint32, exe string, args []string) (Process, error) {
	var self windows.Token
	if err := windows.OpenProcessToken(windows.CurrentProcess(), windows.TOKEN_DUPLICATE|windows.TOKEN_QUERY, &self); err != nil {
		return nil, fmt.Errorf("OpenProcessToken: %w", err)
	}
	defer self.Close()
	var tok windows.Token
	if err := windows.DuplicateTokenEx(self, windows.MAXIMUM_ALLOWED, nil, windows.SecurityImpersonation, windows.TokenPrimary, &tok); err != nil {
		return nil, fmt.Errorf("DuplicateTokenEx: %w", err)
	}
	defer tok.Close()
	sid := sessionID
	if err := windows.SetTokenInformation(tok, windows.TokenSessionId, (*byte)(unsafe.Pointer(&sid)), uint32(unsafe.Sizeof(sid))); err != nil {
		return nil, fmt.Errorf("SetTokenInformation(TokenSessionId): %w", err)
	}
	var env *uint16
	if err := windows.CreateEnvironmentBlock(&env, tok, false); err != nil {
		return nil, fmt.Errorf("CreateEnvironmentBlock: %w", err)
	}
	defer windows.DestroyEnvironmentBlock(env)
	return launchWithToken(tok, env, exe, args)
}

func launchWithToken(tok windows.Token, env *uint16, exe string, args []string) (Process, error) {
	parts := []string{syscall.EscapeArg(exe)}
	for _, a := range args {
		parts = append(parts, syscall.EscapeArg(a))
	}
	cmdline, err := windows.UTF16PtrFromString(strings.Join(parts, " "))
	if err != nil {
		return nil, err
	}
	app, err := windows.UTF16PtrFromString(exe)
	if err != nil {
		return nil, err
	}
	dir, err := windows.UTF16PtrFromString(filepath.Dir(exe))
	if err != nil {
		return nil, err
	}
	desktop, _ := windows.UTF16PtrFromString(`winsta0\default`)
	si := &windows.StartupInfo{Desktop: desktop}
	si.Cb = uint32(unsafe.Sizeof(*si))
	var pi windows.ProcessInformation
	flags := uint32(windows.CREATE_UNICODE_ENVIRONMENT | windows.CREATE_NO_WINDOW)
	if err := windows.CreateProcessAsUser(tok, app, cmdline, nil, nil, false, flags, env, dir, si, &pi); err != nil {
		return nil, fmt.Errorf("CreateProcessAsUser: %w", err)
	}
	windows.CloseHandle(pi.Thread)
	return &winProcess{h: pi.Process, pid: pi.ProcessId}, nil
}

type winProcess struct {
	h   windows.Handle
	pid uint32
}

func (p *winProcess) PID() uint32 { return p.pid }

// Wait süreç çıkana kadar bekler ve tutamacı kapatmaz (Kill hâlâ çağrılabilir).
func (p *winProcess) Wait() error {
	ev, err := windows.WaitForSingleObject(p.h, windows.INFINITE)
	if err != nil {
		return err
	}
	if ev != windows.WAIT_OBJECT_0 {
		return errors.New("beklenmeyen bekleme sonucu")
	}
	return nil
}

func (p *winProcess) Kill() error {
	err := windows.TerminateProcess(p.h, 1)
	if errors.Is(err, windows.ERROR_ACCESS_DENIED) {
		err = nil // zaten çıkmış
	}
	return err
}

// HelperExe, servis exe'siyle aynı klasördeki rc-session.exe yoludur.
func HelperExe() (string, error) {
	self, err := os.Executable()
	if err != nil {
		return "", err
	}
	return filepath.Join(filepath.Dir(self), "rc-session.exe"), nil
}
