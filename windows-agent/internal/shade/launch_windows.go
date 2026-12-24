//go:build windows

package shade

import (
	"context"
	"fmt"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/session"
)

// WindowsLaunch `rc-session --shade`'i SYSTEM belirteciyle başlatır; boruya yalnız SYSTEM
// bağlanabilir ve bağlantının başlatılan süreçten geldiği doğrulanır.
func WindowsLaunch(exe string) Launch {
	return func(ctx context.Context, id uint32) (*Launched, error) {
		name := ipc.RandomScreenName()
		l, err := ipc.ListenSystemOnly(name)
		if err != nil {
			return nil, fmt.Errorf("karartma borusu: %w", err)
		}
		defer l.Close()
		p, err := session.LaunchSystem(id, exe, []string{"--shade", "--pipe", name, "--lang", lang.Code()})
		if err != nil {
			return nil, err
		}
		actx, cancel := context.WithTimeout(ctx, session.AcceptTimeout)
		defer cancel()
		go func() { // süreç erken çıkarsa beklemeyi kes
			_ = p.Wait()
			cancel()
		}()
		c, err := l.Accept(actx, p.PID())
		if err != nil {
			_ = p.Kill()
			return nil, fmt.Errorf("karartma süreci bağlanmadı: %w", err)
		}
		return &Launched{Conn: c, Kill: p.Kill}, nil
	}
}
