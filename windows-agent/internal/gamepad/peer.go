package gamepad

import (
	"errors"
	"fmt"
	"sync"
	"time"

	"github.com/pion/ice/v4"
	"github.com/pion/webrtc/v4"
)

// ErrBadSDP: kumandanın cevap SDP'si çözülemedi ya da uygulanamadı.
var ErrBadSDP = errors.New("gamepad: geçersiz SDP")

const gatherTimeout = 2 * time.Second

// peer, görüntüsüz WebRTC uç noktasıdır: tek `gamepad` DataChannel'ı, sırasız ve yeniden
// göndermesiz (ADR-0040 §8). Ağ kuralları ekran yayınıyla aynıdır: yalnız UDP4 yerel adaylar.
type peer struct {
	pc        *webrtc.PeerConnection
	dc        *webrtc.DataChannel
	closeOnce sync.Once
}

func newPeer(onMessage func([]byte), onState func(webrtc.PeerConnectionState)) (*peer, error) {
	se := webrtc.SettingEngine{}
	se.SetNetworkTypes([]webrtc.NetworkType{webrtc.NetworkTypeUDP4})
	se.SetICEMulticastDNSMode(ice.MulticastDNSModeQueryOnly)
	se.SetICETimeouts(5*time.Second, 5*time.Second, 2*time.Second)
	pc, err := webrtc.NewAPI(webrtc.WithSettingEngine(se)).NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		return nil, err
	}
	ordered, retransmits := false, uint16(0)
	dc, err := pc.CreateDataChannel("gamepad", &webrtc.DataChannelInit{Ordered: &ordered, MaxRetransmits: &retransmits})
	if err != nil {
		pc.Close()
		return nil, err
	}
	dc.OnMessage(func(m webrtc.DataChannelMessage) {
		if !m.IsString {
			onMessage(m.Data)
		}
	})
	pc.OnConnectionStateChange(onState)
	return &peer{pc: pc, dc: dc}, nil
}

func (p *peer) offer() (string, error) {
	o, err := p.pc.CreateOffer(nil)
	if err != nil {
		return "", err
	}
	done := webrtc.GatheringCompletePromise(p.pc)
	if err := p.pc.SetLocalDescription(o); err != nil {
		return "", err
	}
	select {
	case <-done:
	case <-time.After(gatherTimeout):
	}
	return p.pc.LocalDescription().SDP, nil
}

func (p *peer) answer(sdp string) error {
	if err := p.pc.SetRemoteDescription(webrtc.SessionDescription{Type: webrtc.SDPTypeAnswer, SDP: sdp}); err != nil {
		return fmt.Errorf("%w: %v", ErrBadSDP, err)
	}
	return nil
}

func (p *peer) send(b []byte) {
	if p.dc.ReadyState() == webrtc.DataChannelStateOpen {
		_ = p.dc.Send(b)
	}
}

func (p *peer) close() { p.closeOnce.Do(func() { _ = p.pc.Close() }) }
