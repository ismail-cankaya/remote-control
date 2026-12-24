//go:build windows

package fsops

import (
	"errors"
	"fmt"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

const volumeNameDOS = 0 // GetFinalPathNameByHandle: sürücü harfli (\\?\C:\…) biçim

// FS, sınırları çözülmüş dosya sistemi görünümüdür.
type FS struct {
	forbidden  []string
	readOnly   []string
	allowed    []string
	max        int
	maxHits    int
	searchTime time.Duration
	profile    func() (string, bool)
}

// New kökleri temizler ve (varsa) bağlarını çözer.
func New(o Options) *FS {
	f := &FS{max: o.MaxEntries, profile: o.ProfileDir}
	if f.max <= 0 {
		f.max = 10000
	}
	if f.maxHits = o.MaxHits; f.maxHits <= 0 {
		f.maxHits = defaultMaxHits
	}
	if f.searchTime = o.SearchTime; f.searchTime == 0 {
		f.searchTime = defaultSearchTime
	}
	f.forbidden = resolveRoots(o.Forbidden)
	f.readOnly = resolveRoots(o.ReadOnly)
	f.allowed = resolveRoots(o.Allowed)
	return f
}

func resolveRoots(in []string) []string {
	var out []string
	for _, r := range in {
		c, err := cleanPath(r)
		if err != nil {
			continue
		}
		out = append(out, c)
		if fp, err := finalPath(c, true); err == nil && !strings.EqualFold(fp, c) {
			out = append(out, fp)
		}
	}
	return out
}

// check, temizlenmiş tam yolu köklere göre denetler.
func (f *FS) check(p string, write bool) error {
	for _, r := range f.forbidden {
		if under(p, r) {
			return ErrForbidden
		}
	}
	if write {
		for _, r := range f.readOnly {
			if under(p, r) {
				return ErrForbidden
			}
		}
	}
	if len(f.allowed) > 0 {
		for _, r := range f.allowed {
			if under(p, r) {
				return nil
			}
		}
		return ErrForbidden
	}
	return nil
}

// Resolve yolu doğrular, tüm bağları izleyerek gerçek yoluna çözer ve
// köklere göre denetler. Okunacak/listelenecek nesneler içindir; yol var olmalı.
func (f *FS) Resolve(p string, write bool) (string, error) {
	c, err := cleanPath(p)
	if err != nil {
		return "", err
	}
	if err := f.check(c, write); err != nil {
		return "", err
	}
	fp, err := finalPath(c, true)
	if err != nil {
		return "", err
	}
	if err := f.check(fp, write); err != nil {
		return "", err
	}
	return fp, nil
}

// ResolveEntry, girdinin kendisi üzerinde çalışan işlemler (silme, ad
// değiştirme, oluşturma, stat) içindir: üst klasör çözülür, son bileşen bağ
// ise izlenmez. Girdi varsa uzun adıyla (8.3 kısa ad değil) döner; yoksa
// çözülmüş üst klasör + ad döner. Sürücü kökü bir girdi değildir.
func (f *FS) ResolveEntry(p string, write bool) (string, error) {
	c, err := cleanPath(p)
	if err != nil {
		return "", err
	}
	if len(c) <= 3 {
		return "", ErrInvalidPath
	}
	if err := f.check(c, write); err != nil {
		return "", err
	}
	i := strings.LastIndexByte(c, '\\')
	parent, name := c[:i], c[i+1:]
	if len(parent) == 2 {
		parent += `\`
	}
	fparent, err := finalPath(parent, true)
	if err != nil {
		return "", err
	}
	cand := joinPath(fparent, name)
	if err := f.check(cand, write); err != nil {
		return "", err
	}
	fe, err := finalPath(cand, false)
	switch {
	case errors.Is(err, ErrNotFound):
		return cand, nil
	case err != nil:
		return "", err
	}
	if err := f.check(fe, write); err != nil {
		return "", err
	}
	return fe, nil
}

// ResolveRemove, girdiyi yerinden kaldıran işlemler (silme, geri dönüşüm, ad değiştirme) içindir:
// ResolveEntry'ye ek olarak yasak ya da salt okunur bir kökü içeren üst klasörü de reddeder. Yoksa
// ajanın klasörü üst klasörüyle birlikte silinir ya da yolu değişip yasak listesinden çıkardı.
func (f *FS) ResolveRemove(p string) (string, error) {
	fe, err := f.ResolveEntry(p, true)
	if err != nil {
		return "", err
	}
	for _, roots := range [][]string{f.forbidden, f.readOnly} {
		for _, r := range roots {
			if under(r, fe) {
				return "", ErrForbidden
			}
		}
	}
	return fe, nil
}

// finalPath, var olan bir yolun gerçek (uzun adlı, bağları çözülmüş) yolunu
// döner. follow=false iken son bileşen bağ ise bağın kendi yolu döner.
func finalPath(p string, follow bool) (string, error) {
	u, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return "", ErrInvalidPath
	}
	flags := uint32(windows.FILE_FLAG_BACKUP_SEMANTICS)
	if !follow {
		flags |= windows.FILE_FLAG_OPEN_REPARSE_POINT
	}
	h, err := windows.CreateFile(u, windows.FILE_READ_ATTRIBUTES,
		windows.FILE_SHARE_READ|windows.FILE_SHARE_WRITE|windows.FILE_SHARE_DELETE,
		nil, windows.OPEN_EXISTING, flags, 0)
	if err != nil {
		return "", mapErr(err)
	}
	defer windows.CloseHandle(h)
	buf := make([]uint16, 512)
	for {
		n, err := windows.GetFinalPathNameByHandle(h, &buf[0], uint32(len(buf)), volumeNameDOS)
		if err != nil {
			return "", mapErr(err)
		}
		if int(n) < len(buf) {
			buf = buf[:n]
			break
		}
		buf = make([]uint16, n+1)
	}
	s := windows.UTF16ToString(buf)
	switch {
	case strings.HasPrefix(s, `\\?\UNC\`):
		return "", ErrForbidden // ağ paylaşımı: v1 kapsamı dışında (ADR-0023)
	case strings.HasPrefix(s, `\\?\`):
		s = s[4:]
	}
	c, err := cleanPath(s)
	if err != nil {
		return "", fmt.Errorf("fsops: çözülen yol beklenmeyen biçimde: %q", s)
	}
	return c, nil
}

// mapErr, Windows hatalarını paket hatalarına eşler.
func mapErr(err error) error {
	var en windows.Errno
	if !errors.As(err, &en) {
		return err
	}
	switch en {
	case windows.ERROR_FILE_NOT_FOUND, windows.ERROR_PATH_NOT_FOUND, windows.ERROR_INVALID_DRIVE,
		windows.ERROR_NOT_READY, windows.ERROR_BAD_NETPATH:
		return ErrNotFound
	case windows.ERROR_ACCESS_DENIED, windows.ERROR_SHARING_VIOLATION, windows.ERROR_LOCK_VIOLATION,
		windows.ERROR_WRITE_PROTECT, windows.ERROR_DIR_NOT_EMPTY:
		return fmt.Errorf("%w: %v", ErrAccessDenied, err)
	case windows.ERROR_ALREADY_EXISTS, windows.ERROR_FILE_EXISTS:
		return ErrExists
	case windows.ERROR_INVALID_NAME, windows.ERROR_DIRECTORY, windows.ERROR_FILENAME_EXCED_RANGE:
		return ErrInvalidPath
	}
	return err
}
