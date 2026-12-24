package main

import (
	"context"
	"fmt"
	"os"
	"path/filepath"

	"remotecontrol/windows-agent/internal/helper"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/paths"
	"remotecontrol/windows-agent/internal/screen/input"
	"remotecontrol/windows-agent/internal/version"
)

// runShade, süresi dolan ekranı karartan süreçtir (ADR-0069). Boru kapanınca çıkar ve ekran açılır.
func runShade(pipe string) int {
	logDir, err := paths.LogDir()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	log, closer, err := logging.Open(filepath.Join(logDir, "shade.log"))
	if err != nil {
		fmt.Fprintln(os.Stderr, "log açılamadı:", err)
		return 1
	}
	defer closer.Close()
	if err := input.SetDPIAware(); err != nil {
		log.Warn("DPI farkındalığı ayarlanamadı", "err", err)
	}
	conn, err := ipc.Dial(pipe, ipc.ServerInSession0)
	if err != nil {
		log.Error("karartma borusu", "err", err)
		return 1
	}
	defer conn.Close()
	log.Info("karartma süreci başladı", "version", version.Version)
	err = conn.Serve(context.Background(), helper.ShadeHandler(helper.NewWindowsShade(log), log))
	log.Info("karartma süreci duruyor", "err", err)
	return 0
}
