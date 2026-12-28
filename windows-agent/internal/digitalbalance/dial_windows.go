package digitalbalance

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"

	"golang.org/x/sys/windows"
)

const (
	pipeName    = `\\.\pipe\digital-balance-engine`
	serviceName = "DigitalBalance"

	sqosIdentification = 0x00100000 | 0x00010000 // SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION
)

// Dial motorun yerel kanalını açar. Karşıdaki süreç SYSTEM değilse bağlantı kapatılır: aynı adla
// kanal açan bir program kendini motor gibi gösteremez.
func Dial(context.Context) (io.ReadWriteCloser, error) {
	n, err := windows.UTF16PtrFromString(pipeName)
	if err != nil {
		return nil, err
	}
	h, err := windows.CreateFile(n, windows.GENERIC_READ|windows.GENERIC_WRITE, 0, nil, windows.OPEN_EXISTING,
		windows.FILE_FLAG_OVERLAPPED|sqosIdentification, 0)
	if err != nil {
		return nil, err
	}
	if err := serverIsSystem(h); err != nil {
		windows.CloseHandle(h)
		return nil, err
	}
	return os.NewFile(uintptr(h), pipeName), nil
}

func serverIsSystem(h windows.Handle) error {
	var pid uint32
	if err := windows.GetNamedPipeServerProcessId(h, &pid); err != nil {
		return err
	}
	p, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, pid)
	if err != nil {
		return fmt.Errorf("motorun süreci açılamadı: %w", err)
	}
	defer windows.CloseHandle(p)
	var t windows.Token
	if err := windows.OpenProcessToken(p, windows.TOKEN_QUERY, &t); err != nil {
		return err
	}
	defer t.Close()
	u, err := t.GetTokenUser()
	if err != nil {
		return err
	}
	if !u.User.Sid.IsWellKnown(windows.WinLocalSystemSid) {
		return errors.New("yerel kanalı SYSTEM olmayan bir süreç açmış")
	}
	return nil
}

// Installed: motorun hizmeti kurulu.
func Installed() bool {
	m, err := windows.OpenSCManager(nil, nil, windows.SC_MANAGER_CONNECT)
	if err != nil {
		return false
	}
	defer windows.CloseServiceHandle(m)
	s, err := windows.OpenService(m, windows.StringToUTF16Ptr(serviceName), windows.SERVICE_QUERY_STATUS)
	if err != nil {
		return false
	}
	windows.CloseServiceHandle(s)
	return true
}
