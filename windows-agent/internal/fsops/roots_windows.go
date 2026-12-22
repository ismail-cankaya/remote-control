//go:build windows

package fsops

import (
	"fmt"

	"golang.org/x/sys/windows"
)

// Roots, fs.roots sonucudur: yerel sabit ve çıkarılabilir sürücüler, ardından
// etkin kullanıcının var olan Masaüstü/Belgeler/İndirilenler klasörleri.
// Allowed verilmişse yalnız izinli kökler döner.
func (f *FS) Roots() ([]Root, error) {
	var out []Root
	if len(f.allowed) > 0 {
		for _, a := range f.allowed {
			if _, err := attrs(a); err != nil {
				continue
			}
			r := Root{Path: a, Label: a[stringsLastSep(a)+1:], Kind: "drive"}
			addSpace(&r)
			out = append(out, r)
		}
		return out, nil
	}
	mask, err := windows.GetLogicalDrives()
	if err != nil {
		return nil, err
	}
	for i := 0; i < 26; i++ {
		if mask&(1<<i) == 0 {
			continue
		}
		p := fmt.Sprintf(`%c:\`, 'A'+i)
		u, _ := windows.UTF16PtrFromString(p)
		t := windows.GetDriveType(u)
		if t != windows.DRIVE_FIXED && t != windows.DRIVE_REMOVABLE {
			continue
		}
		r := Root{Path: p, Kind: "drive"}
		if !addSpace(&r) {
			continue // ortamı olmayan çıkarılabilir sürücü
		}
		name := volumeName(u)
		if name == "" {
			name = "Yerel Disk"
			if t == windows.DRIVE_REMOVABLE {
				name = "Çıkarılabilir Disk"
			}
		}
		r.Label = fmt.Sprintf("%s (%c:)", name, 'A'+i)
		out = append(out, r)
	}
	if f.profile != nil {
		if prof, ok := f.profile(); ok {
			for _, k := range []struct{ kind, sub, label string }{
				{"desktop", "Desktop", "Masaüstü"},
				{"documents", "Documents", "Belgeler"},
				{"downloads", "Downloads", "İndirilenler"},
				{"pictures", "Pictures", "Resimler"},
			} {
				p, err := f.Resolve(joinPath(prof, k.sub), false)
				if err != nil {
					continue
				}
				if a, err := attrs(p); err != nil || a&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
					continue
				}
				out = append(out, Root{Path: p, Label: k.label, Kind: k.kind})
			}
		}
	}
	return out, nil
}

func stringsLastSep(p string) int {
	for i := len(p) - 1; i >= 0; i-- {
		if p[i] == '\\' {
			return i
		}
	}
	return -1
}

func addSpace(r *Root) bool {
	u, _ := windows.UTF16PtrFromString(r.Path)
	var free, total, totalFree uint64
	if err := windows.GetDiskFreeSpaceEx(u, &free, &total, &totalFree); err != nil {
		return false
	}
	r.TotalBytes, r.FreeBytes = &total, &free
	return true
}

func volumeName(root *uint16) string {
	buf := make([]uint16, windows.MAX_PATH+1)
	if err := windows.GetVolumeInformation(root, &buf[0], uint32(len(buf)), nil, nil, nil, nil, 0); err != nil {
		return ""
	}
	return windows.UTF16ToString(buf)
}
