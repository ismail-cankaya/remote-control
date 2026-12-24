// Package support, telefon ile bilgisayardaki masaüstü uygulaması arasındaki görüşmeyi yönetir:
// istek, bilgisayarda kabul, gösterge, sinyal iletimi ve bitiş (ADR-0067, protocol/README.md §5.22).
// Ses ve görüntü buradan geçmez; iki uygulama arasında doğrudan gider.
package support

import (
	"errors"
	"fmt"
	"slices"

	"github.com/pion/sdp/v3"
)

// Medium, görüşmede açılabilen bir ortamdır.
type Medium string

const (
	// PCMic bilgisayarın mikrofonudur ("Ses al").
	PCMic Medium = "pcMic"
	// AdminMic yöneticinin sesidir; bilgisayarda çalınır ("Ses gönder").
	AdminMic Medium = "adminMic"
	// PCCam bilgisayarın kamerasıdır ("Görüntü al").
	PCCam Medium = "pcCam"
	// AdminCam yöneticinin görüntüsüdür; bilgisayarda gösterilir ("Görüntü gönder").
	AdminCam Medium = "adminCam"
)

// all, ortamların her yerde kullanılan sırasıdır.
var all = []Medium{PCMic, AdminMic, PCCam, AdminCam}

// ErrBadMedia: liste boş, tanınmayan ya da yinelenen ortam içeriyor.
var ErrBadMedia = errors.New("support: geçersiz ortam listesi")

// ParseMedia listeyi doğrular ve sabit sırasına koyar.
func ParseMedia(names []string) ([]Medium, error) {
	var out []Medium
	for _, m := range all {
		if slices.Contains(names, string(m)) {
			out = append(out, m)
		}
	}
	if len(out) == 0 || len(out) != len(names) {
		return nil, ErrBadMedia
	}
	return out, nil
}

const maxSDP = 64 << 10

// checkSDP, tarifin izin verilenden çok ortam taşımadığını doğrular; pc: tarif bilgisayardan.
// Masaüstü uygulaması zaten yalnız kabul edileni açar; bu, ikinci kapıdır.
func checkSDP(raw string, pc bool, media []Medium) error {
	if raw == "" || len(raw) > maxSDP {
		return fmt.Errorf("%w: boyut", ErrBadSDP)
	}
	var d sdp.SessionDescription
	if err := d.UnmarshalString(raw); err != nil {
		return fmt.Errorf("%w: %v", ErrBadSDP, err)
	}
	if len(d.MediaDescriptions) == 0 {
		return fmt.Errorf("%w: ortam yok", ErrBadSDP)
	}
	for _, md := range d.MediaDescriptions {
		if md.MediaName.Port.Value == 0 {
			continue // kapalı ortam
		}
		fromPC, fromAdmin, ok := mediaOf(md.MediaName.Media)
		if !ok {
			return fmt.Errorf("%w: %s", ErrMediaNotAllowed, md.MediaName.Media)
		}
		send, recv := direction(&d, md)
		if !pc {
			send, recv = recv, send
		}
		if send && !slices.Contains(media, fromPC) || recv && !slices.Contains(media, fromAdmin) {
			return fmt.Errorf("%w: %s", ErrMediaNotAllowed, md.MediaName.Media)
		}
	}
	return nil
}

func mediaOf(kind string) (fromPC, fromAdmin Medium, ok bool) {
	switch kind {
	case "audio":
		return PCMic, AdminMic, true
	case "video":
		return PCCam, AdminCam, true
	}
	return "", "", false
}

// direction ortamın yönüdür; yazılmamışsa oturumunki, o da yoksa iki yön.
func direction(d *sdp.SessionDescription, md *sdp.MediaDescription) (send, recv bool) {
	for _, has := range []func(string) (string, bool){md.Attribute, d.Attribute} {
		for name, dir := range map[string][2]bool{"sendrecv": {true, true}, "sendonly": {true, false}, "recvonly": {false, true}, "inactive": {}} {
			if _, ok := has(name); ok {
				return dir[0], dir[1]
			}
		}
	}
	return true, true
}
