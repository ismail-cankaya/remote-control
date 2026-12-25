//go:build windows

package fsops

import (
	"errors"
	"os"
	"strings"
	"time"

	"golang.org/x/sys/windows"
)

const (
	reparseTagMountPoint = 0xA0000003
	reparseTagSymlink    = 0xA000000C
)

// isLink: yalnız sembolik bağ ve junction "bağ" sayılır; diğer yeniden
// ayrıştırma noktaları (ör. OneDrive yer tutucuları) normal dosya/klasördür.
func isLink(d *windows.Win32finddata) bool {
	return d.FileAttributes&windows.FILE_ATTRIBUTE_REPARSE_POINT != 0 &&
		(d.Reserved0 == reparseTagMountPoint || d.Reserved0 == reparseTagSymlink)
}

func entryFrom(d *windows.Win32finddata, full string) Entry {
	e := baseEntry(d)
	if e.Type == "link" {
		if fi, err := os.Stat(full); err == nil {
			t := "file"
			if fi.IsDir() {
				t = "dir"
			}
			e.LinkTarget = &t
		}
	}
	return e
}

// baseEntry diske gitmez: bağın hedefi boş kalır.
func baseEntry(d *windows.Win32finddata) Entry {
	e := Entry{
		Name:     windows.UTF16ToString(d.FileName[:]),
		Modified: time.Unix(0, d.LastWriteTime.Nanoseconds()).UTC().Truncate(time.Second),
		Hidden:   d.FileAttributes&windows.FILE_ATTRIBUTE_HIDDEN != 0,
		ReadOnly: d.FileAttributes&windows.FILE_ATTRIBUTE_READONLY != 0,
	}
	switch {
	case isLink(d):
		e.Type = "link"
	case d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0:
		e.Type = "dir"
	default:
		e.Type = "file"
		e.Size = int64(d.FileSizeHigh)<<32 | int64(d.FileSizeLow)
	}
	return e
}

// findEach, klasördeki girdileri ("." ve ".." hariç) sırayla verir.
func findEach(dir string, fn func(d *windows.Win32finddata) bool) error {
	u, err := windows.UTF16PtrFromString(joinPath(dir, "*"))
	if err != nil {
		return ErrInvalidPath
	}
	var d windows.Win32finddata
	h, err := windows.FindFirstFile(u, &d)
	if err != nil {
		if errors.Is(err, windows.ERROR_FILE_NOT_FOUND) {
			return nil
		}
		return mapErr(err)
	}
	defer windows.FindClose(h)
	for {
		n := windows.UTF16ToString(d.FileName[:])
		if n != "." && n != ".." {
			if !fn(&d) {
				return nil
			}
		}
		if err := windows.FindNextFile(h, &d); err != nil {
			if errors.Is(err, windows.ERROR_NO_MORE_FILES) {
				return nil
			}
			return mapErr(err)
		}
	}
}

// findOne, tek bir girdinin bilgisini döner (bağ izlenmez).
func findOne(p string) (*windows.Win32finddata, error) {
	u, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return nil, ErrInvalidPath
	}
	var d windows.Win32finddata
	h, err := windows.FindFirstFile(u, &d)
	if err != nil {
		return nil, mapErr(err)
	}
	windows.FindClose(h)
	return &d, nil
}

func attrs(p string) (uint32, error) {
	u, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return 0, ErrInvalidPath
	}
	a, err := windows.GetFileAttributes(u)
	if err != nil {
		return 0, mapErr(err)
	}
	return a, nil
}

// List bir klasörün girdilerini döner.
func (f *FS) List(p string, showHidden bool) (Listing, error) {
	dir, err := f.Resolve(p, false)
	if err != nil {
		return Listing{}, err
	}
	a, err := attrs(dir)
	if err != nil {
		return Listing{}, err
	}
	if a&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
		return Listing{}, ErrInvalidPath
	}
	l := Listing{Path: dir, Entries: []Entry{}}
	err = findEach(dir, func(d *windows.Win32finddata) bool {
		if !showHidden && d.FileAttributes&windows.FILE_ATTRIBUTE_HIDDEN != 0 {
			return true
		}
		if len(l.Entries) == f.max {
			l.Truncated = true
			return false
		}
		l.Entries = append(l.Entries, entryFrom(d, joinPath(dir, windows.UTF16ToString(d.FileName[:]))))
		return true
	})
	return l, err
}

// Stat tek bir girdiyi döner; sürücü kökü klasör sayılır.
func (f *FS) Stat(p string) (Entry, error) {
	c, err := cleanPath(p)
	if err != nil {
		return Entry{}, err
	}
	if len(c) == 3 {
		if _, err := f.Resolve(c, false); err != nil {
			return Entry{}, err
		}
		return Entry{Name: c, Type: "dir"}, nil
	}
	fe, err := f.ResolveEntry(c, false)
	if err != nil {
		return Entry{}, err
	}
	d, err := findOne(fe)
	if err != nil {
		return Entry{}, err
	}
	e := entryFrom(d, fe)
	return e, nil
}

// Mkdir yeni bir klasör oluşturur.
func (f *FS) Mkdir(p string) error {
	fe, err := f.ResolveEntry(p, true)
	if err != nil {
		return err
	}
	if _, err := attrs(fe); err == nil {
		return ErrExists
	}
	u, _ := windows.UTF16PtrFromString(fe)
	return mapErr(windows.CreateDirectory(u, nil))
}

// maxNewParents, EnsureParent'ın tek seferde oluşturacağı en çok klasördür.
const maxNewParents = 4

// EnsureParent, p'nin eksik üst klasörlerini (en çok maxNewParents) oluşturur. Her klasör
// Mkdir'in yol denetiminden geçer.
func (f *FS) EnsureParent(p string) error { return f.ensureParent(p, maxNewParents) }

func (f *FS) ensureParent(p string, max int) error {
	c, err := cleanPath(p)
	if err != nil {
		return err
	}
	var missing []string
	for dir := c; ; {
		i := strings.LastIndexByte(dir, '\\')
		if i < 3 {
			break // sürücü kökü
		}
		dir = dir[:i]
		if _, err := f.Resolve(dir, true); err == nil {
			break
		} else if !errors.Is(err, ErrNotFound) {
			return err
		}
		if missing = append(missing, dir); len(missing) > max {
			return ErrNotFound
		}
	}
	for i := len(missing) - 1; i >= 0; i-- {
		if err := f.Mkdir(missing[i]); err != nil && !errors.Is(err, ErrExists) {
			return err
		}
	}
	return nil
}

// Rename girdiyi aynı klasörde yeni ada taşır; yeni tam yolu döner.
func (f *FS) Rename(p, newName string) (string, error) {
	if !validName(newName) {
		return "", ErrInvalidPath
	}
	src, err := f.ResolveRemove(p)
	if err != nil {
		return "", err
	}
	if _, err := attrs(src); err != nil {
		return "", err
	}
	dst := joinPath(src[:strings.LastIndexByte(src, '\\')], newName)
	if err := f.check(dst, true); err != nil {
		return "", err
	}
	if _, err := attrs(dst); err == nil && !strings.EqualFold(dst, src) {
		return "", ErrExists
	}
	us, _ := windows.UTF16PtrFromString(src)
	ud, _ := windows.UTF16PtrFromString(dst)
	if err := windows.MoveFileEx(us, ud, 0); err != nil {
		return "", mapErr(err)
	}
	return dst, nil
}

// DeletePermanent girdiyi kalıcı siler. Klasörler içeriğiyle silinir, ama
// bağların içine inilmez: yalnız bağın kendisi kaldırılır.
func (f *FS) DeletePermanent(p string) error {
	fe, err := f.ResolveRemove(p)
	if err != nil {
		return err
	}
	d, err := findOne(fe)
	if err != nil {
		return err
	}
	return removeTree(fe, d)
}

func removeTree(p string, d *windows.Win32finddata) error {
	u, err := windows.UTF16PtrFromString(p)
	if err != nil {
		return ErrInvalidPath
	}
	if d.FileAttributes&windows.FILE_ATTRIBUTE_READONLY != 0 {
		_ = windows.SetFileAttributes(u, d.FileAttributes&^windows.FILE_ATTRIBUTE_READONLY)
	}
	dir := d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0
	if dir && !isLink(d) {
		var first error
		err := findEach(p, func(c *windows.Win32finddata) bool {
			cc := *c
			if err := removeTree(joinPath(p, windows.UTF16ToString(cc.FileName[:])), &cc); err != nil && first == nil {
				first = err
			}
			return true
		})
		if err != nil {
			return err
		}
		if first != nil {
			return first
		}
	}
	if dir {
		return mapErr(windows.RemoveDirectory(u))
	}
	return mapErr(windows.DeleteFile(u))
}
