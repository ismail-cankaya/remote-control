package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/driversetup"
	"remotecontrol/windows-agent/internal/version"
)

// updateUnsupported: bu kopyada doğrulama anahtarı yok. Öteki çıkış kodları kurulumlarla ortaktır;
// 15 (guardMissing): yeni sürüm yok.
const updateUnsupported = 16

// finishDelay: kurulum paketi servisi başlattıktan sonra kendisi de kapanır; dosyası o zaman silinir.
const finishDelay = 2 * time.Minute

func updateExitCode(err error) int {
	if err != nil {
		switch driversetup.ReasonOf(err) {
		case driversetup.ReasonMissing, driversetup.ReasonDownload:
			return guardMissing
		case driversetup.ReasonUnsupported:
			return updateUnsupported
		}
	}
	return padExitCode(false, err)
}

func newUpdater() (*driversetup.Updater, error) {
	exe, err := os.Executable()
	if err != nil {
		return nil, err
	}
	return driversetup.NewUpdater(filepath.Dir(exe), driversetup.UpdateWindows, version.Version, driversetup.StartDetached), nil
}

func checkUpdate() int {
	u, err := newUpdater()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	return printJSON(u.CheckStatus(context.Background()))
}

func updateStatus() int {
	exe, err := os.Executable()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	return printJSON(driversetup.UpdateStatus{
		Current: version.Version, Running: driversetup.UpdateWindows.Running(),
		UpdateProgress: driversetup.ReadUpdate(filepath.Dir(exe)),
	})
}

func printJSON(v any) int {
	if err := json.NewEncoder(os.Stdout).Encode(v); err != nil {
		return 1
	}
	return 0
}

func installUpdate() int {
	if !windows.GetCurrentProcessToken().IsElevated() {
		fmt.Fprintln(os.Stderr, "Bu komut yönetici olarak çalıştırılmalı")
		return 5
	}
	u, err := newUpdater()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Program yolu bulunamadı:", err)
		return 1
	}
	var session uint32
	if err := windows.ProcessIdToSessionId(windows.GetCurrentProcessId(), &session); err != nil {
		fmt.Fprintln(os.Stderr, "Oturum bulunamadı:", err)
		return 1
	}
	err = u.Install(context.Background(), session)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Güncelleme kurulamadı:", err)
	} else {
		fmt.Println("Kurulum başladı; uygulama bitince yeniden açılır.")
	}
	return updateExitCode(err)
}

// finishUpdate, servis bir güncellemeden sonra başladıysa sonucunu yazar ve paketi siler.
func finishUpdate(ctx context.Context) {
	exe, err := os.Executable()
	if err != nil {
		return
	}
	select {
	case <-ctx.Done():
	case <-time.After(finishDelay):
		driversetup.FinishUpdate(filepath.Dir(exe), version.Version)
	}
}
