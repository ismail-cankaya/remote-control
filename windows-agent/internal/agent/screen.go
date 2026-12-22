package agent

import (
	"log/slog"
	"os"
	"path/filepath"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/config"
	"remotecontrol/windows-agent/internal/sas"
	"remotecontrol/windows-agent/internal/screen"
	"remotecontrol/windows-agent/internal/session"
)

// sasSettings, Ctrl+Alt+Del iznini Windows ilkesiyle birlikte değiştirir (gerçek serviste).
type sasSettings struct {
	*config.Settings
	policy sas.Policy
}

func (s sasSettings) SetAllowSas(v bool) error { return sas.SetAllow(s.Settings, s.policy, v) }

// newScreenManager ekran yayını yöneticisini kurar: ekran yardımcısı rc-session.exe,
// FFmpeg onunla aynı klasörde (ffmpeg.exe yoksa screen.* "unsupported").
func newScreenManager(helperExe string, sess *session.Manager, settings *config.Settings, log *slog.Logger) *screen.Manager {
	ffmpeg := filepath.Join(filepath.Dir(helperExe), "ffmpeg.exe")
	return screen.NewManager(screen.ManagerDeps{
		Launcher: &screen.WindowsLauncher{Exe: helperExe, Log: log},
		Available: func() bool {
			st, err := os.Stat(ffmpeg)
			return err == nil && st.Mode().IsRegular()
		},
		ConsoleSession: func() (uint32, bool) {
			id := windows.WTSGetActiveConsoleSessionId()
			return id, id != 0xFFFFFFFF
		},
		UserHelper: func() screen.UserHelper {
			if h := sess.Helper(); h != nil {
				return h
			}
			return nil
		},
		ElevationMethod:      settings.ElevationMethod,
		AllowHiddenIndicator: settings.AllowHiddenIndicator,
		AllowSas:             settings.AllowSas,
		SendSas:              sas.Send,
		Verifier:             screen.LogonVerifier{},
		ConsoleUser:          screen.ConsoleUser,
		Log:                  log,
	})
}
