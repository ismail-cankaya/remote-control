//go:build windows

package fsops

import (
	"context"
	"errors"
	"fmt"
	"path/filepath"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

const (
	// SyncTrash, eşitlenen klasörün içindeki çöptür: eşitlemenin sildiği ya da değiştirdiği her
	// dosyanın eski hâli buraya taşınır (ADR-0095). Telefon aynı adı kullanır.
	SyncTrash = "Silinenler (Remote Control)"
	// SyncKeep, çöpteki bir günün tutulma süresidir.
	SyncKeep = 30 * 24 * time.Hour
	// MaxSyncFiles, bir klasör çiftindeki en çok dosyadır.
	MaxSyncFiles = 50000

	maxSyncParents = 64
	partExt        = ".rcpart"
	trashDay       = "2006-01-02"
)

var (
	// ErrChanged: dosya, kumandanın bildiği hâlinden farklı; dokunulmadı.
	ErrChanged = errors.New("fsops: dosya bu arada değişmiş")
	// ErrTooMany: klasörde MaxSyncFiles'tan çok dosya var.
	ErrTooMany = errors.New("fsops: çok fazla dosya")
)

// SyncFile, eşitlenen klasördeki bir dosyadır. Path köke göredir ve `/` ile ayrılır.
type SyncFile struct {
	Path     string `json:"path"`
	Size     int64  `json:"size"`
	Modified int64  `json:"modified"` // epoch ms
}

// SyncRoot eşitlenecek klasörü doğrular: var olmalı, sürücünün kökü olmamalı.
func (f *FS) SyncRoot(root string) (string, error) {
	r, err := f.Resolve(root, true)
	if err != nil {
		return "", err
	}
	if len(r) <= 3 {
		return "", ErrInvalidPath
	}
	a, err := attrs(r)
	if err != nil {
		return "", err
	}
	if a&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
		return "", ErrInvalidPath
	}
	return r, nil
}

// SyncPath, köke göre verilen yolu tam yola çevirir; çöpün içi verilmez.
func (f *FS) SyncPath(root, rel string) (string, error) {
	r, err := f.SyncRoot(root)
	if err != nil {
		return "", err
	}
	parts := strings.Split(rel, "/")
	for _, p := range parts {
		if !validName(p) {
			return "", ErrInvalidPath
		}
	}
	if strings.EqualFold(parts[0], SyncTrash) {
		return "", ErrInvalidPath
	}
	return joinPath(r, strings.Join(parts, `\`)), nil
}

// SyncTree klasördeki bütün dosyaları döner. Okunamayan bir alt klasör hatadır: eksik liste
// karşı tarafta silme sanılırdı. Bağların içine girilmez.
func (f *FS) SyncTree(ctx context.Context, root string) ([]SyncFile, error) {
	r, err := f.SyncRoot(root)
	if err != nil {
		return nil, err
	}
	out := []SyncFile{}
	var walk func(dir, rel string) error
	walk = func(dir, rel string) error {
		if err := ctx.Err(); err != nil {
			return err
		}
		var dirs []string
		over := false
		err := findEach(dir, func(d *windows.Win32finddata) bool {
			name := windows.UTF16ToString(d.FileName[:])
			switch {
			case isLink(d), rel == "" && strings.EqualFold(name, SyncTrash), f.check(joinPath(dir, name), true) != nil:
			case d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0:
				dirs = append(dirs, name)
			case strings.HasSuffix(strings.ToLower(name), partExt):
			case len(out) == MaxSyncFiles:
				over = true
				return false
			default:
				out = append(out, SyncFile{rel + name, int64(d.FileSizeHigh)<<32 | int64(d.FileSizeLow),
					time.Unix(0, d.LastWriteTime.Nanoseconds()).UnixMilli()})
			}
			return true
		})
		if err != nil {
			return err
		}
		if over {
			return ErrTooMany
		}
		for _, d := range dirs {
			if err := walk(joinPath(dir, d), rel+d+"/"); err != nil {
				return err
			}
		}
		return nil
	}
	if err := walk(r, ""); err != nil {
		return nil, err
	}
	return out, nil
}

// EnsureSyncParent, SyncPath'ten gelen yolun eksik üst klasörlerini açar; kök var olmalıdır.
func (f *FS) EnsureSyncParent(p string) error { return f.ensureParent(p, maxSyncParents) }

// SyncTrashFile dosyayı kumandanın bildiği hâlindeyse çöpe taşır ve boşalan klasörleri siler.
// Dosya yoksa ErrNotFound, farklıysa ErrChanged.
func (f *FS) SyncTrashFile(root, rel string, size, modified int64, now time.Time) error {
	p, err := f.moveToTrash(root, rel, size, modified, now)
	if err != nil {
		return err
	}
	r, err := f.SyncRoot(root)
	if err != nil {
		return err
	}
	for dir := filepath.Dir(p); under(dir, r) && !strings.EqualFold(dir, r); dir = filepath.Dir(dir) {
		u, err := windows.UTF16PtrFromString(dir)
		if err != nil || windows.RemoveDirectory(u) != nil { // dolu klasör silinmez
			break
		}
	}
	return nil
}

// SyncReplace, inen part dosyasını hedefe koyar. Hedefte kumandanın bildiği dosya varsa önce çöpe
// taşınır; expect yoksa hedef boş olmalıdır.
func (f *FS) SyncReplace(root, rel, part string, expect *SyncFile, now time.Time) error {
	p, err := f.SyncPath(root, rel)
	if err != nil {
		return err
	}
	if p, err = f.ResolveEntry(p, true); err != nil {
		return err
	}
	if _, err := attrs(p); err == nil {
		if expect == nil {
			return ErrChanged
		}
		if _, err := f.moveToTrash(root, rel, expect.Size, expect.Modified, now); err != nil {
			return err
		}
	} else if !errors.Is(err, ErrNotFound) {
		return err
	}
	from, err := windows.UTF16PtrFromString(part)
	if err != nil {
		return ErrInvalidPath
	}
	to, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return ErrInvalidPath
	}
	// REPLACE_EXISTING yok: arada oluşan dosyanın üzerine yazılmaz.
	return mapErr(windows.MoveFileEx(from, to, windows.MOVEFILE_WRITE_THROUGH))
}

func (f *FS) moveToTrash(root, rel string, size, modified int64, now time.Time) (string, error) {
	p, err := f.SyncPath(root, rel)
	if err != nil {
		return "", err
	}
	if p, err = f.ResolveRemove(p); err != nil {
		return "", err
	}
	d, err := findOne(p)
	if err != nil {
		return "", err
	}
	if isLink(d) || d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0 ||
		int64(d.FileSizeHigh)<<32|int64(d.FileSizeLow) != size ||
		time.Unix(0, d.LastWriteTime.Nanoseconds()).UnixMilli() != modified {
		return "", ErrChanged
	}
	r, err := f.SyncRoot(root)
	if err != nil {
		return "", err
	}
	base := joinPath(joinPath(joinPath(r, SyncTrash), now.Format(trashDay)), strings.ReplaceAll(rel, "/", `\`))
	ext := filepath.Ext(base)
	from, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return "", ErrInvalidPath
	}
	for n := 0; n < 1000; n++ {
		dst := base
		if n > 0 {
			dst = fmt.Sprintf("%s (%d)%s", strings.TrimSuffix(base, ext), n, ext)
		}
		if err := f.ensureParent(dst, maxSyncParents); err != nil {
			return "", err
		}
		if dst, err = f.ResolveEntry(dst, true); err != nil {
			return "", err
		}
		to, err := windows.UTF16PtrFromString(dst)
		if err != nil {
			return "", ErrInvalidPath
		}
		err = mapErr(windows.MoveFileEx(from, to, windows.MOVEFILE_WRITE_THROUGH))
		if !errors.Is(err, ErrExists) {
			return p, err
		}
	}
	return "", ErrExists
}

// SyncPurge, çöpte SyncKeep'ten eski günleri kalıcı siler. Yalnız tarih adlı klasörlere dokunur.
func (f *FS) SyncPurge(root string, now time.Time) error {
	r, err := f.SyncRoot(root)
	if err != nil {
		return err
	}
	trash := joinPath(r, SyncTrash)
	d, err := findOne(trash)
	if errors.Is(err, ErrNotFound) {
		return nil
	} else if err != nil {
		return err
	}
	if isLink(d) {
		return nil
	}
	var errs []error
	var old []windows.Win32finddata
	err = findEach(trash, func(d *windows.Win32finddata) bool {
		day, err := time.ParseInLocation(trashDay, windows.UTF16ToString(d.FileName[:]), now.Location())
		if err == nil && d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0 && !isLink(d) && now.Sub(day) > SyncKeep+24*time.Hour {
			old = append(old, *d)
		}
		return true
	})
	errs = append(errs, err)
	for i := range old {
		errs = append(errs, removeTree(joinPath(trash, windows.UTF16ToString(old[i].FileName[:])), &old[i]))
	}
	return errors.Join(errs...)
}
