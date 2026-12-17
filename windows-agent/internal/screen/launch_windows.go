//go:build windows

package screen

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/session"
)

// AcceptTimeout, başlatılan ekran yardımcısının borulara bağlanma sınırıdır.
const AcceptTimeout = 10 * time.Second

// WindowsLauncher, `rc-session --screen`'i SYSTEM belirteciyle başlatır (ADR-0028).
type WindowsLauncher struct {
	Exe string // rc-session.exe
	Log *slog.Logger
}

// LaunchScreen yalnız SYSTEM'e açık iki rastgele boru oluşturur, yardımcıyı başlatır ve
// her iki bağlantının yardımcının PID'inden geldiğini doğrular.
func (w *WindowsLauncher) LaunchScreen(ctx context.Context, sessionID uint32) (*Launched, error) {
	cname, mname := ipc.RandomScreenName(), ipc.RandomMediaName()
	cl, err := ipc.ListenSystemOnly(cname)
	if err != nil {
		return nil, fmt.Errorf("kontrol borusu: %w", err)
	}
	defer cl.Close()
	ml, err := ipc.ListenMedia(mname)
	if err != nil {
		return nil, fmt.Errorf("medya borusu: %w", err)
	}
	defer ml.Close()

	proc, err := session.LaunchSystem(sessionID, w.Exe, []string{"--screen", "--pipe", cname, "--media", mname})
	if err != nil {
		return nil, err
	}
	actx, cancel := context.WithTimeout(ctx, AcceptTimeout)
	defer cancel()
	go func() { // yardımcı erken çıkarsa beklemeyi kes
		_ = proc.Wait()
		cancel()
	}()
	conn, err := cl.Accept(actx, proc.PID())
	if err != nil {
		_ = proc.Kill()
		return nil, fmt.Errorf("ekran yardımcısı kontrol borusuna bağlanmadı: %w", err)
	}
	mr, err := ml.Accept(actx, proc.PID())
	if err != nil {
		_ = conn.Close()
		_ = proc.Kill()
		return nil, fmt.Errorf("ekran yardımcısı medya borusuna bağlanmadı: %w", err)
	}
	if w.Log != nil {
		w.Log.Info("ekran yardımcısı bağlandı", "pid", proc.PID(), "session", sessionID)
	}
	return &Launched{Control: conn, Media: mr, Proc: proc}, nil
}
