package helper

import (
	"context"
	"fmt"
	"sync"
	"time"
	"unicode/utf16"

	"remotecontrol/windows-agent/internal/lang"
)

const (
	// shadeWaitFor: ekranda bir şey yapılmazsa bekleyiş bu kadar sonra boş döner.
	shadeWaitFor = 20 * time.Second
	// shadeChooseFor: doğru paroladan sonra seçim yapılmazsa yeniden parola sorulur; hizmetteki
	// süreden (balance.chooseTime) uzun olamaz.
	shadeChooseFor = 55 * time.Second
	shadeMaxTyped  = 512
)

// ShadeInput, kararan ekranda yazılan parola ya da seçimdir.
type ShadeInput struct {
	Password string `json:"password,omitempty"`
	Choice   string `json:"choice,omitempty"`
}

// ShadeReply, hizmetin önceki girdiye yanıtıdır.
type ShadeReply struct {
	State   string `json:"state"` // "", keep, choose, done, wrong, wait, blank, error
	Left    int    `json:"left"`
	Seconds int    `json:"seconds"`
}

// shadePad, kararan ekranın parola kutusudur (ADR-0070). Yazılan yalnız bellektedir ve
// gönderilince silinir.
type shadePad struct {
	mu    sync.Mutex
	typed []uint16
	state string // "", choose, wrong, wait, blank, error
	left  int
	until time.Time // choose ve wait'in sonu
	busy  bool      // gönderildi, yanıt bekleniyor
	out   chan ShadeInput
}

func newShadePad() *shadePad {
	return &shadePad{typed: make([]uint16, 0, shadeMaxTyped), out: make(chan ShadeInput, 1)}
}

// padView, çizilecek durumdur.
type padView struct {
	typed  int
	choose bool
	hint   string
	locked bool // yanlış denemelerden sonra bekleniyor
	busy   bool
}

func (p *shadePad) clear() {
	clear(p.typed)
	p.typed = p.typed[:0]
}

// expire süresi geçen seçimi ve bekleyişi kaldırır. p.mu altında.
func (p *shadePad) expire(now time.Time) {
	if (p.state == "choose" || p.state == "wait") && !now.Before(p.until) {
		p.state = ""
		p.clear()
	}
}

func (p *shadePad) view(now time.Time) padView {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire(now)
	v := padView{typed: len(p.typed), choose: p.state == "choose", locked: p.state == "wait", busy: p.busy}
	switch p.state {
	case "wrong":
		v.hint = fmt.Sprintf(lang.T("Şifre yanlış. %d deneme kaldı.", "Wrong password. %d attempts left."), p.left)
	case "wait":
		s := int(p.until.Sub(now)/time.Second) + 1
		v.hint = fmt.Sprintf(lang.T("Çok fazla yanlış deneme. %d:%02d sonra yeniden denenebilir.", "Too many wrong attempts. Try again in %d:%02d."), s/60, s%60)
	case "blank":
		v.hint = lang.T("Bu Windows hesabının şifresi yok. Süreyi telefondan açın.", "This Windows account has no password. Give time from the phone.")
	case "error":
		v.hint = lang.T("Şifre denetlenemedi. Yeniden deneyin ya da süreyi telefondan açın.", "Couldn't check the password. Try again or give time from the phone.")
	}
	return v
}

// key yazılan bir UTF-16 birimidir (WM_CHAR).
func (p *shadePad) key(c uint16) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire(time.Now())
	if p.busy || p.state == "choose" || p.state == "wait" {
		return
	}
	switch {
	case c == 8: // geri sil; vekil çift tek harftir
		n := len(p.typed)
		if n > 1 && utf16.IsSurrogate(rune(p.typed[n-1])) {
			n--
		}
		if n > 0 {
			p.typed[n-1] = 0
			p.typed = p.typed[:n-1]
		}
	case c == 27 || c == 127: // Esc, Ctrl+geri sil
		p.clear()
	case c >= 32 && len(p.typed) < shadeMaxTyped:
		if p.state != "" { // yeni denemeyle eski uyarı kalkar
			p.state = ""
		}
		p.typed = append(p.typed, c)
	}
}

func (p *shadePad) send(in ShadeInput) {
	select { // okunmamış eski girdi atılır
	case <-p.out:
	default:
	}
	p.out <- in
	p.busy = true
}

// submit yazılan parolayı gönderir.
func (p *shadePad) submit() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire(time.Now())
	if p.busy || len(p.typed) == 0 || p.state == "choose" || p.state == "wait" {
		return
	}
	p.send(ShadeInput{Password: string(utf16.Decode(p.typed))})
	p.clear()
}

// choose doğru paroladan sonraki seçimi gönderir; boş seçim vazgeçmektir.
func (p *shadePad) choose(c string) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.expire(time.Now())
	if p.busy || p.state != "choose" {
		return
	}
	if c == "" {
		p.state = ""
		return
	}
	p.send(ShadeInput{Choice: c})
}

// reset pencere yeniden açılınca çağrılır.
func (p *shadePad) reset() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.clear()
	p.state, p.busy = "", false
	select {
	case <-p.out:
	default:
	}
}

// wait yanıtı gösterir ve yeni girdiyi bekler.
func (p *shadePad) wait(ctx context.Context, r ShadeReply, limit time.Duration) ShadeInput {
	p.mu.Lock()
	if r.State != "keep" {
		p.busy = false
		p.state, p.left = r.State, r.Left
		switch r.State {
		case "choose":
			p.until = time.Now().Add(shadeChooseFor)
		case "wait":
			p.until = time.Now().Add(time.Duration(r.Seconds) * time.Second)
		}
	}
	p.mu.Unlock()
	t := time.NewTimer(limit)
	defer t.Stop()
	select {
	case in := <-p.out:
		return in
	case <-t.C:
	case <-ctx.Done():
	}
	select { // süre dolarken gelen girdi beklemesin
	case in := <-p.out:
		return in
	default:
		return ShadeInput{}
	}
}
