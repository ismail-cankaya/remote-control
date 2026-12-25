// rc-session, servisin kullanıcı oturumunda başlattığı yardımcıdır: kilit,
// oturumu kapatma, ses, medya tuşları, uygulamalar, pencereler ve pano (ADR-0005, ADR-0020, ADR-0037, ADR-0038).
// Servis boruyu oluşturur ve adını --pipe ile verir; boru kapanınca çıkar.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"os/user"
	"path/filepath"
	"strings"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/clipboard"
	"remotecontrol/windows-agent/internal/helper"
	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/lang"
	"remotecontrol/windows-agent/internal/logging"
	"remotecontrol/windows-agent/internal/screen/input"
	"remotecontrol/windows-agent/internal/screenhelper"
	"remotecontrol/windows-agent/internal/version"
)

func main() {
	showVersion := flag.Bool("version", false, "sürümü yazdır ve çık")
	pipe := flag.String("pipe", "", "servisin verdiği boru adı")
	screen := flag.Bool("screen", false, "ekran yardımcısı kipi (SYSTEM belirteciyle, servis başlatır)")
	shade := flag.Bool("shade", false, "karartma kipi (SYSTEM belirteciyle, servis başlatır)")
	media := flag.String("media", "", "ekran yardımcısı medya borusu adı")
	language := flag.String("lang", lang.Turkish, "gösterilen yazıların dili (tr, en)")
	flag.Parse()
	lang.Set(*language)

	if *showVersion {
		fmt.Println("rc-session " + version.Version)
		return
	}
	if *screen {
		if !strings.HasPrefix(*pipe, ipc.ScreenPipePrefix) || strings.HasPrefix(*pipe, ipc.MediaPipePrefix) ||
			!strings.HasPrefix(*media, ipc.MediaPipePrefix) || !screenhelper.IsSystem() {
			fmt.Fprintln(os.Stderr, "ekran yardımcısı servis tarafından SYSTEM belirteciyle --pipe ve --media ile başlatılır")
			os.Exit(2)
		}
		os.Exit(runScreen(*pipe, *media))
	}
	if *shade {
		if !strings.HasPrefix(*pipe, ipc.ScreenPipePrefix) || strings.HasPrefix(*pipe, ipc.MediaPipePrefix) || !screenhelper.IsSystem() {
			fmt.Fprintln(os.Stderr, "karartma servis tarafından SYSTEM belirteciyle --pipe ile başlatılır")
			os.Exit(2)
		}
		os.Exit(runShade(*pipe))
	}
	if !strings.HasPrefix(*pipe, `\\.\pipe\rcontrol-session-`) {
		fmt.Fprintln(os.Stderr, "rc-session servis tarafından --pipe ile başlatılır")
		os.Exit(2)
	}
	os.Exit(run(*pipe))
}

func run(pipe string) int {
	logPath := filepath.Join(os.Getenv("LOCALAPPDATA"), "RemoteControl", "session.log")
	log, closer, err := logging.Open(logPath)
	if err != nil {
		fmt.Fprintln(os.Stderr, "log açılamadı:", err)
		return 1
	}
	defer closer.Close()

	var sessionID uint32
	_ = windows.ProcessIdToSessionId(windows.GetCurrentProcessId(), &sessionID)
	userName := ""
	if u, err := user.Current(); err == nil {
		userName = u.Username
		if i := strings.LastIndex(userName, `\`); i >= 0 {
			userName = userName[i+1:]
		}
	}

	// Fiziksel piksel: screen.monitors koordinatları ve gösterge boyutu DPI'dan bağımsız olsun.
	if err := input.SetDPIAware(); err != nil {
		log.Warn("DPI farkındalığı ayarlanamadı", "err", err)
	}
	ops := helper.NewWindowsOps()
	defer ops.Close()
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()

	log.Info("rc-session başladı", "version", version.Version, "session", sessionID, "user", userName)
	installed := helper.NewWindowsApps(log)
	h := helper.WithApps(installed, log, helper.WithLanguage(helper.Handler(ops, sessionID, userName)))
	changes := clipboard.NewChanges()
	go func() {
		if err := clipboard.Watch(ctx, changes); err != nil && ctx.Err() == nil {
			log.Warn("pano izlenemiyor; kopyalananlar kendiliğinden aktarılmaz", "err", err)
		}
	}()
	h = helper.WithClipboard(clipboard.New(), changes, log, h)
	h = helper.WithAudioStream(ops, helper.CaptureLoopback, log, h)
	remoteInput := helper.NewRemoteInput(input.SendInputInjector{}, log)
	defer remoteInput.Close()
	h = helper.WithRemoteInput(remoteInput, h)
	media := helper.NewWindowsMedia()
	defer media.Close()
	h = helper.WithMedia(media, log, h)
	h = helper.WithPointer(&helper.Pointer{}, log, h)
	h = helper.WithGamepad(&helper.WindowsViiper{Log: log}, log, h)
	messages := helper.NewMessageNotifier(log)
	defer messages.Close()
	h = helper.WithMessages(messages, log, h)
	h = helper.WithSupport(&helper.WindowsSupport{Notifier: messages}, log, h)
	h = helper.WithBalance(&helper.WindowsBalance{Ops: ops, WindowsApps: installed}, log, h)
	reopenAfterUpdate(sessionID, log)
	err = helper.Run(ctx, pipe, h, ipc.ServerInSession0)
	log.Info("rc-session duruyor", "err", err)
	if err != nil && ctx.Err() == nil && !isPipeClosed(err) {
		return 1
	}
	return 0
}

// isPipeClosed: servis boruyu kapattı (normal çıkış).
func isPipeClosed(err error) bool {
	return errors.Is(err, io.EOF) || errors.Is(err, io.ErrUnexpectedEOF) || errors.Is(err, os.ErrClosed)
}
