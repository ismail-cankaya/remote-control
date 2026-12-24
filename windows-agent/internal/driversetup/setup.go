// Package driversetup, oyun kolunun ihtiyaç duyduğu iki programı (usbip-win2 sürücüsü ve VIIPER
// sunucusu) resmî sürüm adreslerinden indirir, denetler ve kurar (ADR-0044). Yalnız bu PC'de,
// yönetici haklarıyla çalışan `rc-service install-gamepad-driver` çağırır; ağdan başlatılamaz.
// Güvenlik ağı motorunu da aynı yolla kurar (guard.go, ADR-0088).
package driversetup

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

// Package, sürümü ve özeti sabit bir indirmedir. Sürüm yükseltmek için ikisi birlikte değişir.
type Package struct {
	Version string
	URL     string
	SHA256  string
}

// Özetler GitHub'ın sürüm sayfalarında yazanlardır (22 Aralık 2026).
var (
	Usbip = Package{
		Version: "0.9.8.1",
		URL:     "https://github.com/vadimgrn/usbip-win2/releases/download/v.0.9.8.1/USBip-0.9.8.1-x64.exe",
		SHA256:  "38cad6d4432b52d5bb9409d9ad03b72fdffc4ada4cd3a48fbeca1a2752a8518a",
	}
	Viiper = Package{
		Version: "0.10.1",
		URL:     "https://github.com/Alia5/VIIPER/releases/download/v0.10.1/viiper-windows-amd64.exe",
		SHA256:  "813509c17016934e0ed9349c4ff03ab1ad8ba23503aa8c3a9c1b4120f4abdd7f",
	}
)

const (
	// DirName, kurulum klasöründeki (Program Files) alt klasördür: yalnız yönetici yazabilir.
	DirName = "drivers"
	// ViiperExe, kurulan sunucunun adıdır.
	ViiperExe = "viiper.exe"

	statusFile   = "status.json"
	usbipSetup   = "usbip-setup.exe"
	viiperPart   = "viiper.part"
	maxDownload  = 200 << 20
	stallTimeout = 30 * time.Second
)

// Hata nedenleri; [ReasonOf] ile okunur, uygulama bunları Türkçe açıklar.
const (
	ReasonOffline   = "offline"   // sunucuya ulaşılamadı ya da bağlantı koptu
	ReasonDownload  = "download"  // sunucu dosyayı vermedi
	ReasonHash      = "hash"      // inen dosya beklenen dosya değil
	ReasonSignature = "signature" // dosyanın dijital imzası bozuk
	ReasonInstaller = "installer" // sürücünün kurulum programı hata verdi
	ReasonBusy      = "busy"      // başka bir kurulum sürüyor
	ReasonFailed    = "failed"    // dosya yazılamadı vb.
)

// Error, nedeni bilinen kurulum hatasıdır.
type Error struct {
	Reason string
	Err    error
}

func (e *Error) Error() string { return e.Reason + ": " + e.Err.Error() }
func (e *Error) Unwrap() error { return e.Err }

func fail(reason string, format string, args ...any) error {
	return &Error{reason, fmt.Errorf(format, args...)}
}

// ReasonOf hatanın nedenidir; bilinmiyorsa [ReasonFailed].
func ReasonOf(err error) string {
	var e *Error
	if errors.As(err, &e) {
		return e.Reason
	}
	return ReasonFailed
}

// Adımlar ([Progress.Step]).
const (
	StepDownload = "download"
	StepInstall  = "install"
	StepDone     = "done"
	StepFailed   = "failed"
)

// Progress, süren ya da son kurulumun durumudur (status.json).
type Progress struct {
	Step    string `json:"step"`
	Percent int    `json:"percent"` // StepDownload: iki indirmenin toplamı
	Reason  string `json:"reason,omitempty"`
	// RestartSince: sürücü bu zamanda (Unix sn) kuruldu; o zamandan beri PC yeniden
	// başlatılmadıysa yeniden başlatma gerekir.
	RestartSince int64 `json:"restartSince,omitempty"`
}

// Platform, işletim sistemi işleridir (Windows; testlerde sahtesi).
type Platform interface {
	// Lock aynı anda tek kurulum olmasını sağlar; alınamazsa ok false.
	Lock() (release func(), ok bool)
	// UsbipVersion kurulu sürücünün sürümüdür; kurulu değilse boş.
	UsbipVersion() string
	// CheckSignature imzası bozuk dosyada hata verir. İmzasız dosya kabul edilir: dosyanın
	// doğruluğunu sabit özet kanıtlar.
	CheckSignature(path string) error
	// Run programı çalıştırır, bitmesini bekler ve çıkış kodunu döner.
	Run(path string, args ...string) (int, error)
}

// Installer kurulumu yapar.
type Installer struct {
	Dir           string
	OS            Platform
	Client        *http.Client // nil: yalnız https izleyen istemci
	Usbip, Viiper Package
	Now           func() time.Time
	stall         time.Duration
	last          Progress
}

// New, exeDir'deki (rc-service.exe'nin klasörü) kurulum için hazırlar.
func New(exeDir string, os Platform) *Installer {
	return &Installer{Dir: filepath.Join(exeDir, DirName), OS: os, Usbip: Usbip, Viiper: Viiper, Now: time.Now, stall: stallTimeout}
}

// Install eksik olanları kurar. Kurulu ve güncel olan yeniden indirilmez. restart: sürücü bu
// çağrıda kuruldu, PC yeniden başlatılmalı.
func (i *Installer) Install(ctx context.Context) (restart bool, err error) {
	release, ok := i.OS.Lock()
	if !ok {
		return false, fail(ReasonBusy, "kurulum zaten sürüyor")
	}
	defer release()
	if err := os.MkdirAll(i.Dir, 0o755); err != nil {
		return false, fail(ReasonFailed, "klasör: %w", err)
	}
	i.last, _ = readProgress(i.Dir) // önceki RestartSince korunur
	i.last.Reason = ""
	defer func() {
		os.Remove(i.path(usbipSetup))
		os.Remove(i.path(viiperPart))
		p := Progress{Step: StepDone, Percent: 100}
		if err != nil {
			p = Progress{Step: StepFailed, Reason: ReasonOf(err)}
		}
		i.report(p)
	}()

	needViiper := fileHash(i.path(ViiperExe)) != i.Viiper.SHA256
	needUsbip := older(i.OS.UsbipVersion(), i.Usbip.Version)
	// Sürücüye dokunmadan önce ikisi de inmiş ve denetlenmiş olur.
	parts, done := 0, 0
	for _, n := range []bool{needViiper, needUsbip} {
		if n {
			parts++
		}
	}
	get := func(p Package, name string) error {
		err := i.download(ctx, p, i.path(name), func(pct int) {
			i.report(Progress{Step: StepDownload, Percent: (done*100 + pct) / parts})
		})
		done++
		return err
	}
	if needViiper {
		if err := get(i.Viiper, viiperPart); err != nil {
			return false, err
		}
	}
	if needUsbip {
		if err := get(i.Usbip, usbipSetup); err != nil {
			return false, err
		}
	}
	i.report(Progress{Step: StepInstall})
	if needViiper {
		if err := os.Rename(i.path(viiperPart), i.path(ViiperExe)); err != nil {
			return false, fail(ReasonFailed, "VIIPER yerine konamadı: %w", err)
		}
	}
	if !needUsbip {
		return false, nil
	}
	// Inno Setup kurulumu. Yalnız sürücü ve istemcisi kurulur; PC kendiliğinden yeniden başlamaz.
	code, err := i.OS.Run(i.path(usbipSetup), "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-",
		"/COMPONENTS=main,client", "/LOG="+i.path("usbip-setup.log"))
	if err != nil {
		return false, fail(ReasonInstaller, "başlatılamadı: %w", err)
	}
	if code != 0 {
		return false, fail(ReasonInstaller, "çıkış kodu %d", code)
	}
	if i.OS.UsbipVersion() == "" {
		return false, fail(ReasonInstaller, "kurulum bitti ama sürücü görünmüyor")
	}
	i.last.RestartSince = i.Now().Unix()
	return true, nil
}

func (i *Installer) path(name string) string { return filepath.Join(i.Dir, name) }

func (i *Installer) download(ctx context.Context, p Package, target string, progress func(int)) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	watchdog := time.AfterFunc(i.stall, cancel) // veri gelmezse vazgeçilir
	defer watchdog.Stop()
	client := i.Client
	if client == nil {
		client = &http.Client{CheckRedirect: func(r *http.Request, via []*http.Request) error {
			if r.URL.Scheme != "https" || len(via) >= 10 {
				return errors.New("güvensiz yönlendirme")
			}
			return nil
		}}
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, p.URL, nil)
	if err != nil {
		return fail(ReasonDownload, "%w", err)
	}
	progress(0)
	res, err := client.Do(req)
	if err != nil {
		return fail(ReasonOffline, "%w", err)
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK {
		return fail(ReasonDownload, "sunucu yanıtı %d", res.StatusCode)
	}
	f, err := os.Create(target)
	if err != nil {
		return fail(ReasonFailed, "%w", err)
	}
	defer f.Close()
	sum := sha256.New()
	buf := make([]byte, 64<<10)
	var n int64
	shown := 0
	for {
		k, rerr := res.Body.Read(buf)
		if k > 0 {
			watchdog.Reset(i.stall)
			if n += int64(k); n > maxDownload {
				return fail(ReasonHash, "dosya beklenenden büyük")
			}
			sum.Write(buf[:k])
			if _, err := f.Write(buf[:k]); err != nil {
				return fail(ReasonFailed, "%w", err)
			}
			if res.ContentLength > 0 {
				if pct := int(n * 100 / res.ContentLength); pct > shown {
					shown = pct
					progress(pct)
				}
			}
		}
		if rerr == io.EOF {
			break
		}
		if rerr != nil {
			return fail(ReasonOffline, "indirme yarıda kaldı: %w", rerr)
		}
	}
	if got := hex.EncodeToString(sum.Sum(nil)); got != p.SHA256 {
		return fail(ReasonHash, "%s özeti %s, beklenen %s", filepath.Base(p.URL), got, p.SHA256)
	}
	if err := f.Close(); err != nil {
		return fail(ReasonFailed, "%w", err)
	}
	if err := i.OS.CheckSignature(target); err != nil {
		return fail(ReasonSignature, "%w", err)
	}
	return nil
}

// report ilerlemeyi yazar. Yazılamaması kurulumu durdurmaz.
func (i *Installer) report(p Progress) {
	p.RestartSince = i.last.RestartSince
	b, _ := json.Marshal(p)
	tmp := i.path(statusFile + ".tmp")
	if os.WriteFile(tmp, b, 0o644) == nil {
		_ = os.Rename(tmp, i.path(statusFile))
	}
}

func readProgress(dir string) (Progress, error) {
	var p Progress
	b, err := os.ReadFile(filepath.Join(dir, statusFile))
	if err == nil {
		err = json.Unmarshal(b, &p)
	}
	return p, err
}

func fileHash(path string) string {
	f, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return ""
	}
	return hex.EncodeToString(h.Sum(nil))
}

// older: have, want'tan eski ya da okunamıyor. Kullanıcının kurduğu daha yeni sürüm korunur.
func older(have, want string) bool {
	h, w := strings.Split(have, "."), strings.Split(want, ".")
	for k := range w {
		if k >= len(h) {
			return true
		}
		a, err := strconv.Atoi(h[k])
		b, _ := strconv.Atoi(w[k])
		if err != nil || a < b {
			return true
		}
		if a > b {
			return false
		}
	}
	return false
}

// Status, `rc-service gamepad-driver-status` çıktısıdır.
type Status struct {
	Installed bool `json:"installed"` // ikisi de kurulu
	Restart   bool `json:"restart"`   // yeniden başlatma bekleniyor
	Running   bool `json:"running"`
	Progress
}

// ReadStatus kurulu olanı ve son kurulumun sonucunu okur; yönetici gerekmez. boot, Windows'un
// açılış zamanıdır.
func ReadStatus(exeDir string, usbip string, running bool, boot time.Time) Status {
	dir := filepath.Join(exeDir, DirName)
	st, err := os.Stat(filepath.Join(dir, ViiperExe))
	p, _ := readProgress(dir)
	s := Status{Installed: err == nil && st.Mode().IsRegular() && usbip != "", Running: running, Progress: p}
	s.Restart = s.Installed && p.RestartSince > 0 && boot.Unix() < p.RestartSince
	return s
}
