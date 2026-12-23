package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/paths"
	"remotecontrol/windows-agent/internal/screen/capture"
	"remotecontrol/windows-agent/internal/screen/input"
	"remotecontrol/windows-agent/internal/screenhelper"
	"remotecontrol/windows-agent/internal/version"
)

// runScreen, ekran yardımcısıdır (ADR-0028): kontrol ve medya borularına bağlanır, kontrol
// borusu kapanınca basılı tuşları bırakır, FFmpeg'i durdurur ve çıkar.
func runScreen(pipe, media string) int {
	logDir, err := paths.LogDir()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	log, closer, err := logging.Open(filepath.Join(logDir, "screen.log"))
	if err != nil {
		fmt.Fprintln(os.Stderr, "log açılamadı:", err)
		return 1
	}
	defer closer.Close()

	if err := input.SetDPIAware(); err != nil {
		log.Warn("DPI farkındalığı ayarlanamadı", "err", err)
	}
	screenhelper.KeepDisplayOn()

	conn, err := ipc.Dial(pipe, ipc.ServerInSession0)
	if err != nil {
		log.Error("kontrol borusu", "err", err)
		return 1
	}
	defer conn.Close()
	mw, err := ipc.DialMedia(media, ipc.ServerInSession0)
	if err != nil {
		log.Error("medya borusu", "err", err)
		return 1
	}
	defer mw.Close()

	self, err := os.Executable()
	if err != nil {
		log.Error("exe yolu", "err", err)
		return 1
	}
	runner := &capture.Runner{
		Exe:   filepath.Join(filepath.Dir(self), "ffmpeg.exe"),
		Start: capture.WindowsStarter(log),
		OnEvent: func(name string, data any) {
			if err := mw.WriteEvent(name, data); err != nil {
				log.Warn("olay yazılamadı", "event", name, "err", err)
			}
		},
	}
	runner.OnFallback = func() {
		log.Warn("Windows hızlı yakalamayı reddediyor; yedek yakalamaya (GDI) geçildi")
	}
	td := &screenhelper.ThreadDesktop{}
	h := screenhelper.New(screenhelper.Deps{
		Capture:       screenhelper.RunnerCapturer{R: runner},
		Desktops:      &screenhelper.WinDesktops{},
		Gate:          screenhelper.WinGate{},
		Injector:      input.SendInputInjector{},
		Media:         mw,
		Monitors:      screenhelper.DXGIMonitors,
		SwitchDesktop: td.Switch,
		Wake:          screenhelper.WakeDisplay,
		Diagnose:      screenhelper.DisplayDiagnostics,
		Cursor:        screenhelper.PhysicalCursor,
		Log:           log,
	})

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() {
		err := conn.Serve(ctx, h.Handle)
		log.Info("kontrol borusu kapandı", "err", err)
		cancel()
	}()
	log.Info("ekran yardımcısı başladı", "version", version.Version)
	_ = h.Run(ctx)
	log.Info("ekran yardımcısı duruyor")
	return 0
}
