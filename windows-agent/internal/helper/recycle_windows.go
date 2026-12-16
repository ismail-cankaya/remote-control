//go:build windows

package helper

import (
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
	"unsafe"

	"golang.org/x/sys/windows"
	"golang.org/x/sys/windows/registry"
)

const (
	foDelete           = 3
	fofSilent          = 0x0004
	fofNoConfirmation  = 0x0010
	fofAllowUndo       = 0x0040
	fofNoErrorUI       = 0x0400
	fofWantNukeWarning = 0x4000

	// maxSizeWalk, klasör boyutu ölçülürken gezilecek en fazla girdi; aşılırsa
	// boyut "ölçülemedi" sayılır (kalıcı silme sorusuna düşer).
	maxSizeWalk = 200000
)

var procSHFileOperationW = windows.NewLazySystemDLL("shell32.dll").NewProc("SHFileOperationW")

// shFileOpStruct, SHFILEOPSTRUCTW (64 bit doğal hizalama).
type shFileOpStruct struct {
	hwnd                  uintptr
	wFunc                 uint32
	pFrom                 *uint16
	pTo                   *uint16
	fFlags                uint16
	fAnyOperationsAborted int32
	hNameMappings         uintptr
	lpszProgressTitle     *uint16
}

// Recycle yolu kullanıcının Geri Dönüşüm Kutusu'na gönderir. Windows'un
// sormadan kalıcı sileceği durumlar önceden reddedilir (recyclePrecheck);
// yine de kalıcı silme gerekirse FOF_WANTNUKEWARNING ile PC'de sorulur,
// sessizce yapılmaz.
func (o *WindowsOps) Recycle(p string) error {
	fi, err := os.Lstat(p)
	switch {
	case errors.Is(err, fs.ErrNotExist):
		return ErrRecycleNotFound
	case errors.Is(err, fs.ErrPermission):
		return ErrRecycleDenied
	case err != nil:
		return err
	}
	root := p[:3]
	r, _ := windows.UTF16PtrFromString(root)
	fixed := windows.GetDriveType(r) == windows.DRIVE_FIXED
	nuke, maxBytes := bitBucket(r)
	if err := recyclePrecheck(fixed, nuke, maxBytes, itemSize(p, fi)); err != nil {
		return err
	}

	from, err := windows.UTF16FromString(p)
	if err != nil {
		return ErrRecycleNotFound
	}
	from = append(from, 0) // çift NUL sonlu liste
	op := shFileOpStruct{
		wFunc:  foDelete,
		pFrom:  &from[0],
		fFlags: fofAllowUndo | fofNoConfirmation | fofSilent | fofNoErrorUI | fofWantNukeWarning,
	}
	ret, _, _ := procSHFileOperationW.Call(uintptr(unsafe.Pointer(&op)))
	switch {
	case ret == 0 && op.fAnyOperationsAborted == 0:
		return nil
	case ret == 0:
		return ErrRecycleUnavailable
	}
	switch windows.Errno(ret) {
	case windows.ERROR_FILE_NOT_FOUND, windows.ERROR_PATH_NOT_FOUND, 0x7C /* DE_INVALIDFILES */ :
		return ErrRecycleNotFound
	case windows.ERROR_ACCESS_DENIED, windows.ERROR_SHARING_VIOLATION, 0x78 /* DE_ACCESSDENIEDSRC */ :
		return ErrRecycleDenied
	}
	return fmt.Errorf("SHFileOperationW: 0x%x", ret)
}

// bitBucket, birimin geri dönüşüm ayarlarını okur: NukeOnDelete ve
// MaxCapacity (MB; yoksa -1 = bilinmiyor).
func bitBucket(root *uint16) (nuke bool, maxBytes int64) {
	maxBytes = -1
	buf := make([]uint16, 64)
	if err := windows.GetVolumeNameForVolumeMountPoint(root, &buf[0], uint32(len(buf))); err != nil {
		return false, -1
	}
	vol := windows.UTF16ToString(buf) // \\?\Volume{GUID}\
	i, j := strings.IndexByte(vol, '{'), strings.IndexByte(vol, '}')
	if i < 0 || j < i {
		return false, -1
	}
	k, err := registry.OpenKey(registry.CURRENT_USER,
		`Software\Microsoft\Windows\CurrentVersion\Explorer\BitBucket\Volume\`+vol[i:j+1], registry.QUERY_VALUE)
	if err != nil {
		return false, -1
	}
	defer k.Close()
	if v, _, err := k.GetIntegerValue("NukeOnDelete"); err == nil && v != 0 {
		nuke = true
	}
	if v, _, err := k.GetIntegerValue("MaxCapacity"); err == nil {
		maxBytes = int64(v) << 20
	}
	return nuke, maxBytes
}

// itemSize, öğenin bayt boyutudur; klasörde içerik toplanır (bağlar
// izlenmez). Ölçülemezse -1.
func itemSize(p string, fi os.FileInfo) int64 {
	if !fi.IsDir() {
		return fi.Size()
	}
	var total int64
	n := 0
	err := filepath.WalkDir(p, func(_ string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		if n++; n > maxSizeWalk {
			return errors.New("çok fazla girdi")
		}
		if d.Type().IsRegular() {
			info, err := d.Info()
			if err != nil {
				return err
			}
			total += info.Size()
		}
		return nil
	})
	if err != nil {
		return -1
	}
	return total
}
