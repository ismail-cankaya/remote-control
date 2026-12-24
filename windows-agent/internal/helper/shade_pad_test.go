package helper

import (
	"context"
	"testing"
	"time"
)

func typeText(p *shadePad, s string) {
	for _, c := range s {
		p.key(uint16(c))
	}
}

func TestShadePad(t *testing.T) {
	p := newShadePad()
	ctx := context.Background()
	typeText(p, "gizlix")
	p.key(8)
	if v := p.view(time.Now()); v.typed != 5 {
		t.Fatalf("yazılan %+v", v)
	}
	p.submit()
	if in := p.wait(ctx, ShadeReply{State: "keep"}, time.Second); in.Password != "gizli" {
		t.Fatalf("gönderilen %+v", in)
	}
	if v := p.view(time.Now()); v.typed != 0 || !v.busy {
		t.Errorf("gönderilince silinmedi %+v", v)
	}
	typeText(p, "a") // yanıt beklenirken yazılmaz
	if in := p.wait(ctx, ShadeReply{State: "wrong", Left: 3}, 0); in != (ShadeInput{}) {
		t.Errorf("boş bekleyiş %+v", in)
	}
	if v := p.view(time.Now()); v.typed != 0 || v.hint != "Şifre yanlış. 3 deneme kaldı." {
		t.Errorf("yanlış parola %+v", v)
	}
	p.choose("free") // parola doğru değilken seçim olmaz
	if in := p.wait(ctx, ShadeReply{State: "keep"}, 0); in != (ShadeInput{}) {
		t.Errorf("parolasız seçim %+v", in)
	}
	p.wait(ctx, ShadeReply{State: "wait", Seconds: 300}, 0)
	typeText(p, "abc")
	p.submit()
	if v := p.view(time.Now()); v.typed != 0 || !v.locked {
		t.Errorf("beklerken yazıldı %+v", v)
	}
	if v := p.view(time.Now().Add(301 * time.Second)); v.locked || v.hint != "" {
		t.Errorf("süre bitince açılmadı %+v", v)
	}
	p.wait(ctx, ShadeReply{State: "choose"}, 0)
	if v := p.view(time.Now().Add(shadeChooseFor)); v.choose {
		t.Error("seçim ekranı açık kaldı")
	}
	p.wait(ctx, ShadeReply{State: "choose"}, 0)
	p.choose("60")
	if in := p.wait(ctx, ShadeReply{State: "keep"}, 0); in.Choice != "60" {
		t.Errorf("seçim %+v", in)
	}
}
