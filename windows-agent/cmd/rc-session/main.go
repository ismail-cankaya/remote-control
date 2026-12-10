// rc-session, servis tarafından kullanıcı oturumunda başlatılan yardımcıdır
// (ekran, giriş, ses, tepsi simgesi). Faz 0'da yalnızca sürüm bilgisini verir; asıl iş Faz 2'de.
package main

import (
	"flag"
	"fmt"

	"remotecontrol/windows-agent/internal/version"
)

func main() {
	showVersion := flag.Bool("version", false, "sürümü yazdır ve çık")
	flag.Parse()

	if *showVersion {
		fmt.Println("rc-session " + version.Version)
		return
	}
	fmt.Println("rc-session: henüz uygulanmadı (Faz 2)")
}
