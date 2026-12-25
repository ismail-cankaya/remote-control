package screen

import (
	"encoding/json"
	"errors"
	"fmt"
	"sync"
	"sync/atomic"
	"time"

	"github.com/pion/ice/v4"
	"github.com/pion/interceptor"
	"github.com/pion/webrtc/v4"
	"github.com/pion/webrtc/v4/pkg/media"

	"remotecontrol/windows-agent/internal/ipc"
)

// ErrBadSDP: kumandanın cevap SDP'si çözülemedi ya da uygulanamadı.
var ErrBadSDP = errors.New("screen: geçersiz SDP")

// Source, medya çerçevesi kaynağıdır (ipc.MediaReader uyar).
type Source interface {
	Next() (kind byte, payload []byte, err error)
}

// StreamConfig, yayın uç noktasının ayarlarıdır.
type StreamConfig struct {
	OnInput       func([]byte)                            // input DataChannel mesajı
	OnState       func(webrtc.PeerConnectionState)        // bağlantı durumu
	OnHelperEvent func(name string, data json.RawMessage) // medya borusundan yardımcı olayı
	GatherTimeout time.Duration                           // aday toplama sınırı (2 sn)
}

// FrameDuration, 30 fps'te bir karenin süresidir.
const FrameDuration = time.Second / 30

// Stream, ajanın WebRTC uç noktasıdır: tek H.264 izi ve `input` DataChannel'ı (ADR-0027).
type Stream struct {
	cfg   StreamConfig
	pc    *webrtc.PeerConnection
	track *webrtc.TrackLocalStaticSample

	recMu sync.Mutex
	rec   atomic.Pointer[recorder] // sürerken dolu (ADR-0096)

	closeOnce sync.Once
}

// NewStream uç noktayı kurar: yalnız UDP4 yerel adaylar, mDNS yalnız sorgu, H.264
// (42e01f, packetization-mode=1). Bağlantı 5 sn sessiz kalırsa `disconnected`, 10 sn'de
// `failed` olur.
func NewStream(cfg StreamConfig) (*Stream, error) {
	if cfg.GatherTimeout <= 0 {
		cfg.GatherTimeout = 2 * time.Second
	}
	me := &webrtc.MediaEngine{}
	codec := webrtc.RTPCodecParameters{
		RTPCodecCapability: webrtc.RTPCodecCapability{
			MimeType:     webrtc.MimeTypeH264,
			ClockRate:    90000,
			SDPFmtpLine:  "level-asymmetry-allowed=1;packetization-mode=1;profile-level-id=42e01f",
			RTCPFeedback: []webrtc.RTCPFeedback{{Type: "nack"}, {Type: "nack", Parameter: "pli"}, {Type: "goog-remb"}},
		},
		PayloadType: 102,
	}
	if err := me.RegisterCodec(codec, webrtc.RTPCodecTypeVideo); err != nil {
		return nil, err
	}
	reg := &interceptor.Registry{}
	if err := webrtc.RegisterDefaultInterceptors(me, reg); err != nil {
		return nil, err
	}
	se := webrtc.SettingEngine{}
	se.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	se.SetICEMulticastDNSMode(ice.MulticastDNSModeQueryOnly)
	se.SetICETimeouts(5*time.Second, 5*time.Second, 2*time.Second)
	api := webrtc.NewAPI(webrtc.WithMediaEngine(me), webrtc.WithInterceptorRegistry(reg), webrtc.WithSettingEngine(se))

	pc, err := api.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		return nil, err
	}
	s := &Stream{cfg: cfg, pc: pc}
	track, err := webrtc.NewTrackLocalStaticSample(codec.RTPCodecCapability, "video", "screen")
	if err != nil {
		pc.Close()
		return nil, err
	}
	s.track = track
	sender, err := pc.AddTrack(track)
	if err != nil {
		pc.Close()
		return nil, err
	}
	go func() { // RTCP okunmazsa NACK/rapor işlenmez
		buf := make([]byte, 1500)
		for {
			if _, _, err := sender.Read(buf); err != nil {
				return
			}
		}
	}()
	ordered := true
	dc, err := pc.CreateDataChannel("input", &webrtc.DataChannelInit{Ordered: &ordered})
	if err != nil {
		pc.Close()
		return nil, err
	}
	dc.OnMessage(func(m webrtc.DataChannelMessage) {
		if cfg.OnInput != nil {
			cfg.OnInput(m.Data)
		}
	})
	pc.OnConnectionStateChange(func(st webrtc.PeerConnectionState) {
		if cfg.OnState != nil {
			cfg.OnState(st)
		}
	})
	return s, nil
}

// Offer teklif SDP'sini, adaylar toplanınca (en çok GatherTimeout) döner.
func (s *Stream) Offer() (string, error) {
	offer, err := s.pc.CreateOffer(nil)
	if err != nil {
		return "", err
	}
	done := webrtc.GatheringCompletePromise(s.pc)
	if err := s.pc.SetLocalDescription(offer); err != nil {
		return "", err
	}
	select {
	case <-done:
	case <-time.After(s.cfg.GatherTimeout):
	}
	return s.pc.LocalDescription().SDP, nil
}

// Answer kumandanın cevabını uygular.
func (s *Stream) Answer(sdp string) error {
	if err := s.pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeAnswer, SDP: sdp}); err != nil {
		return fmt.Errorf("%w: %v", ErrBadSDP, err)
	}
	return nil
}

// Pump, kaynak bitene kadar okur: video baytları erişim birimlerine (kare) toplanıp iz'e yazılır,
// yardımcı olayları OnHelperEvent'e verilir.
func (s *Stream) Pump(src Source) {
	sp := &auSplitter{emit: func(au []byte) {
		_ = s.track.WriteSample(media.Sample{Data: au, Duration: FrameDuration})
		if r := s.rec.Load(); r != nil {
			r.frame(au, time.Now())
		}
	}}
	for {
		kind, p, err := src.Next()
		if err != nil {
			return
		}
		switch kind {
		case ipc.MediaVideo:
			sp.write(p)
		case ipc.MediaEvent:
			var ev struct {
				Event string          `json:"event"`
				Data  json.RawMessage `json:"data"`
			}
			if json.Unmarshal(p, &ev) != nil || ev.Event == "" {
				continue
			}
			if ev.Data == nil {
				ev.Data = json.RawMessage("{}")
			}
			if s.cfg.OnHelperEvent != nil {
				s.cfg.OnHelperEvent(ev.Event, ev.Data)
			}
		}
	}
}

// Close bağlantıyı kapatır.
func (s *Stream) Close() error {
	var err error
	s.closeOnce.Do(func() { err = s.pc.Close() })
	return err
}

// auSplitter, sıralı Annex-B baytlarını NAL'lara, NAL'ları erişim birimlerine (kare) toplar.
// Bir NAL ancak sonraki başlangıç kodu gelince tamamlanır; bir kare, sonraki karenin ilk NAL'ı
// başlayınca verilir (en çok bir kare gecikme). Parametre kümeleri (SPS/PPS/SEI/AUD) sonraki
// kareyle birleşir; first_mb_in_slice != 0 olan dilimler aynı karede kalır.
type auSplitter struct {
	emit func(au []byte)
	buf  []byte // tamamlanmamış baytlar (başlangıç kodundan itibaren)
	au   []byte // toplanan kare
	vcl  bool   // au'da dilim var mı
}

var startCode = []byte{0, 0, 0, 1}

func (a *auSplitter) write(p []byte) {
	a.buf = append(a.buf, p...)
	for {
		start, scLen := findStart(a.buf, 0)
		if start < 0 {
			// Başlangıç kodu yok: son 3 bayt bölünmüş kod olabilir.
			if len(a.buf) > 3 {
				a.buf = a.buf[len(a.buf)-3:]
			}
			return
		}
		if start > 0 {
			a.buf = a.buf[start:]
		}
		next, _ := findStart(a.buf, scLen)
		if next < 0 {
			return
		}
		a.nal(a.buf[scLen:next])
		a.buf = a.buf[next:]
	}
}

// flush, bekleyen son NAL'ı ve kareyi verir (akış bitince).
func (a *auSplitter) flush() {
	if start, scLen := findStart(a.buf, 0); start >= 0 && len(a.buf) > start+scLen {
		a.nal(a.buf[start+scLen:])
	}
	a.buf = nil
	a.emitAU()
}

func (a *auSplitter) nal(n []byte) {
	if len(n) == 0 {
		return
	}
	typ := n[0] & 0x1F
	isVCL := typ >= 1 && typ <= 5
	switch {
	case isVCL && len(n) > 1 && n[1]&0x80 != 0 && a.vcl:
		a.emitAU() // first_mb_in_slice == 0: yeni kare
	case !isVCL && a.vcl:
		a.emitAU() // kareden sonra parametre kümesi: yeni erişim birimi
	}
	a.au = append(a.au, startCode...)
	a.au = append(a.au, n...)
	if isVCL {
		a.vcl = true
	}
}

func (a *auSplitter) emitAU() {
	if a.vcl && len(a.au) > 0 {
		a.emit(a.au)
	}
	a.au = nil
	a.vcl = false
}

// findStart, from'dan itibaren ilk başlangıç kodunu (00 00 01 ya da 00 00 00 01) bulur.
func findStart(b []byte, from int) (int, int) {
	for i := from; i+2 < len(b); i++ {
		if b[i] == 0 && b[i+1] == 0 {
			if b[i+2] == 1 {
				if i > from && b[i-1] == 0 {
					return i - 1, 4
				}
				return i, 3
			}
		}
	}
	return -1, 0
}
