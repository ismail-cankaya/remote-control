//go:build windows

package transfer

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"golang.org/x/sys/windows"

	"remotecontrol/windows-agent/internal/fsops"
)

const goodToken = "iyi-token-0123456789"

// otherToken başka bir kumandanın (pc-2) token'ıdır.
const otherToken = "diger-token-0123456789"

type env struct {
	t    *testing.T
	root string
	h    *Handler
	srv  *httptest.Server
	logs *bytes.Buffer
}

func longTemp(t *testing.T) string {
	t.Helper()
	d := t.TempDir()
	p, _ := windows.UTF16PtrFromString(d)
	buf := make([]uint16, windows.MAX_LONG_PATH)
	n, err := windows.GetLongPathName(p, &buf[0], uint32(len(buf)))
	if err != nil {
		t.Fatal(err)
	}
	return windows.UTF16ToString(buf[:n])
}

func newEnv(t *testing.T, mod func(*Options)) *env {
	t.Helper()
	root := longTemp(t)
	logs := &bytes.Buffer{}
	o := Options{
		MaxPerClient: 4,
		StaleAfter:   24 * time.Hour,
		IndexPath:    filepath.Join(longTemp(t), "uploads.json"),
		Log:          slog.New(slog.NewTextHandler(logs, &slog.HandlerOptions{Level: slog.LevelDebug})),
	}
	if mod != nil {
		mod(&o)
	}
	fs := fsops.New(fsops.Options{Forbidden: []string{filepath.Join(root, "Gizli")}})
	h := New(fs, func(tok string) (string, bool) {
		if tok == goodToken {
			return "telefon-1", true
		}
		if tok == otherToken {
			return "pc-2", true
		}
		return "", false
	}, o)
	srv := httptest.NewServer(h)
	t.Cleanup(srv.Close)
	return &env{t: t, root: root, h: h, srv: srv, logs: logs}
}

func (e *env) do(method, endpoint string, q url.Values, body io.Reader, hdr map[string]string) *http.Response {
	e.t.Helper()
	req, err := http.NewRequest(method, e.srv.URL+endpoint+"?"+q.Encode(), body)
	if err != nil {
		e.t.Fatal(err)
	}
	req.Header.Set("Authorization", "Bearer "+goodToken)
	for k, v := range hdr {
		if v == "" {
			req.Header.Del(k)
		} else {
			req.Header.Set(k, v)
		}
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		e.t.Fatal(err)
	}
	e.t.Cleanup(func() { resp.Body.Close() })
	return resp
}

func (e *env) file(name, content string) string {
	e.t.Helper()
	p := filepath.Join(e.root, name)
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		e.t.Fatal(err)
	}
	if err := os.WriteFile(p, []byte(content), 0o644); err != nil {
		e.t.Fatal(err)
	}
	return p
}

func pathQ(p string, kv ...string) url.Values {
	q := url.Values{"path": {p}}
	for i := 0; i+1 < len(kv); i += 2 {
		q.Set(kv[i], kv[i+1])
	}
	return q
}

func errCode(t *testing.T, resp *http.Response) string {
	t.Helper()
	var b struct{ Code, Message string }
	if err := json.NewDecoder(resp.Body).Decode(&b); err != nil {
		t.Fatalf("hata gövdesi çözülemedi: %v", err)
	}
	return b.Code
}

func body(t *testing.T, resp *http.Response) string {
	t.Helper()
	b, err := io.ReadAll(resp.Body)
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestDownloadRequiresToken(t *testing.T) {
	e := newEnv(t, nil)
	p := e.file("a.txt", "merhaba")
	for _, auth := range []string{"", "Bearer yanlis", "Basic " + goodToken, goodToken} {
		resp := e.do("GET", "/files/download", pathQ(p), nil, map[string]string{"Authorization": auth})
		if resp.StatusCode != 401 || errCode(t, resp) != "unauthorized" {
			t.Errorf("Authorization=%q → %d", auth, resp.StatusCode)
		}
	}
}

func TestDownloadFullAndRange(t *testing.T) {
	e := newEnv(t, nil)
	p := e.file("veri.bin", "0123456789abcdefghij")
	resp := e.do("GET", "/files/download", pathQ(p), nil, nil)
	if resp.StatusCode != 200 || body(t, resp) != "0123456789abcdefghij" {
		t.Fatalf("tam indirme %d", resp.StatusCode)
	}
	if resp.Header.Get("ETag") == "" || !strings.Contains(resp.Header.Get("Content-Disposition"), "veri.bin") {
		t.Errorf("başlıklar = %v", resp.Header)
	}
	etag := resp.Header.Get("ETag")
	resp = e.do("GET", "/files/download", pathQ(p), nil, map[string]string{"Range": "bytes=10-", "If-Range": etag})
	if resp.StatusCode != 206 || body(t, resp) != "abcdefghij" {
		t.Fatalf("aralık %d", resp.StatusCode)
	}
	if got := resp.Header.Get("Content-Range"); got != "bytes 10-19/20" {
		t.Errorf("Content-Range = %q", got)
	}
}

func TestDownloadIfRangeChanged(t *testing.T) {
	e := newEnv(t, nil)
	p := e.file("degisen.txt", "eski içerik")
	etag := e.do("GET", "/files/download", pathQ(p), nil, nil).Header.Get("ETag")
	if err := os.WriteFile(p, []byte("yepyeni ve daha uzun içerik"), 0o644); err != nil {
		t.Fatal(err)
	}
	resp := e.do("GET", "/files/download", pathQ(p), nil, map[string]string{"Range": "bytes=5-", "If-Range": etag})
	if resp.StatusCode != 200 || body(t, resp) != "yepyeni ve daha uzun içerik" {
		t.Errorf("değişmiş dosya → %d", resp.StatusCode)
	}
}

func TestDownloadForbiddenAndMissing(t *testing.T) {
	e := newEnv(t, nil)
	secret := e.file(`Gizli\anahtar.bin`, "x")
	cases := []struct {
		path   string
		status int
		code   string
	}{
		{secret, 403, "permission_denied"},
		{filepath.Join(e.root, "yok.txt"), 404, "not_found"},
		{e.root, 400, "invalid_params"},
		{`göreli\yol`, 400, "invalid_params"},
	}
	for _, c := range cases {
		resp := e.do("GET", "/files/download", pathQ(c.path), nil, nil)
		if resp.StatusCode != c.status || errCode(t, resp) != c.code {
			t.Errorf("%s → %d", c.path, resp.StatusCode)
		}
	}
}

func TestDownloadLargeOffset(t *testing.T) {
	e := newEnv(t, nil)
	p := filepath.Join(e.root, "buyuk.bin")
	f, err := os.Create(p)
	if err != nil {
		t.Fatal(err)
	}
	var ret uint32
	// Seyrek dosya: 3 GiB diskte yer kaplamaz.
	if err := windows.DeviceIoControl(windows.Handle(f.Fd()), windows.FSCTL_SET_SPARSE, nil, 0, nil, 0, &ret, nil); err != nil {
		t.Skipf("seyrek dosya desteklenmiyor: %v", err)
	}
	const size = 3 << 30
	const off = 2684354560 // 2,5 GiB: 32 bitlik ofsetin ötesi
	if err := f.Truncate(size); err != nil {
		t.Fatal(err)
	}
	if _, err := f.WriteAt([]byte("ISARETLEME"), off); err != nil {
		t.Fatal(err)
	}
	f.Close()
	resp := e.do("GET", "/files/download", pathQ(p), nil, map[string]string{"Range": fmt.Sprintf("bytes=%d-%d", off, off+9)})
	if resp.StatusCode != 206 || body(t, resp) != "ISARETLEME" {
		t.Fatalf("büyük ofset %d", resp.StatusCode)
	}
	if got := resp.Header.Get("Content-Range"); got != fmt.Sprintf("bytes %d-%d/%d", off, off+9, size) {
		t.Errorf("Content-Range = %q", got)
	}
}

func put(e *env, target string, size int, overwrite bool, data string, contentRange string) *http.Response {
	ow := "0"
	if overwrite {
		ow = "1"
	}
	hdr := map[string]string{}
	if contentRange != "" {
		hdr["Content-Range"] = contentRange
	}
	return e.do("PUT", "/files/upload", pathQ(target, "size", strconv.Itoa(size), "overwrite", ow), strings.NewReader(data), hdr)
}

func offset(t *testing.T, e *env, target string) int64 {
	t.Helper()
	resp := e.do("HEAD", "/files/upload", pathQ(target), nil, nil)
	if resp.StatusCode != 200 {
		t.Fatalf("HEAD %d", resp.StatusCode)
	}
	n, err := strconv.ParseInt(resp.Header.Get("Upload-Offset"), 10, 64)
	if err != nil {
		t.Fatalf("Upload-Offset = %q", resp.Header.Get("Upload-Offset"))
	}
	return n
}

func TestUploadWholeFile(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "yuklenen.txt")
	if resp := put(e, target, 11, false, "dosya verim", ""); resp.StatusCode != 201 {
		t.Fatalf("PUT %d", resp.StatusCode)
	}
	if b, _ := os.ReadFile(target); string(b) != "dosya verim" {
		t.Errorf("içerik %q", b)
	}
	if _, err := os.Stat(target + ".rcpart"); !os.IsNotExist(err) {
		t.Error(".rcpart kaldı")
	}
	u, _ := windows.UTF16PtrFromString(target)
	if a, _ := windows.GetFileAttributes(u); a&windows.FILE_ATTRIBUTE_HIDDEN != 0 {
		t.Error("tamamlanan dosya gizli kaldı")
	}
	if offset(t, e, target) != 0 {
		t.Error("tamamlanan yüklemenin ofseti 0 değil")
	}
	empty := filepath.Join(e.root, "bos.txt")
	if resp := put(e, empty, 0, false, "", ""); resp.StatusCode != 201 {
		t.Fatalf("boş dosya %d", resp.StatusCode)
	}
}

func TestUploadResume(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "video.bin")
	full := "0123456789ABCDEFGHIJ"
	if resp := put(e, target, 20, false, full[:8], ""); resp.StatusCode != 204 || resp.Header.Get("Upload-Offset") != "8" {
		t.Fatalf("ilk parça %d %q", resp.StatusCode, resp.Header.Get("Upload-Offset"))
	}
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		t.Error("hedef yarım yüklemede oluştu")
	}
	if got := offset(t, e, target); got != 8 {
		t.Fatalf("ofset = %d", got)
	}
	if resp := put(e, target, 20, false, full[8:], "bytes 8-19/20"); resp.StatusCode != 201 {
		t.Fatalf("devam %d", resp.StatusCode)
	}
	if b, _ := os.ReadFile(target); string(b) != full {
		t.Errorf("içerik %q", b)
	}
}

func TestUploadWrongOffset(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "a.bin")
	put(e, target, 10, false, "01234", "")
	resp := put(e, target, 10, false, "789", "bytes 7-9/10")
	if resp.StatusCode != 409 || resp.Header.Get("Upload-Offset") != "5" || errCode(t, resp) != "conflict" {
		t.Errorf("yanlış ofset → %d %q", resp.StatusCode, resp.Header.Get("Upload-Offset"))
	}
	resp = put(e, target, 11, false, "56789", "bytes 5-9/11")
	if resp.StatusCode != 400 {
		t.Errorf("toplam uyuşmazlığı → %d", resp.StatusCode)
	}
}

func TestUploadConflict(t *testing.T) {
	e := newEnv(t, nil)
	target := e.file("var.txt", "eski")
	resp := put(e, target, 4, false, "yeni", "")
	if resp.StatusCode != 409 || errCode(t, resp) != "conflict" {
		t.Errorf("overwrite=0 → %d", resp.StatusCode)
	}
	if resp := put(e, target, 4, true, "yeni", ""); resp.StatusCode != 201 {
		t.Errorf("overwrite=1 → %d", resp.StatusCode)
	}
	if b, _ := os.ReadFile(target); string(b) != "yeni" {
		t.Errorf("içerik %q", b)
	}
}

func TestUploadSizeMismatch(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "fazla.txt")
	resp := put(e, target, 3, false, "fazla bayt", "")
	if resp.StatusCode != 400 || errCode(t, resp) != "invalid_params" {
		t.Errorf("fazla bayt → %d", resp.StatusCode)
	}
	if _, err := os.Stat(target); !os.IsNotExist(err) {
		t.Error("hedef oluştu")
	}
	if _, err := os.Stat(target + ".rcpart"); !os.IsNotExist(err) {
		t.Error(".rcpart kaldı")
	}
	for _, q := range []url.Values{
		pathQ(target, "size", "-1"),
		pathQ(target, "size", "abc"),
		pathQ(target),
		pathQ(filepath.Join(e.root, "yok", "a.txt"), "size", "1"),
		pathQ(filepath.Join(e.root, "Gizli", "a.txt"), "size", "1"),
	} {
		resp := e.do("PUT", "/files/upload", q, strings.NewReader("x"), nil)
		if resp.StatusCode < 400 || resp.StatusCode >= 500 {
			t.Errorf("%v → %d", q, resp.StatusCode)
		}
	}
}

// blockedPut, gövdesi açık kalan bir yükleme başlatır; dönen işlev onu bitirir.
func blockedPut(e *env, target string) (finish func()) {
	pr, pw := io.Pipe()
	done := make(chan struct{})
	go func() {
		defer close(done)
		req, _ := http.NewRequest("PUT", e.srv.URL+"/files/upload?"+pathQ(target, "size", "100").Encode(), pr)
		req.Header.Set("Authorization", "Bearer "+goodToken)
		if resp, err := http.DefaultClient.Do(req); err == nil {
			resp.Body.Close()
		}
	}()
	pw.Write([]byte("ilk"))
	return func() { pw.CloseWithError(io.ErrUnexpectedEOF); <-done }
}

func waitActive(t *testing.T, h *Handler, n int) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for time.Now().Before(deadline) {
		if h.activeCount("telefon-1") == n {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatalf("etkin aktarım %d olmadı (%d)", n, h.activeCount("telefon-1"))
}

func TestUploadConcurrentSameTarget(t *testing.T) {
	e := newEnv(t, func(o *Options) { o.SameClientWait = 50 * time.Millisecond })
	target := filepath.Join(e.root, "ayni.bin")
	finish := blockedPut(e, target)
	waitActive(t, e.h, 1)
	resp := put(e, target, 100, false, "ikinci", "")
	if resp.StatusCode != 409 || errCode(t, resp) != "conflict" {
		t.Errorf("aynı hedefe ikinci yükleme → %d", resp.StatusCode)
	}
	finish()
	waitActive(t, e.h, 0)
}

func TestPerClientLimit(t *testing.T) {
	e := newEnv(t, nil)
	var finishes []func()
	for i := range 4 {
		finishes = append(finishes, blockedPut(e, filepath.Join(e.root, fmt.Sprintf("p%d.bin", i))))
	}
	waitActive(t, e.h, 4)
	p := e.file("indir.txt", "x")
	resp := e.do("GET", "/files/download", pathQ(p), nil, nil)
	if resp.StatusCode != 429 {
		t.Errorf("5. aktarım → %d", resp.StatusCode)
	}
	for _, f := range finishes {
		f()
	}
	waitActive(t, e.h, 0)
	if resp := e.do("GET", "/files/download", pathQ(p), nil, nil); resp.StatusCode != 200 {
		t.Errorf("sınır serbest kalmadı: %d", resp.StatusCode)
	}
}

func TestRcpartHidden(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "gizli-parca.bin")
	put(e, target, 10, false, "01234", "")
	u, _ := windows.UTF16PtrFromString(target + ".rcpart")
	a, err := windows.GetFileAttributes(u)
	if err != nil || a&windows.FILE_ATTRIBUTE_HIDDEN == 0 {
		t.Errorf(".rcpart gizli değil: %v", err)
	}
}

func TestCleanupRemovesStale(t *testing.T) {
	now := time.Now()
	e := newEnv(t, func(o *Options) { o.Now = func() time.Time { return now } })
	old := filepath.Join(e.root, "eski.bin")
	fresh := filepath.Join(e.root, "taze.bin")
	put(e, old, 10, false, "01", "")
	put(e, fresh, 10, false, "01", "")
	past := now.Add(-25 * time.Hour)
	if err := os.Chtimes(old+".rcpart", past, past); err != nil {
		t.Fatal(err)
	}
	if err := e.h.Cleanup(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(old + ".rcpart"); !os.IsNotExist(err) {
		t.Error("eski .rcpart silinmedi")
	}
	if _, err := os.Stat(fresh + ".rcpart"); err != nil {
		t.Error("taze .rcpart silindi")
	}
	// Kayıt kalıcı: yeni işleyici aynı dizinden okur.
	h2 := New(fsops.New(fsops.Options{}), func(string) (string, bool) { return "", false },
		Options{IndexPath: e.h.opts.IndexPath, StaleAfter: time.Hour, Now: func() time.Time { return now.Add(2 * time.Hour) }})
	if err := h2.Cleanup(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(fresh + ".rcpart"); !os.IsNotExist(err) {
		t.Error("kalıcı kayıttan .rcpart temizlenmedi")
	}
}

func TestTokenNotLogged(t *testing.T) {
	e := newEnv(t, nil)
	p := e.file("a.txt", "x")
	e.do("GET", "/files/download", pathQ(p), nil, nil)
	e.do("GET", "/files/download", pathQ(p), nil, map[string]string{"Authorization": "Bearer yanlis-gizli-token"})
	put(e, filepath.Join(e.root, "b.txt"), 1, false, "b", "")
	if s := e.logs.String(); strings.Contains(s, goodToken) || strings.Contains(s, "yanlis-gizli-token") {
		t.Errorf("token loga yazıldı:\n%s", s)
	}
	if e.logs.Len() == 0 {
		t.Error("hiç log yok — test anlamsız")
	}
}

// HEAD overwrite=0: hedef varsa gövde gönderilmeden 409 (ajan PUT'ta gövdeyi
// okumadan yanıtladığı için istemci çakışmayı burada öğrenir).
func TestUploadHeadReportsConflict(t *testing.T) {
	e := newEnv(t, nil)
	target := e.file("var.txt", "eski")
	q := func(ow string) url.Values { v := pathQ(target); v.Set("overwrite", ow); return v }
	if resp := e.do("HEAD", "/files/upload", q("0"), nil, nil); resp.StatusCode != 409 {
		t.Errorf("hedef var, overwrite=0 → %d", resp.StatusCode)
	}
	if resp := e.do("HEAD", "/files/upload", q("1"), nil, nil); resp.StatusCode != 200 {
		t.Errorf("overwrite=1 → %d", resp.StatusCode)
	}
	if n := offset(t, e, target); n != 0 { // overwrite verilmezse eski davranış
		t.Errorf("offset %d", n)
	}
	dir := filepath.Join(e.root, "klasor")
	os.Mkdir(dir, 0o755)
	v := pathQ(dir)
	v.Set("overwrite", "1")
	if resp := e.do("HEAD", "/files/upload", v, nil, nil); resp.StatusCode != 409 {
		t.Errorf("hedef klasör → %d", resp.StatusCode)
	}
	fresh := pathQ(filepath.Join(e.root, "yeni.txt"))
	fresh.Set("overwrite", "0")
	if resp := e.do("HEAD", "/files/upload", fresh, nil, nil); resp.StatusCode != 200 {
		t.Errorf("yeni hedef → %d", resp.StatusCode)
	}
}

// Duraklat → hemen Devam et: istemci eski PUT'u kesip hemen HEAD ve yeni PUT
// gönderir; ajan eski PUT'u henüz bitirmemiş olabilir. Aynı kumandanın isteği
// eskinin bitmesini bekler ve doğru ofseti alır (önceden 409 "başka bir yükleme").
func TestUploadSameClientWaitsForPreviousPut(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "sur.bin")
	finish := blockedPut(e, target)
	waitActive(t, e.h, 1)
	go func() {
		time.Sleep(150 * time.Millisecond)
		finish()
	}()
	v := pathQ(target)
	v.Set("overwrite", "0")
	resp := e.do("HEAD", "/files/upload", v, nil, nil)
	if resp.StatusCode != 200 || resp.Header.Get("Upload-Offset") != "3" {
		t.Fatalf("HEAD → %d, ofset %q", resp.StatusCode, resp.Header.Get("Upload-Offset"))
	}
	rest := strings.Repeat("x", 97)
	if resp := put(e, target, 100, false, rest, "bytes 3-99/100"); resp.StatusCode/100 != 2 {
		t.Fatalf("sürdürme PUT → %d %s", resp.StatusCode, body(t, resp))
	}
	if got, _ := os.ReadFile(target); string(got) != "ilk"+rest {
		t.Errorf("içerik %q", got)
	}
}

// Yeni PUT da eskisini bekler (HEAD olmadan doğrudan sürdürme).
func TestUploadSameClientPutWaitsForPreviousPut(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "sur2.bin")
	finish := blockedPut(e, target)
	waitActive(t, e.h, 1)
	go func() {
		time.Sleep(150 * time.Millisecond)
		finish()
	}()
	rest := strings.Repeat("y", 97)
	if resp := put(e, target, 100, false, rest, "bytes 3-99/100"); resp.StatusCode/100 != 2 {
		t.Fatalf("sürdürme PUT → %d %s", resp.StatusCode, body(t, resp))
	}
}

// Başka bir kumanda beklemez: hemen 409.
func TestUploadOtherClientConflictImmediately(t *testing.T) {
	e := newEnv(t, nil)
	target := filepath.Join(e.root, "baskasi.bin")
	finish := blockedPut(e, target)
	defer finish()
	waitActive(t, e.h, 1)
	v := pathQ(target)
	v.Set("overwrite", "1")
	start := time.Now()
	resp := e.do("HEAD", "/files/upload", v, nil, map[string]string{"Authorization": "Bearer " + otherToken})
	if resp.StatusCode != 409 {
		t.Fatalf("başka kumanda HEAD → %d", resp.StatusCode)
	}
	resp = e.do("PUT", "/files/upload", pathQ(target, "size", "100"), strings.NewReader("z"),
		map[string]string{"Authorization": "Bearer " + otherToken})
	if resp.StatusCode != 409 || errCode(t, resp) != "conflict" {
		t.Fatalf("başka kumanda PUT → %d", resp.StatusCode)
	}
	if d := time.Since(start); d > time.Second {
		t.Errorf("başka kumanda %v bekledi", d)
	}
}
