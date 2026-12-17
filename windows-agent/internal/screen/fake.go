package screen

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"sync"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
)

// Sahte ekran yardımcısı: yalnız rc-testagent --screen-fake (birlikte çalışma testleri) içindir.
// Gerçek Stream ile sentetik H.264 NAL döngüsü yayınlar; SYSTEM, FFmpeg ve giriş yoktur.

// FakePassword, sahte doğrulayıcının kabul ettiği paroladır.
const FakePassword = "test-parola"

// NewFakeManager sahte başlatıcı, doğrulayıcı ve kullanıcı yardımcısıyla yönetici kurar.
func NewFakeManager(method func() string, log *slog.Logger) *Manager {
	return NewManager(ManagerDeps{
		Launcher:        devLauncher{},
		Available:       func() bool { return true },
		ConsoleSession:  func() (uint32, bool) { return 1, true },
		UserHelper:      func() UserHelper { return devUser{} },
		ElevationMethod: method,
		Verifier:        devVerifier{},
		ConsoleUser:     func(uint32) (string, error) { return `TEST\kullanıcı`, nil },
		Log:             log,
	})
}

type devVerifier struct{}

func (devVerifier) Verify(_, password string) error {
	if password != FakePassword {
		return errors.New("parola yanlış")
	}
	return nil
}

// devUser: gösterge yok, soru hep onaylanır.
type devUser struct{}

func (devUser) Call(_ context.Context, method string, _ any) (json.RawMessage, error) {
	switch method {
	case "screen.confirm":
		return json.RawMessage(`{"approved":true}`), nil
	case "screen.monitors":
		return json.RawMessage(devMonitors), nil
	}
	return json.RawMessage(`{}`), nil
}

const devMonitors = `{"monitors":[{"index":0,"name":"FAKE1","x":0,"y":0,"width":1280,"height":720,"primary":true}]}`

type devLauncher struct{}

func (devLauncher) LaunchScreen(context.Context, uint32) (*Launched, error) {
	pr, pw := io.Pipe()
	p := &devProc{exit: make(chan struct{}), pw: pw}
	go p.loop(ipc.NewMediaWriter(pw))
	return &Launched{Control: p, Media: &devMedia{r: ipc.NewMediaReader(pr), c: pr}, Proc: p}, nil
}

type devMedia struct {
	r *ipc.MediaReader
	c io.Closer
}

func (m *devMedia) Next() (byte, []byte, error) { return m.r.Next() }
func (m *devMedia) Close() error                { return m.c.Close() }

type devProc struct {
	exit chan struct{}
	once sync.Once
	pw   *io.PipeWriter
}

func (p *devProc) PID() uint32 { return 1 }
func (p *devProc) Wait() error { <-p.exit; return nil }
func (p *devProc) Kill() error { p.quit(); return nil }
func (p *devProc) Close() error {
	p.quit()
	return nil
}
func (p *devProc) quit() {
	p.once.Do(func() {
		close(p.exit)
		_ = p.pw.Close()
	})
}

func (p *devProc) Call(_ context.Context, method string, _ any) (json.RawMessage, error) {
	switch method {
	case "screen.configure":
		return json.RawMessage(`{"encoder":"fake","width":1280,"height":720}`), nil
	case "screen.monitors":
		return json.RawMessage(devMonitors), nil
	}
	return json.RawMessage(`{}`), nil
}

func (p *devProc) Notify(string, any) error { return nil }

// loop 30 fps sentetik kare yazar: her saniye SPS+PPS+IDR, arada P dilimi.
func (p *devProc) loop(w *ipc.MediaWriter) {
	t := time.NewTicker(FrameDuration)
	defer t.Stop()
	sps := []byte{0, 0, 0, 1, 0x67, 0x42, 0xe0, 0x1f, 0xda, 0x01, 0x40, 0x16, 0xe8}
	pps := []byte{0, 0, 0, 1, 0x68, 0xce, 0x3c, 0x80}
	for i := 0; ; i++ {
		select {
		case <-p.exit:
			return
		case <-t.C:
		}
		var f []byte
		if i%30 == 0 {
			f = append(append(append(f, sps...), pps...), 0, 0, 0, 1, 0x65, 0x88, 0x84, 0x00, 0x33, 0xff)
		} else {
			f = []byte{0, 0, 0, 1, 0x41, 0x9a, 0x02, byte(i), 0x11}
		}
		if err := w.WriteVideo(f); err != nil {
			return
		}
	}
}
