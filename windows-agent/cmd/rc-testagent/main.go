// rc-testagent, ajanı Windows servisi olmadan, geçerli kullanıcının bir klasöründe çalıştıran
// GELİŞTİRME aracıdır (rc_core birlikte çalışma testleri). Kurulum paketine girmez.
//
//	rc-testagent --data <klasör> [--host 127.0.0.1] [--port 0] [--admin-port 0] [--auto-approve] [--mdns] [--fs-root <klasör>]
//
// Dosya erişimi yalnız --fs-root altındadır; verilmezse dosya yetenekleri kapalıdır.
//
// Hazır olunca stdout'a tek satır JSON yazar:
// {port, adminPort, fingerprint, deviceId, deviceName, code, qrSecret, adminToken}.
// stdin kapanınca veya Ctrl+C ile durur.
package main

import (
	"context"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"log/slog"
	"os"
	"os/signal"
	"strconv"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/agent"
	"remotecontrol/windows-agent/internal/secdir"
)

func main() {
	data := flag.String("data", "", "veri klasörü (zorunlu)")
	host := flag.String("host", "127.0.0.1", "dış kanalın dinleyeceği adres (0.0.0.0 güvenlik duvarı izni ister)")
	port := flag.Int("port", 0, "dış kanal portu (0: rastgele)")
	adminPort := flag.Int("admin-port", 0, "yönetim kanalı portu (0: rastgele)")
	autoApprove := flag.Bool("auto-approve", false, "SAS eşleştirmelerini PC adına otomatik onayla")
	mdns := flag.Bool("mdns", false, "mDNS ile duyur")
	fsRoot := flag.String("fs-root", "", "dosya erişimine izin verilen tek kök (boşsa dosya erişimi kapalı)")
	flag.Parse()
	if *data == "" {
		fmt.Fprintln(os.Stderr, "--data gerekli")
		os.Exit(2)
	}
	u, err := windows.GetCurrentProcessToken().GetTokenUser()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	sid := u.User.Sid
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	go func() { io.Copy(io.Discard, os.Stdin); cancel() }()

	log := slog.New(slog.NewTextHandler(os.Stderr, nil))
	err = agent.Run(ctx, log, agent.Options{
		DataDir:     *data,
		SecDir:      secdir.Options{AllowedOwners: []*windows.SID{sid}, ExtraSDDL: "(A;OICI;FA;;;" + sid.String() + ")"},
		ListenAddr:  *host + ":" + strconv.Itoa(*port),
		AdminAddr:   "127.0.0.1:" + strconv.Itoa(*adminPort),
		DisableMDNS: !*mdns,
		DryRunPower: true, // test ajanı PC'yi asla gerçekten kapatmaz
		DisableFS:   *fsRoot == "",
		FSAllowed:   allowed(*fsRoot),
		OnReady: func(r agent.Ready) {
			o, err := r.Pairing.Start()
			if err != nil {
				fmt.Fprintln(os.Stderr, err)
				cancel()
				return
			}
			line, _ := json.Marshal(map[string]any{
				"port": r.Port, "adminPort": r.AdminPort, "fingerprint": r.Identity.FingerprintHex(),
				"deviceId": r.Identity.DeviceID, "deviceName": r.Identity.DeviceName,
				"code": o.Code, "qrSecret": o.QRSecret, "adminToken": r.AdminToken,
			})
			fmt.Println(string(line))
			if *autoApprove {
				go func() {
					t := time.NewTicker(50 * time.Millisecond)
					defer t.Stop()
					for {
						select {
						case <-ctx.Done():
							return
						case <-t.C:
							_ = r.Pairing.Decide(true) // SAS gösterilene kadar ErrBadState döner
						}
					}
				}()
			}
		},
	})
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func allowed(root string) []string {
	if root == "" {
		return nil
	}
	return []string{root}
}
