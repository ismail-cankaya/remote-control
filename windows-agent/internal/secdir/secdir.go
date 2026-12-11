// Package secdir, ajanın sırlarını tuttuğu klasörü ve dosyaları Windows güvenlik
// tanımlayıcılarıyla korur: önceden oluşturulmuş, bağlantılı (junction/symlink/hard link)
// veya yabancı sahipli yollar üzerinden yazmayı reddeder.
package secdir

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	// ErrUntrustedDir: klasör reparse point (junction/symlink), klasör değil veya sahibi izinli değil.
	ErrUntrustedDir = errors.New("güvenilmeyen klasör")
	// ErrUntrustedFile: dosya reparse point veya birden fazla adı (hard link) var.
	ErrUntrustedFile = errors.New("güvenilmeyen dosya")
)

// baseDACL: yalnız SYSTEM ve Administrators tam erişim; devralma kapalı (P), alt öğelere geçer (OICI).
const baseDACL = "D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)"

// Options, klasör denetiminin ayarlarıdır.
type Options struct {
	// Owner, yeni oluşturulan klasörün sahibi (SDDL kısaltması, örn. "BA"); boşsa oluşturan.
	Owner string
	// AllowedOwners, var olan klasör için kabul edilen sahipler.
	AllowedOwners []*windows.SID
	// ExtraSDDL, temel DACL'ye eklenen ACE'ler (testler ve geliştirme aracı için).
	ExtraSDDL string
}

// ProductionOptions: sahip Administrators; SYSTEM veya Administrators sahipli klasör kabul edilir.
func ProductionOptions() Options {
	system, _ := windows.CreateWellKnownSid(windows.WinLocalSystemSid)
	admins, _ := windows.CreateWellKnownSid(windows.WinBuiltinAdministratorsSid)
	return Options{Owner: "BA", AllowedOwners: []*windows.SID{system, admins}}
}

func (o Options) sddl() string {
	s := baseDACL + o.ExtraSDDL
	if o.Owner != "" {
		s = "O:" + o.Owner + s
	}
	return s
}

// Ensure, path klasörünü yoksa korumalı DACL ile oluşturur. Varsa önce güvenilirliğini
// denetler (reparse point değil, klasör, sahibi izinli; alt öğelerin hiçbiri bağlantı değil
// ve hepsinin sahibi izinli) ve korumalı DACL'yi yeniden uygular.
func Ensure(path string, opt Options) error {
	sd, err := windows.SecurityDescriptorFromString(opt.sddl())
	if err != nil {
		return fmt.Errorf("güvenlik tanımlayıcısı: %w", err)
	}
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		return err
	}
	p, err := windows.UTF16PtrFromString(path)
	if err != nil {
		return err
	}
	sa := &windows.SecurityAttributes{Length: uint32(unsafe.Sizeof(windows.SecurityAttributes{})), SecurityDescriptor: sd}
	err = windows.CreateDirectory(p, sa)
	if errors.Is(err, windows.ERROR_INVALID_OWNER) && opt.Owner != "" {
		// Belirteç bu sahibi atayamıyorsa oluşturan sahip olur (SYSTEM/Administrators zaten izinli).
		noOwner := opt
		noOwner.Owner = ""
		if sd2, err2 := windows.SecurityDescriptorFromString(noOwner.sddl()); err2 == nil {
			sa.SecurityDescriptor = sd2
			err = windows.CreateDirectory(p, sa)
		}
	}
	if err == nil {
		return nil
	}
	if !errors.Is(err, windows.ERROR_ALREADY_EXISTS) {
		return fmt.Errorf("klasör oluşturulamadı %s: %w", path, err)
	}

	attrs, err := windows.GetFileAttributes(p)
	if err != nil {
		return err
	}
	if attrs&windows.FILE_ATTRIBUTE_REPARSE_POINT != 0 || attrs&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
		return fmt.Errorf("%w: %s bağlantı (junction/symlink) veya klasör değil", ErrUntrustedDir, path)
	}
	owner, err := ownerOf(path)
	if err != nil {
		return err
	}
	if !ownerAllowed(owner, opt.AllowedOwners) {
		return fmt.Errorf("%w: %s sahibi %s; klasörü silip servisi yeniden başlatın", ErrUntrustedDir, path, owner)
	}
	// Klasör önceden (ör. Faz 0'da) standart kullanıcıların dosya oluşturabildiği izinlerle
	// var olmuş olabilir: içine bırakılmış dosyalar (bilinen token özetli paired.json, kullanıcının
	// anahtarıyla kimlik) DACL yeniden uygulansa da sahiplerinde kalır. Tüm alt öğeler denetlenir.
	if err := checkChildren(path, opt); err != nil {
		return err
	}
	dacl, _, err := sd.DACL()
	if err != nil {
		return err
	}
	if err := windows.SetNamedSecurityInfo(path, windows.SE_FILE_OBJECT,
		windows.DACL_SECURITY_INFORMATION|windows.PROTECTED_DACL_SECURITY_INFORMATION, nil, nil, dacl, nil); err != nil {
		return fmt.Errorf("klasör izinleri uygulanamadı: %w", err)
	}
	return nil
}

// ownerOf, yolun sahibini döner (testlerde değiştirilebilir).
var ownerOf = func(path string) (*windows.SID, error) {
	sd, err := windows.GetNamedSecurityInfo(path, windows.SE_FILE_OBJECT, windows.OWNER_SECURITY_INFORMATION)
	if err != nil {
		return nil, err
	}
	owner, _, err := sd.Owner()
	return owner, err
}

// checkChildren, dir altındaki her öğenin reparse point olmadığını ve sahibinin izinli
// olduğunu denetler; reparse point'lerin içine inilmez.
func checkChildren(dir string, opt Options) error {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return err
	}
	for _, e := range entries {
		child := filepath.Join(dir, e.Name())
		p, err := windows.UTF16PtrFromString(child)
		if err != nil {
			return err
		}
		attrs, err := windows.GetFileAttributes(p)
		if err != nil {
			return err
		}
		if attrs&windows.FILE_ATTRIBUTE_REPARSE_POINT != 0 {
			return fmt.Errorf("%w: %s bir bağlantı (junction/symlink); klasörü silip servisi yeniden başlatın", ErrUntrustedDir, child)
		}
		owner, err := ownerOf(child)
		if err != nil {
			return err
		}
		if !ownerAllowed(owner, opt.AllowedOwners) {
			return fmt.Errorf("%w: %s sahibi %s; klasörü silip servisi yeniden başlatın", ErrUntrustedDir, child, owner)
		}
		if attrs&windows.FILE_ATTRIBUTE_DIRECTORY != 0 {
			if err := checkChildren(child, opt); err != nil {
				return err
			}
		}
	}
	return nil
}

func ownerAllowed(owner *windows.SID, allowed []*windows.SID) bool {
	for _, a := range allowed {
		if a != nil && owner.Equals(a) {
			return true
		}
	}
	return false
}

// OpenAppend, dosyayı (yoksa oluşturarak) sona ekleme kipinde açar. Yol bir reparse point
// (symlink) ise veya dosyanın birden fazla adı (hard link) varsa ErrUntrustedFile döner;
// böylece SYSTEM yetkisiyle başka bir dosyaya yazdırılamaz.
func OpenAppend(path string) (*os.File, error) {
	p, err := windows.UTF16PtrFromString(path)
	if err != nil {
		return nil, err
	}
	h, err := windows.CreateFile(p,
		windows.FILE_APPEND_DATA|windows.FILE_READ_ATTRIBUTES|windows.SYNCHRONIZE,
		windows.FILE_SHARE_READ|windows.FILE_SHARE_WRITE|windows.FILE_SHARE_DELETE,
		nil, windows.OPEN_ALWAYS,
		windows.FILE_ATTRIBUTE_NORMAL|windows.FILE_FLAG_OPEN_REPARSE_POINT, 0)
	if err != nil {
		return nil, fmt.Errorf("dosya açılamadı %s: %w", path, err)
	}
	var info windows.ByHandleFileInformation
	if err := windows.GetFileInformationByHandle(h, &info); err != nil {
		windows.CloseHandle(h)
		return nil, err
	}
	if info.FileAttributes&windows.FILE_ATTRIBUTE_REPARSE_POINT != 0 || info.NumberOfLinks > 1 {
		windows.CloseHandle(h)
		return nil, fmt.Errorf("%w: %s bağlantı (symlink/hard link)", ErrUntrustedFile, path)
	}
	return os.NewFile(uintptr(h), path), nil
}

// WriteFileAtomic, data'yı geçici dosyaya yazıp path'in yerine taşır (yarım yazılmış dosya kalmaz).
// extraACE boş değilse (örn. "(A;;FR;;;IU)") dosyaya açık ACE olarak eklenir; klasörden
// devralınan ACE'ler korunur.
func WriteFileAtomic(path string, data []byte, extraACE string) error {
	var suffix [6]byte
	if _, err := rand.Read(suffix[:]); err != nil {
		return err
	}
	tmp := path + ".tmp-" + hex.EncodeToString(suffix[:])
	tp, err := windows.UTF16PtrFromString(tmp)
	if err != nil {
		return err
	}
	h, err := windows.CreateFile(tp, windows.GENERIC_WRITE, 0, nil, windows.CREATE_NEW, windows.FILE_ATTRIBUTE_NORMAL, 0)
	if err != nil {
		return fmt.Errorf("geçici dosya oluşturulamadı: %w", err)
	}
	f := os.NewFile(uintptr(h), tmp)
	_, werr := f.Write(data)
	serr := f.Sync()
	cerr := f.Close()
	if err := errors.Join(werr, serr, cerr); err != nil {
		os.Remove(tmp)
		return err
	}
	if extraACE != "" {
		if err := addExplicitACE(tmp, extraACE); err != nil {
			os.Remove(tmp)
			return err
		}
	}
	dp, err := windows.UTF16PtrFromString(path)
	if err != nil {
		os.Remove(tmp)
		return err
	}
	if err := windows.MoveFileEx(tp, dp, windows.MOVEFILE_REPLACE_EXISTING|windows.MOVEFILE_WRITE_THROUGH); err != nil {
		os.Remove(tmp)
		return fmt.Errorf("dosya yerine taşınamadı: %w", err)
	}
	return nil
}

// addExplicitACE, dosyaya açık bir ACE ekler. UNPROTECTED_DACL_SECURITY_INFORMATION ile sistem,
// klasörden devralınan ACE'leri de DACL'ye yeniden ekler (CreateFile'a açık DACL verilince eklemez).
func addExplicitACE(path, ace string) error {
	sd, err := windows.SecurityDescriptorFromString("D:" + ace)
	if err != nil {
		return fmt.Errorf("güvenlik tanımlayıcısı: %w", err)
	}
	dacl, _, err := sd.DACL()
	if err != nil {
		return err
	}
	if err := windows.SetNamedSecurityInfo(path, windows.SE_FILE_OBJECT,
		windows.DACL_SECURITY_INFORMATION|windows.UNPROTECTED_DACL_SECURITY_INFORMATION, nil, nil, dacl, nil); err != nil {
		return fmt.Errorf("dosya izni eklenemedi: %w", err)
	}
	return nil
}
