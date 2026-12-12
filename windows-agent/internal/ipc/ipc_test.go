package ipc

import (
	"context"
	"encoding/binary"
	"encoding/json"
	"errors"
	"os"
	"strings"
	"testing"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/protocol"
)

func userSID(t *testing.T) *windows.SID {
	t.Helper()
	tu, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	sid, err := tu.User.Sid.Copy()
	if err != nil {
		t.Fatal(err)
	}
	return sid
}

func selfCheck(pid uint32) error {
	if pid != uint32(os.Getpid()) {
		return errors.New("beklenmeyen sunucu")
	}
	return nil
}

type dialResult struct {
	c   *ClientConn
	err error
}

// pair bir dinleyici açar, aynı süreçten bağlanır ve iki ucu döndürür.
func pair(t *testing.T, h Handler) (*Conn, *ClientConn, <-chan error) {
	t.Helper()
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { l.Close() })
	dialed := make(chan dialResult, 1)
	go func() {
		c, err := Dial(name, selfCheck)
		dialed <- dialResult{c, err}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := l.Accept(ctx, uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.Close() })
	d := <-dialed
	if d.err != nil {
		t.Fatal(d.err)
	}
	t.Cleanup(func() { d.c.Close() })
	served := make(chan error, 1)
	go func() { served <- d.c.Serve(context.Background(), h) }()
	return conn, d.c, served
}

func echoHandler(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
	switch method {
	case "audio.get":
		return map[string]any{"volume": 35, "muted": false}, nil
	case "echo":
		return params, nil
	default:
		return nil, &protocol.Error{Code: protocol.CodeInvalidParams, Message: "bilinmeyen"}
	}
}

func TestRoundTrip(t *testing.T) {
	conn, _, _ := pair(t, echoHandler)
	ctx := context.Background()
	res, err := conn.Call(ctx, "audio.get", nil)
	if err != nil {
		t.Fatal(err)
	}
	var a struct {
		Volume int  `json:"volume"`
		Muted  bool `json:"muted"`
	}
	if err := json.Unmarshal(res, &a); err != nil || a.Volume != 35 || a.Muted {
		t.Errorf("sonuç = %s (%v)", res, err)
	}
	res, err = conn.Call(ctx, "echo", map[string]string{"ad": "Çağrı"})
	if err != nil || string(res) != `{"ad":"Çağrı"}` {
		t.Errorf("echo = %s, %v", res, err)
	}
	_, err = conn.Call(ctx, "yok", nil)
	var pe *protocol.Error
	if !errors.As(err, &pe) || pe.Code != protocol.CodeInvalidParams {
		t.Errorf("err = %v", err)
	}
	if conn.PID != uint32(os.Getpid()) {
		t.Errorf("PID = %d", conn.PID)
	}
}

func TestRejectsUnexpectedPID(t *testing.T) {
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	dialed := make(chan dialResult, 1)
	go func() {
		c, err := Dial(name, selfCheck)
		dialed <- dialResult{c, err}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if _, err := l.Accept(ctx, 1); !errors.Is(err, ErrPeerMismatch) {
		t.Fatalf("err = %v", err)
	}
	d := <-dialed
	if d.err != nil {
		return // bağlantı reddedildi: kabul
	}
	defer d.c.Close()
	served := make(chan error, 1)
	go func() { served <- d.c.Serve(context.Background(), echoHandler) }()
	select {
	case <-served:
	case <-time.After(3 * time.Second):
		t.Fatal("istemcinin bağlantısı kapanmadı")
	}
}

func TestAcceptCancelledByContext(t *testing.T) {
	l, err := Listen(RandomName(), userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 100*time.Millisecond)
	defer cancel()
	start := time.Now()
	if _, err := l.Accept(ctx, uint32(os.Getpid())); !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("err = %v", err)
	}
	if time.Since(start) > 2*time.Second {
		t.Error("iptal geç kaldı")
	}
}

func TestFirstInstanceOnly(t *testing.T) {
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	if l2, err := Listen(name, userSID(t)); err == nil {
		l2.Close()
		t.Fatal("aynı adla ikinci dinleyici açılmamalı")
	}
}

func TestSecondClientBusy(t *testing.T) {
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	dialed := make(chan dialResult, 1)
	go func() {
		c, err := Dial(name, selfCheck)
		dialed <- dialResult{c, err}
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := l.Accept(ctx, uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	d := <-dialed
	if d.err != nil {
		t.Fatal(d.err)
	}
	defer d.c.Close()
	if c2, err := Dial(name, selfCheck); err == nil {
		c2.Close()
		t.Fatal("ikinci istemci bağlanmamalı")
	}
}

func TestPipeDACL(t *testing.T) {
	sid := userSID(t)
	l, err := Listen(RandomName(), sid)
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	sd, err := windows.GetSecurityInfo(l.h, windows.SE_KERNEL_OBJECT, windows.DACL_SECURITY_INFORMATION)
	if err != nil {
		t.Fatal(err)
	}
	dacl, _, err := sd.DACL()
	if err != nil || dacl == nil {
		t.Fatalf("DACL: %v", err)
	}
	if dacl.AceCount != 2 {
		t.Fatalf("ACE sayısı = %d (%s)", dacl.AceCount, sd.String())
	}
	system, _ := windows.CreateWellKnownSid(windows.WinLocalSystemSid)
	var sawSystem, sawUser bool
	for i := uint32(0); i < uint32(dacl.AceCount); i++ {
		var ace *windows.ACCESS_ALLOWED_ACE
		if err := windows.GetAce(dacl, i, &ace); err != nil {
			t.Fatal(err)
		}
		if ace.Header.AceType != windows.ACCESS_ALLOWED_ACE_TYPE {
			t.Errorf("ACE türü %d", ace.Header.AceType)
		}
		aceSID := (*windows.SID)(unsafe.Pointer(&ace.SidStart))
		switch {
		case aceSID.Equals(system):
			sawSystem = true
		case aceSID.Equals(sid):
			sawUser = true
			if ace.Mask != userAccess {
				t.Errorf("kullanıcı maskesi = %#x, want %#x", ace.Mask, userAccess)
			}
			if ace.Mask&0x4 != 0 { // FILE_CREATE_PIPE_INSTANCE
				t.Error("kullanıcı yeni boru örneği oluşturabilmemeli")
			}
		default:
			t.Errorf("beklenmeyen SID %s", aceSID)
		}
	}
	if !sawSystem || !sawUser {
		t.Errorf("SY=%v kullanıcı=%v (%s)", sawSystem, sawUser, sd.String())
	}
}

func TestClientRejectsServerCheck(t *testing.T) {
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	if c, err := Dial(name, func(uint32) error { return errors.New("hayır") }); err == nil {
		c.Close()
		t.Fatal("Dial hata vermeliydi")
	}
	// Üretim denetimi: test süreci Session 0'da değildir.
	if err := ServerInSession0(uint32(os.Getpid())); err == nil {
		t.Error("ServerInSession0 kullanıcı oturumundaki süreci kabul etti")
	}
}

func TestCallTimeout(t *testing.T) {
	release := make(chan struct{})
	defer close(release)
	conn, _, _ := pair(t, func(ctx context.Context, m string, p json.RawMessage) (any, *protocol.Error) {
		select {
		case <-release:
		case <-ctx.Done():
		}
		return struct{}{}, nil
	})
	conn.Timeout = 100 * time.Millisecond
	start := time.Now()
	if _, err := conn.Call(context.Background(), "session.info", nil); !errors.Is(err, ErrTimeout) {
		t.Fatalf("err = %v", err)
	}
	if time.Since(start) > 2*time.Second {
		t.Error("zaman aşımı geç")
	}
}

func TestOversizeFrameRejected(t *testing.T) {
	name := RandomName()
	l, err := Listen(name, userSID(t))
	if err != nil {
		t.Fatal(err)
	}
	defer l.Close()
	raw := make(chan *os.File, 1)
	go func() {
		h, err := dialPipe(name)
		if err != nil {
			raw <- nil
			return
		}
		raw <- os.NewFile(uintptr(h), name)
	}()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := l.Accept(ctx, uint32(os.Getpid()))
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	f := <-raw
	if f == nil {
		t.Fatal("ham bağlantı açılamadı")
	}
	defer f.Close()
	var hdr [4]byte
	binary.LittleEndian.PutUint32(hdr[:], MaxFrame+1)
	f.Write(hdr[:])
	select {
	case <-conn.Done():
	case <-time.After(3 * time.Second):
		t.Fatal("büyük çerçeve bağlantıyı kapatmadı")
	}
}

func TestCallFailsWhenPeerCloses(t *testing.T) {
	release := make(chan struct{})
	defer close(release)
	conn, client, _ := pair(t, func(ctx context.Context, m string, p json.RawMessage) (any, *protocol.Error) {
		select {
		case <-release:
		case <-ctx.Done():
		}
		return struct{}{}, nil
	})
	errc := make(chan error, 1)
	go func() {
		_, err := conn.Call(context.Background(), "session.lock", nil)
		errc <- err
	}()
	time.Sleep(100 * time.Millisecond)
	client.Close()
	select {
	case err := <-errc:
		if !errors.Is(err, ErrClosed) {
			t.Errorf("err = %v", err)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("bekleyen çağrı asılı kaldı")
	}
	if _, err := conn.Call(context.Background(), "session.lock", nil); !errors.Is(err, ErrClosed) {
		t.Errorf("kapalı bağlantıda err = %v", err)
	}
}

func TestRandomNameUnique(t *testing.T) {
	a, b := RandomName(), RandomName()
	const prefix = `\\.\pipe\rcontrol-session-`
	if a == b || !strings.HasPrefix(a, prefix) || len(a) != len(prefix)+32 {
		t.Errorf("a=%q b=%q", a, b)
	}
}
