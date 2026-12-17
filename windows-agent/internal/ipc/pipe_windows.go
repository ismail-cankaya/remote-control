//go:build windows

package ipc

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"runtime"
	"unsafe"

	"golang.org/x/sys/windows"
)

const (
	pipePrefix              = `\\.\pipe\rcontrol-session-`
	pipeRejectRemoteClients = 0x00000008
	pipeBufferSize          = 64 << 10

	// userAccess, oturum kullanıcısına verilen haklardır: FILE_GENERIC_READ |
	// FILE_WRITE_DATA. GENERIC_WRITE verilmez; o FILE_CREATE_PIPE_INSTANCE
	// (FILE_APPEND_DATA) içerir ve kullanıcının aynı adla sunucu örneği
	// açmasına izin verirdi.
	userAccess   = 0x0012008B
	clientAccess = windows.GENERIC_READ | windows.FILE_WRITE_DATA

	securitySqosPresent    = 0x00100000
	securityIdentification = 0x00010000
)

// RandomName, tahmin edilemeyen yeni bir boru adı üretir.
func RandomName() string { return pipePrefix + randomHex() }

// pipeSDDL: sahip belirtilmez (servis SYSTEM olduğundan sahibi SYSTEM olur);
// DACL korumalı, yalnız SYSTEM ve oturum kullanıcısı.
func pipeSDDL(user *windows.SID) string {
	return fmt.Sprintf("D:P(A;;GA;;;SY)(A;;%#x;;;%s)", userAccess, user.String())
}

// systemOnlySDDL: yalnız SYSTEM (ekran yardımcısı boruları; yardımcı SYSTEM belirteciyle çalışır).
const systemOnlySDDL = "D:P(A;;GA;;;SY)"

const (
	// ScreenPipePrefix, ekran yardımcısının kontrol borusunun önekidir.
	ScreenPipePrefix = `\\.\pipe\rcontrol-screen-`
	// MediaPipePrefix, ekran yardımcısının medya borusunun önekidir.
	MediaPipePrefix = `\\.\pipe\rcontrol-screen-media-`
)

func randomHex() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b[:])
}

// RandomScreenName, ekran yardımcısı kontrol borusu için yeni ad üretir.
func RandomScreenName() string { return ScreenPipePrefix + randomHex() }

// RandomMediaName, ekran yardımcısı medya borusu için yeni ad üretir.
func RandomMediaName() string { return MediaPipePrefix + randomHex() }

func createPipe(name string, sddl string) (windows.Handle, error) {
	sd, err := windows.SecurityDescriptorFromString(sddl)
	if err != nil {
		return windows.InvalidHandle, fmt.Errorf("ipc: güvenlik tanımlayıcısı: %w", err)
	}
	sa := &windows.SecurityAttributes{Length: uint32(unsafe.Sizeof(windows.SecurityAttributes{})), SecurityDescriptor: sd}
	n, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return windows.InvalidHandle, err
	}
	h, err := windows.CreateNamedPipe(n,
		windows.PIPE_ACCESS_DUPLEX|windows.FILE_FLAG_OVERLAPPED|windows.FILE_FLAG_FIRST_PIPE_INSTANCE,
		windows.PIPE_TYPE_BYTE|windows.PIPE_READMODE_BYTE|windows.PIPE_WAIT|pipeRejectRemoteClients,
		1, pipeBufferSize, pipeBufferSize, 0, sa)
	if err != nil {
		return windows.InvalidHandle, fmt.Errorf("ipc: CreateNamedPipe: %w", err)
	}
	return h, nil
}

// connectPipe bir istemci bağlanana veya ctx bitene kadar bekler.
func connectPipe(ctx context.Context, h windows.Handle) error {
	ev, err := windows.CreateEvent(nil, 1, 0, nil)
	if err != nil {
		return err
	}
	defer windows.CloseHandle(ev)
	ov := &windows.Overlapped{HEvent: ev}
	err = windows.ConnectNamedPipe(h, ov)
	switch {
	case err == nil, errors.Is(err, windows.ERROR_PIPE_CONNECTED):
		return nil
	case !errors.Is(err, windows.ERROR_IO_PENDING):
		return fmt.Errorf("ipc: ConnectNamedPipe: %w", err)
	}
	done := make(chan struct{})
	go func() {
		select {
		case <-ctx.Done():
			windows.CancelIoEx(h, ov)
		case <-done:
		}
	}()
	var n uint32
	err = windows.GetOverlappedResult(h, ov, &n, true)
	close(done)
	runtime.KeepAlive(ov)
	if err != nil {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		return fmt.Errorf("ipc: ConnectNamedPipe: %w", err)
	}
	return nil
}

func dialPipe(name string) (windows.Handle, error) {
	n, err := windows.UTF16PtrFromString(name)
	if err != nil {
		return windows.InvalidHandle, err
	}
	h, err := windows.CreateFile(n, clientAccess, 0, nil, windows.OPEN_EXISTING,
		windows.FILE_FLAG_OVERLAPPED|securitySqosPresent|securityIdentification, 0)
	if err != nil {
		return windows.InvalidHandle, fmt.Errorf("ipc: boruya bağlanılamadı: %w", err)
	}
	return h, nil
}

var procGetNamedPipeServerSessionId = windows.NewLazySystemDLL("kernel32.dll").NewProc("GetNamedPipeServerSessionId")

// pipeServerSessionID boru sunucusunun oturumunu çekirdekten okur. Sunucu
// sürecini açmaz: standart kullanıcı SYSTEM servisinin sürecini
// sorgulayamaz (ProcessIdToSessionId "Erişim engellendi" verir).
func pipeServerSessionID(h windows.Handle) (uint32, error) {
	var s uint32
	r, _, err := procGetNamedPipeServerSessionId.Call(uintptr(h), uintptr(unsafe.Pointer(&s)))
	if r == 0 {
		return 0, err
	}
	return s, nil
}

// ServerInSession0, boru sunucusunun Session 0'da (servis) olduğunu
// borudan okunan oturumla doğrular; rc-session'ın üretim denetimidir.
func ServerInSession0(s ServerInfo) error {
	if s.SessionID != 0 {
		return fmt.Errorf("ipc: sunucu Session 0'da değil (oturum %d)", s.SessionID)
	}
	return nil
}
