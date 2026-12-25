package driversetup

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

// Uygulamanın kendi güncellemesi (ADR-0094). Yeni sürümün bildirimi (update.json) sürüm APK'sının
// anahtarıyla imzalıdır; kurulum paketi ancak özeti o bildirimdekiyle aynıysa çalıştırılır.

// releaseKey, APK imza anahtarının açık yarısıdır (base64 SPKI). `scripts/build.ps1` derlerken
// verir; boşsa bu kopya güncellemeyi doğrulayamaz ve kurmaz.
var releaseKey string

const (
	// UpdateDirName kurulum klasöründeki alt klasördür: yalnız yönetici yazabilir.
	UpdateDirName = "update"

	releasesURL = "https://github.com/ismail-cankaya/remote-control/releases/"
	updateApp   = "remote-control"
	maxManifest = 256 << 10
	// ReopenWithin: kurulum başladıktan sonra bu süre içinde uygulama yeniden açılır.
	ReopenWithin = 15 * time.Minute
)

const (
	ReasonMissing     = "missing"     // yayımlanmış sürüm yok
	ReasonUnsupported = "unsupported" // bu kopyada doğrulama anahtarı yok
)

var versionPattern = regexp.MustCompile(`^\d{1,4}\.\d{1,4}\.\d{1,4}$`)

// UpdateFile bildirimdeki bir dosyadır; adı ve adresi sürümden çıkar.
type UpdateFile struct {
	Size   int64  `json:"size"`
	SHA256 string `json:"sha256"`
}

// Manifest imzası doğrulanmış sürüm bildirimidir.
type Manifest struct {
	App     string            `json:"app"`
	Version string            `json:"version"`
	Windows *UpdateFile       `json:"windows"`
	Notes   map[string]string `json:"notes"` // dil → yenilikler
}

// ParseManifest imzayı denetler, sonra içeriği okur.
func ParseManifest(raw []byte, key *rsa.PublicKey) (*Manifest, error) {
	var env struct {
		Manifest  string `json:"manifest"`
		Signature string `json:"signature"`
	}
	if err := json.Unmarshal(raw, &env); err != nil {
		return nil, fail(ReasonSignature, "bildirim okunamadı: %w", err)
	}
	sig, err := base64.StdEncoding.DecodeString(env.Signature)
	if err != nil {
		return nil, fail(ReasonSignature, "imza okunamadı: %w", err)
	}
	sum := sha256.Sum256([]byte(env.Manifest))
	if err := rsa.VerifyPKCS1v15(key, crypto.SHA256, sum[:], sig); err != nil {
		return nil, fail(ReasonSignature, "bildirimin imzası: %w", err)
	}
	var m Manifest
	if err := json.Unmarshal([]byte(env.Manifest), &m); err != nil {
		return nil, fail(ReasonSignature, "bildirim: %w", err)
	}
	if m.App != updateApp || !versionPattern.MatchString(m.Version) {
		return nil, fail(ReasonSignature, "bildirim başka bir uygulamanın ya da sürümü bozuk")
	}
	return &m, nil
}

func parseReleaseKey(b64 string) (*rsa.PublicKey, error) {
	if b64 == "" {
		return nil, fail(ReasonUnsupported, "derlemede doğrulama anahtarı yok")
	}
	der, err := base64.StdEncoding.DecodeString(b64)
	if err != nil {
		return nil, fail(ReasonUnsupported, "doğrulama anahtarı: %w", err)
	}
	k, err := x509.ParsePKIXPublicKey(der)
	if err != nil {
		return nil, fail(ReasonUnsupported, "doğrulama anahtarı: %w", err)
	}
	r, ok := k.(*rsa.PublicKey)
	if !ok || r.N.BitLen() < 2048 {
		return nil, fail(ReasonUnsupported, "doğrulama anahtarı RSA (en az 2048 bit) olmalı")
	}
	return r, nil
}

// Updater yeni sürümü sorar, indirir, denetler ve kurulum paketini başlatır.
type Updater struct {
	*Installer
	Current string
	Key     string // base64 SPKI
	Base    string // sürüm sayfasının adresi, "/" ile biter
	// Start paketi başlatır ve beklemez: paket bu programın dosyasını değiştirir.
	Start func(path string, args ...string) error
}

// NewUpdater, exeDir'deki (rc-service.exe'nin klasörü) kurulum için hazırlar.
func NewUpdater(exeDir string, os Platform, current string, start func(string, ...string) error) *Updater {
	i := &Installer{Dir: filepath.Join(exeDir, UpdateDirName), OS: os, Now: time.Now, stall: stallTimeout}
	return &Updater{Installer: i, Current: current, Key: releaseKey, Base: releasesURL, Start: start}
}

// Check yayımlanmış son sürümü sorar. Kuruludan yeni olmayabilir ([Updater.Newer]).
func (u *Updater) Check(ctx context.Context) (*Manifest, error) {
	key, err := parseReleaseKey(u.Key)
	if err != nil {
		return nil, err
	}
	ctx, cancel := context.WithTimeout(ctx, u.stall)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u.Base+"latest/download/update.json", nil)
	if err != nil {
		return nil, fail(ReasonFailed, "%w", err)
	}
	res, err := u.client().Do(req)
	if err != nil {
		return nil, fail(ReasonOffline, "%w", err)
	}
	defer res.Body.Close()
	switch {
	case res.StatusCode == http.StatusNotFound:
		return nil, fail(ReasonMissing, "yayımlanmış sürüm yok")
	case res.StatusCode != http.StatusOK:
		return nil, fail(ReasonOffline, "sunucu yanıtı %d", res.StatusCode)
	}
	raw, err := io.ReadAll(io.LimitReader(res.Body, maxManifest+1))
	if err != nil {
		return nil, fail(ReasonOffline, "%w", err)
	}
	if len(raw) > maxManifest {
		return nil, fail(ReasonSignature, "bildirim beklenenden büyük")
	}
	return ParseManifest(raw, key)
}

// Newer: bildirimdeki sürüm kuruludan yeni ve bu bilgisayar için paketi var. Eski bir bildirim
// (imzası doğru olsa da) sürümü geri almaz.
func (u *Updater) Newer(m *Manifest) bool {
	return m.Windows != nil && older(u.Current, m.Version)
}

func setupName(version string) string { return "RemoteControl-Setup-" + version + ".exe" }

// Install son sürümü indirir, denetler ve paketi sessiz kipte başlatır. session, güncelleme
// bitince uygulamanın yeniden açılacağı Windows oturumudur.
func (u *Updater) Install(ctx context.Context, session uint32) (err error) {
	release, ok := u.OS.Lock()
	if !ok {
		return fail(ReasonBusy, "güncelleme zaten sürüyor")
	}
	defer release()
	if err := os.MkdirAll(u.Dir, 0o755); err != nil {
		return fail(ReasonFailed, "klasör: %w", err)
	}
	u.removeSetups()
	defer func() {
		if err != nil {
			u.removeSetups()
			u.reportUpdate(UpdateProgress{Progress: Progress{Step: StepFailed, Reason: ReasonOf(err)}})
		}
	}()
	u.reportUpdate(UpdateProgress{Progress: Progress{Step: StepDownload}})
	m, err := u.Check(ctx)
	if err != nil {
		return err
	}
	if !u.Newer(m) {
		return fail(ReasonMissing, "yeni sürüm yok (son: %s)", m.Version)
	}
	target := u.path(setupName(m.Version))
	p := Package{Version: m.Version, URL: u.Base + "download/v" + m.Version + "/" + setupName(m.Version), SHA256: strings.ToLower(m.Windows.SHA256)}
	err = u.download(ctx, p, target, func(pct int) {
		u.reportUpdate(UpdateProgress{Progress: Progress{Step: StepDownload, Percent: pct}, Target: m.Version})
	})
	if err != nil {
		return err
	}
	u.reportUpdate(UpdateProgress{
		Progress: Progress{Step: StepInstall}, Target: m.Version, Session: session, Started: u.Now().Unix(),
	})
	err = u.Start(target, "/VERYSILENT", "/SUPPRESSMSGBOXES", "/NORESTART", "/SP-", "/CLOSEAPPLICATIONS",
		"/FORCECLOSEAPPLICATIONS", "/RCUPDATE=1", "/LOG="+u.path("setup.log"))
	if err != nil {
		return fail(ReasonInstaller, "başlatılamadı: %w", err)
	}
	return nil
}

func (u *Updater) removeSetups() {
	old, _ := filepath.Glob(u.path("RemoteControl-Setup-*.exe"))
	for _, f := range old {
		_ = os.Remove(f)
	}
}

// UpdateProgress, süren ya da son güncellemenin durumudur (update/status.json).
type UpdateProgress struct {
	Progress
	Target  string `json:"target,omitempty"`  // kurulan sürüm
	Session uint32 `json:"session,omitempty"` // uygulamanın yeniden açılacağı oturum
	Started int64  `json:"started,omitempty"` // paketin başlatıldığı an (Unix sn)
}

func (u *Updater) reportUpdate(p UpdateProgress) { writeStatus(u.Dir, p) }

// ReadUpdate son güncellemenin durumunu okur; yönetici gerekmez.
func ReadUpdate(exeDir string) UpdateProgress {
	var p UpdateProgress
	if b, err := os.ReadFile(filepath.Join(exeDir, UpdateDirName, statusFile)); err == nil {
		_ = json.Unmarshal(b, &p)
	}
	return p
}

// Reopen: güncelleme bu oturumda az önce başlatıldı; paket biter bitmez (başarılı ya da değil)
// yeniden kurulan servis yardımcıyı başlatınca uygulama açılır.
func (p UpdateProgress) Reopen(session uint32, now time.Time) bool {
	return p.Step == StepInstall && p.Session == session &&
		now.Unix() >= p.Started && now.Sub(time.Unix(p.Started, 0)) < ReopenWithin
}

// FinishUpdate, servis başladıktan bir süre sonra sonucu yazar ve inen paketi siler. Süren bir
// indirmeye dokunmaz.
func FinishUpdate(exeDir, current string) {
	p := ReadUpdate(exeDir)
	if p.Step != StepInstall {
		return
	}
	dir := filepath.Join(exeDir, UpdateDirName)
	next := UpdateProgress{Progress: Progress{Step: StepDone, Percent: 100}, Target: p.Target}
	if older(current, p.Target) {
		next.Progress = Progress{Step: StepFailed, Reason: ReasonInstaller}
	}
	writeStatus(dir, next)
	u := Updater{Installer: &Installer{Dir: dir}}
	u.removeSetups()
}

func writeStatus(dir string, v any) {
	b, _ := json.Marshal(v)
	tmp := filepath.Join(dir, statusFile+".tmp")
	if os.WriteFile(tmp, b, 0o644) == nil {
		_ = os.Rename(tmp, filepath.Join(dir, statusFile))
	}
}

// UpdateStatus, `rc-service check-update` ve `update-status` çıktısıdır.
type UpdateStatus struct {
	Current string            `json:"current"`
	Latest  string            `json:"latest,omitempty"` // yalnız kuruludan yeniyse
	Notes   map[string]string `json:"notes,omitempty"`
	Running bool              `json:"running"`
	UpdateProgress
}

// CheckStatus sorar ve sonucu ya da nedenini döner.
func (u *Updater) CheckStatus(ctx context.Context) UpdateStatus {
	s := UpdateStatus{Current: u.Current}
	m, err := u.Check(ctx)
	switch {
	case err != nil:
		s.Reason = ReasonOf(err)
	case u.Newer(m):
		s.Latest, s.Notes = m.Version, m.Notes
	}
	return s
}

var errInsecureRedirect = errors.New("güvensiz yönlendirme")

// client, https dışına yönlendirmeyi izlemeyen istemcidir (testte verilen).
func (i *Installer) client() *http.Client {
	if i.Client != nil {
		return i.Client
	}
	return &http.Client{CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if r.URL.Scheme != "https" || len(via) >= 10 {
			return errInsecureRedirect
		}
		return nil
	}}
}
