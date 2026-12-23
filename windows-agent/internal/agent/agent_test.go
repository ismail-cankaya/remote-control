package agent

import (
	"context"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"testing"
	"time"

	"github.com/coder/websocket"
	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/power"
	"remotecontrol/windows-agent/internal/secdir"
)

func testSecDir(t *testing.T) secdir.Options {
	u, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		t.Fatal(err)
	}
	return secdir.Options{AllowedOwners: []*windows.SID{u.User.Sid}, ExtraSDDL: "(A;OICI;FA;;;" + u.User.Sid.String() + ")"}
}

var quiet = slog.New(slog.NewTextHandler(io.Discard, nil))

func TestAgentRunStartsAndStops(t *testing.T) {
	ready := make(chan Ready, 1)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan error, 1)
	go func() {
		done <- Run(ctx, quiet, Options{
			DataDir: t.TempDir() + `\RemoteControl`, SecDir: testSecDir(t), DryRunPower: true,
			ListenAddr: "127.0.0.1:0", AdminAddr: "127.0.0.1:0", DisableMDNS: true, DisableBluetooth: true,
			OnReady: func(r Ready) { ready <- r },
		})
	}()
	var r Ready
	select {
	case r = <-ready:
	case err := <-done:
		t.Fatalf("Run erken döndü: %v", err)
	case <-time.After(10 * time.Second):
		t.Fatal("ajan hazır olmadı")
	}
	if r.Port == 0 || r.AdminPort == 0 || len(r.AdminToken) != 43 || r.Identity == nil {
		t.Fatalf("Ready = %+v", r)
	}

	// Dış kanal: sabitlenmiş TLS ile bağlanılır.
	fp := r.Identity.Fingerprint
	hc := &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{InsecureSkipVerify: true,
		VerifyPeerCertificate: func(raw [][]byte, _ [][]*x509.Certificate) error {
			if sha256.Sum256(raw[0]) != fp {
				return errors.New("parmak izi")
			}
			return nil
		}}}}
	dctx, dcancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer dcancel()
	ws, _, err := websocket.Dial(dctx, fmt.Sprintf("wss://127.0.0.1:%d/ws", r.Port), &websocket.DialOptions{HTTPClient: hc})
	if err != nil {
		t.Fatalf("dış kanal: %v", err)
	}
	// Yönetim kanalı token'sız 401.
	resp, err := http.Get(fmt.Sprintf("http://127.0.0.1:%d/admin", r.AdminPort))
	if err != nil || resp.StatusCode != http.StatusUnauthorized {
		t.Fatalf("yönetim kanalı token'sız: %v %v", resp, err)
	}

	cancel()
	select {
	case err := <-done:
		if err != nil {
			t.Fatalf("Run = %v", err)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("ajan 5 sn içinde durmadı")
	}
	// Açık WebSocket bağlantısı da kapanmış olmalı.
	rctx, rcancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer rcancel()
	if _, _, err := ws.Read(rctx); err == nil {
		t.Fatal("açık bağlantı kapanmadı")
	}
	if c, err := net.DialTimeout("tcp", fmt.Sprintf("127.0.0.1:%d", r.Port), time.Second); err == nil {
		c.Close()
		t.Fatal("dinleyici kapanmadı")
	}
}

func TestAgentRejectsNonLoopbackAdmin(t *testing.T) {
	err := Run(context.Background(), quiet, Options{
		DataDir: t.TempDir() + `\RemoteControl`, SecDir: testSecDir(t),
		ListenAddr: "127.0.0.1:0", AdminAddr: "0.0.0.0:0", DisableMDNS: true, DisableBluetooth: true,
	})
	if err == nil {
		t.Fatal("yönetim kanalı loopback dışına bağlanmamalı")
	}
}

func TestOSVersionNotEmpty(t *testing.T) {
	if v := OSVersion(); v == "" || v == "Windows" {
		t.Fatalf("OSVersion = %q", v)
	}
}

func TestDryRunPowerNeverUsesWindowsOS(t *testing.T) {
	if _, ok := (Options{DryRunPower: true}).powerOS(quiet).(power.DryRunOS); !ok {
		t.Fatal("DryRunPower açıkken gerçek güç katmanı seçildi")
	}
	if _, ok := (Options{}).powerOS(quiet).(power.WindowsOS); !ok {
		t.Fatal("üretimde WindowsOS bekleniyordu")
	}
}
