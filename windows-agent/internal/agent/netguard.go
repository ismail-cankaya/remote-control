package agent

import (
	"context"
	"io"
	"log/slog"
	"net"
	"path/filepath"

	"remotecontrol/windows-agent/internal/netguard"
	"remotecontrol/windows-agent/internal/server"
	"remotecontrol/windows-agent/internal/store"
)

// netguardOptions Güvenlik ağı köprüsünü bu bilgisayara bağlar (ADR-0085).
func netguardOptions(opt Options, st *store.PairedStore, b server.BalanceService, alert func([]string, string), changed func([]string), log *slog.Logger) netguard.Options {
	o := netguard.Options{
		Dial: netguard.Dial, Installed: netguard.Installed, Changed: changed, Alert: alert, Log: log,
		File: filepath.Join(opt.DataDir, "netguard.json"),
		Paired: func() (out []netguard.Device) {
			for _, d := range st.List() {
				out = append(out, netguard.Device{ID: d.ClientID, Name: d.Name})
			}
			return out
		},
	}
	if b != nil {
		o.People = server.NetguardPeople(b)
	}
	if opt.NetguardAddr != "" {
		o.Installed = func() bool { return true }
		o.Dial = func(ctx context.Context) (io.ReadWriteCloser, error) {
			var d net.Dialer
			return d.DialContext(ctx, "tcp", opt.NetguardAddr)
		}
	}
	return o
}
