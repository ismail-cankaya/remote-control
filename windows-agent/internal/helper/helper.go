// Package helper, kullanıcı oturumunda çalışan rc-session yardımcısının
// işlerini (kilit, oturumu kapatma, ses, medya tuşları, aktif pencere) servisin
// boru isteklerine bağlar (protocol/README.md §8).
package helper

import (
	"context"
	"encoding/json"
	"errors"
	"strconv"
	"strings"
	"time"

	"remotecontrol/windows-agent/internal/ipc"
	"remotecontrol/windows-agent/internal/protocol"
	"remotecontrol/windows-agent/internal/screen/input"
)

// Ops, oturumdaki işletim sistemi işlemleridir.
type Ops interface {
	Lock() error
	Logoff(force bool) error
	Volume() (volume int, muted bool, err error)
	SetVolume(volume int) error
	SetMuted(muted bool) error
	MediaKey(vk uint16) error
	// Keys tuş bileşimini basıp bırakır (input.keys); tanınmayan tuş → input.ErrCombo.
	Keys(codes []string) error
	ActiveWindow() string
	// Recycle yolu kullanıcının Geri Dönüşüm Kutusu'na gönderir; geri
	// dönüşüm mümkün değilse kalıcı silmez, ErrRecycleUnavailable döner.
	Recycle(path string) error
	// ScreenIndicator, ekran yayını sürerken PC'de görünen göstergeyi açar/kapatır (Faz 5).
	ScreenIndicator(active, recording bool, viewer string) error
	// Monitors, monitör listesidir (screen.monitors, yayın yokken).
	Monitors() (any, error)
	// ConfirmElevation, PC'de yönetici kontrolü sorusunu gösterir (screen.confirm).
	ConfirmElevation(viewer string, timeout time.Duration) (approved, timedOut bool, err error)
}

// ConfirmTimeout, PC'deki yönetici kontrolü sorusunun süresidir.
const ConfirmTimeout = 60 * time.Second

type confirmResult struct {
	Approved bool   `json:"approved"`
	Reason   string `json:"reason,omitempty"`
}

// Recycle hataları; işleyici bunları yol başına sonuç koduna eşler.
var (
	ErrRecycleNotFound    = errors.New("helper: silinecek öğe yok")
	ErrRecycleDenied      = errors.New("helper: silme izni yok")
	ErrRecycleUnavailable = errors.New("helper: geri dönüşüm kutusuna gönderilemez")
)

// maxRecyclePaths, tek fs.recycle isteğindeki en fazla yol (§5.8 ile aynı).
const maxRecyclePaths = 500

type deleteResult struct {
	Path string `json:"path"`
	OK   bool   `json:"ok"`
	Code string `json:"code,omitempty"`
}

// validAbs: sürücü harfli mutlak yol, ".." veya "." bileşeni yok. Servis
// yolları zaten denetleyip çözer; bu yalnız savunma amaçlıdır.
func validAbs(p string) bool {
	if len(p) < 3 || p[1] != ':' || p[2] != '\\' || strings.ContainsAny(p, "/\x00") {
		return false
	}
	c := p[0] | 0x20
	if c < 'a' || c > 'z' {
		return false
	}
	for _, part := range strings.Split(p[3:], `\`) {
		if part == "." || part == ".." {
			return false
		}
	}
	return true
}

// recyclePrecheck, Windows'un sormadan kalıcı sileceği durumları reddeder:
// geri dönüşüm kutusu olmayan (sabit olmayan) sürücü, kutusu kapalı
// (NukeOnDelete) sürücü, kutu sınırından (maxBytes; -1 bilinmiyor) büyük
// veya boyutu ölçülemeyen (size -1) öğe.
func recyclePrecheck(fixed, nuke bool, maxBytes, size int64) error {
	switch {
	case !fixed:
		return ErrRecycleUnavailable
	case nuke:
		return ErrRecycleUnavailable
	case size < 0:
		return ErrRecycleUnavailable
	case maxBytes >= 0 && size > maxBytes:
		return ErrRecycleUnavailable
	}
	return nil
}

// MediaKeys, audio.mediaKey anahtarlarının sanal tuş kodlarıdır.
var MediaKeys = map[string]uint16{
	"playPause": 0xB3, // VK_MEDIA_PLAY_PAUSE
	"next":      0xB0, // VK_MEDIA_NEXT_TRACK
	"previous":  0xB1, // VK_MEDIA_PREV_TRACK
	"stop":      0xB2, // VK_MEDIA_STOP
}

// logoffDelay, session.logoff yanıtı servise ulaşsın diye beklenen süredir.
var logoffDelay = 500 * time.Millisecond

type sessionInfo struct {
	SessionID    uint32  `json:"sessionId"`
	User         string  `json:"user"`
	ActiveWindow *string `json:"activeWindow"`
}

type audioState struct {
	Volume int  `json:"volume"`
	Muted  bool `json:"muted"`
}

func invalid(msg string) *protocol.Error {
	return &protocol.Error{Code: protocol.CodeInvalidParams, Message: msg}
}

func unavailable(msg string) *protocol.Error {
	return &protocol.Error{Code: protocol.CodeUnavailable, Message: msg}
}

func fields(params json.RawMessage) (map[string]json.RawMessage, *protocol.Error) {
	var m map[string]json.RawMessage
	if err := json.Unmarshal(params, &m); err != nil || m == nil {
		return nil, invalid("Parametreler nesne olmalı")
	}
	return m, nil
}

func boolField(m map[string]json.RawMessage, key string, required bool) (bool, *protocol.Error) {
	raw, ok := m[key]
	if !ok {
		if required {
			return false, invalid(key + " gerekli")
		}
		return false, nil
	}
	switch string(raw) {
	case "true":
		return true, nil
	case "false":
		return false, nil
	}
	return false, invalid(key + " true/false olmalı")
}

// Handler, servisten gelen istekleri ops ile işler.
func Handler(ops Ops, sessionID uint32, user string) ipc.Handler {
	state := func() (any, *protocol.Error) {
		v, m, err := ops.Volume()
		if err != nil {
			return nil, unavailable("Ses aygıtına erişilemedi")
		}
		return audioState{Volume: v, Muted: m}, nil
	}
	return func(ctx context.Context, method string, params json.RawMessage) (any, *protocol.Error) {
		m, perr := fields(params)
		if perr != nil {
			return nil, perr
		}
		switch method {
		case "session.info":
			info := sessionInfo{SessionID: sessionID, User: user}
			if w := ops.ActiveWindow(); w != "" {
				info.ActiveWindow = &w
			}
			return info, nil
		case "session.lock":
			if err := ops.Lock(); err != nil {
				return nil, unavailable("Bilgisayar kilitlenemedi")
			}
			return struct{}{}, nil
		case "session.logoff":
			force, perr := boolField(m, "force", false)
			if perr != nil {
				return nil, perr
			}
			time.AfterFunc(logoffDelay, func() { _ = ops.Logoff(force) })
			return struct{}{}, nil
		case "fs.recycle":
			var paths []string
			if raw, ok := m["paths"]; !ok || json.Unmarshal(raw, &paths) != nil {
				return nil, invalid("paths dize dizisi olmalı")
			}
			if len(paths) == 0 || len(paths) > maxRecyclePaths {
				return nil, invalid("paths 1-500 yol içermeli")
			}
			for _, p := range paths {
				if !validAbs(p) {
					return nil, invalid("Geçersiz yol")
				}
			}
			results := make([]deleteResult, 0, len(paths))
			for _, p := range paths {
				r := deleteResult{Path: p, OK: true}
				switch err := ops.Recycle(p); {
				case err == nil:
				case errors.Is(err, ErrRecycleNotFound):
					r.OK, r.Code = false, protocol.CodeNotFound
				case errors.Is(err, ErrRecycleDenied):
					r.OK, r.Code = false, protocol.CodePermissionDenied
				default:
					r.OK, r.Code = false, protocol.CodeUnavailable
				}
				results = append(results, r)
			}
			return map[string]any{"results": results}, nil
		case "screen.indicator":
			active, perr := boolField(m, "active", true)
			if perr != nil {
				return nil, perr
			}
			recording, perr := boolField(m, "recording", false)
			if perr != nil {
				return nil, perr
			}
			var viewer string
			if raw, ok := m["viewer"]; ok && json.Unmarshal(raw, &viewer) != nil {
				return nil, invalid("viewer dize olmalı")
			}
			if r := []rune(viewer); len(r) > 64 {
				viewer = string(r[:64])
			}
			if err := ops.ScreenIndicator(active, recording, viewer); err != nil {
				return nil, unavailable("Ekran göstergesi gösterilemedi")
			}
			return struct{}{}, nil
		case "screen.confirm":
			var viewer string
			if raw, ok := m["viewer"]; ok && json.Unmarshal(raw, &viewer) != nil {
				return nil, invalid("viewer dize olmalı")
			}
			if r := []rune(viewer); len(r) > 64 {
				viewer = string(r[:64])
			}
			ok, timedOut, err := ops.ConfirmElevation(viewer, ConfirmTimeout)
			switch {
			case err != nil:
				return nil, unavailable("Soru gösterilemedi")
			case ok:
				return confirmResult{Approved: true}, nil
			case timedOut:
				return confirmResult{Reason: "timeout"}, nil
			}
			return confirmResult{Reason: "rejected"}, nil
		case "screen.monitors":
			mons, err := ops.Monitors()
			if err != nil {
				return nil, unavailable("Monitörler listelenemedi")
			}
			return map[string]any{"monitors": mons}, nil
		case "audio.get":
			return state()
		case "audio.set":
			raw, ok := m["volume"]
			if !ok {
				return nil, invalid("volume gerekli")
			}
			v, err := strconv.Atoi(string(raw))
			if err != nil || v < 0 || v > 100 {
				return nil, invalid("volume 0-100 arasında tam sayı olmalı")
			}
			if err := ops.SetVolume(v); err != nil {
				return nil, unavailable("Ses aygıtına erişilemedi")
			}
			return state()
		case "audio.mute":
			muted, perr := boolField(m, "muted", true)
			if perr != nil {
				return nil, perr
			}
			if err := ops.SetMuted(muted); err != nil {
				return nil, unavailable("Ses aygıtına erişilemedi")
			}
			return state()
		case "audio.mediaKey":
			var key string
			if raw, ok := m["key"]; !ok || json.Unmarshal(raw, &key) != nil {
				return nil, invalid("key gerekli")
			}
			vk, ok := MediaKeys[key]
			if !ok {
				return nil, invalid("Bilinmeyen medya tuşu")
			}
			if err := ops.MediaKey(vk); err != nil {
				return nil, unavailable("Medya tuşu gönderilemedi")
			}
			return struct{}{}, nil
		case "input.keys":
			var codes []string
			if raw, ok := m["keys"]; !ok || json.Unmarshal(raw, &codes) != nil {
				return nil, invalid("keys dize dizisi olmalı")
			}
			switch err := ops.Keys(codes); {
			case errors.Is(err, input.ErrCombo):
				return nil, invalid("keys 1-4 farklı ve bilinen tuş içermeli")
			case err != nil:
				return nil, unavailable("Tuşlar gönderilemedi")
			}
			return struct{}{}, nil
		}
		return nil, &protocol.Error{Code: protocol.CodeUnknownMethod, Message: "Bilinmeyen metot: " + method}
	}
}

// Run boruya bağlanır ve istekleri boru kapanana veya ctx bitene kadar işler.
func Run(ctx context.Context, pipe string, h ipc.Handler, checkServer func(ipc.ServerInfo) error) error {
	c, err := ipc.Dial(pipe, checkServer)
	if err != nil {
		return err
	}
	defer c.Close()
	return c.Serve(ctx, h)
}
