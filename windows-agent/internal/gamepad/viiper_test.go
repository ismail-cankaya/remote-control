package gamepad

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"strings"
	"sync"
	"testing"
	"time"
)

// fakeViiper, belgelenmiş TCP arayüzünün sahtesidir.
type fakeViiper struct {
	ln     net.Listener
	mu     sync.Mutex
	lines  []string
	mute   bool   // yanıt verme
	ping   string // boşsa doğru yanıt
	addErr bool
	stream chan net.Conn
}

func newFakeViiper(t *testing.T) *fakeViiper {
	t.Helper()
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	f := &fakeViiper{ln: ln, stream: make(chan net.Conn, 4)}
	t.Cleanup(func() { ln.Close() })
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			go f.serve(c)
		}
	}()
	return f
}

func (f *fakeViiper) serve(c net.Conn) {
	line, err := bufio.NewReaderSize(c, 16).ReadString(0)
	if err != nil {
		c.Close()
		return
	}
	line = strings.TrimSuffix(line, "\x00")
	f.mu.Lock()
	f.lines = append(f.lines, line)
	mute, ping, addErr := f.mute, f.ping, f.addErr
	f.mu.Unlock()
	if mute {
		_, _ = io.Copy(io.Discard, c)
		c.Close()
		return
	}
	reply := ""
	switch {
	case line == "ping":
		if reply = ping; reply == "" {
			reply = `{"server":"VIIPER","version":"0.10.1"}`
		}
	case line == "bus/create":
		reply = `{"busId":0}`
	case strings.HasPrefix(line, "bus/0/add "):
		reply = `{"busId":0,"devId":"1","vid":"0x045e","pid":"0x028e","type":"xbox360"}`
		if addErr {
			reply = `{"status":409,"title":"Conflict","detail":"auto-attach failed"}`
		}
	case line == "bus/0/1":
		f.stream <- c
		return
	}
	for _, b := range []byte(reply) { // parça parça
		_, _ = c.Write([]byte{b})
	}
	c.Close()
}

func (f *fakeViiper) seen() string {
	f.mu.Lock()
	defer f.mu.Unlock()
	return strings.Join(f.lines, "|")
}

func (f *fakeViiper) backend() *Viiper {
	a := f.ln.Addr().String()
	return &Viiper{
		Ensure:   func(context.Context) (ViiperServer, error) { return ViiperServer{API: a, USB: a}, nil },
		LocalIPs: func() []net.IP { return nil },
	}
}

func TestViiperPad(t *testing.T) {
	f := newFakeViiper(t)
	p, err := f.backend().Open(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	s := <-f.stream
	if err := p.Submit(Report{Buttons: ButtonA | ButtonUp, LT: 1, RT: 255, LX: -32768, LY: 32767, RX: 2, RY: -2}); err != nil {
		t.Fatal(err)
	}
	got := make([]byte, viiperReportLen)
	if _, err := io.ReadFull(s, got); err != nil {
		t.Fatal(err)
	}
	if w := "0110000001ff0080ff7f0200feff000000000000"; fmt.Sprintf("%x", got) != w {
		t.Fatalf("paket %x, beklenen %s", got, w)
	}
	_, _ = s.Write([]byte{9})
	time.Sleep(20 * time.Millisecond)
	_, _ = s.Write([]byte{7})
	if r := <-p.Rumble(); r != (Rumble{9, 7}) {
		t.Fatalf("titreşim %+v", r)
	}
	if err := p.Close(); err != nil {
		t.Fatal(err)
	}
	if _, err := io.ReadFull(s, got); err != nil || fmt.Sprintf("%x", got) != strings.Repeat("00", 20) {
		t.Fatalf("kapanışta düğmeler bırakılmadı: %x %v", got, err)
	}
	if !strings.HasSuffix(f.seen(), "bus/0/remove 1|bus/remove 0") {
		t.Fatalf("kol kaldırılmadı: %s", f.seen())
	}
	if _, ok := <-p.Rumble(); ok {
		t.Fatal("titreşim kanalı kapanmadı")
	}
}

func TestViiperServerGone(t *testing.T) {
	f := newFakeViiper(t)
	p, err := f.backend().Open(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	defer p.Close()
	(<-f.stream).Close()
	select {
	case _, ok := <-p.Rumble():
		if ok {
			t.Fatal("beklenmeyen titreşim")
		}
	case <-time.After(2 * time.Second):
		t.Fatal("sunucunun kapanması görülmedi")
	}
}

func TestViiperAttachFailureRemovesBus(t *testing.T) {
	f := newFakeViiper(t)
	f.addErr = true
	if _, err := f.backend().Open(context.Background()); err == nil || !strings.Contains(err.Error(), "409") {
		t.Fatalf("hata bekleniyordu: %v", err)
	}
	if !strings.HasSuffix(f.seen(), "bus/remove 0") {
		t.Fatalf("veri yolu kaldı: %s", f.seen())
	}
}

func TestViiperProbe(t *testing.T) {
	ctx := context.Background()
	t.Run("ağa açık", func(t *testing.T) {
		f := newFakeViiper(t)
		b := f.backend()
		b.LocalIPs = func() []net.IP { return []net.IP{net.IPv4(127, 0, 0, 1)} } // ulaşılabilen adres
		if err := b.Probe(ctx); !errors.Is(err, ErrExposed) {
			t.Fatal(err)
		}
	})
	t.Run("yerel olmayan adres", func(t *testing.T) {
		b := &Viiper{Ensure: func(context.Context) (ViiperServer, error) {
			return ViiperServer{API: "192.168.1.5:3242", USB: "127.0.0.1:1"}, nil
		}}
		if b.Probe(ctx) == nil {
			t.Fatal("yerel olmayan adres kabul edildi")
		}
	})
	t.Run("başka sunucu", func(t *testing.T) {
		f := newFakeViiper(t)
		f.ping = `{"server":"x"}`
		if f.backend().Probe(ctx) == nil {
			t.Fatal("başka sunucu kabul edildi")
		}
	})
	t.Run("yanıtsız", func(t *testing.T) {
		f := newFakeViiper(t)
		f.mute = true
		c, cancel := context.WithTimeout(ctx, 100*time.Millisecond)
		defer cancel()
		start := time.Now()
		if f.backend().Probe(c) == nil || time.Since(start) > 2*time.Second {
			t.Fatal("yanıtsız sunucu bekletti")
		}
	})
}
