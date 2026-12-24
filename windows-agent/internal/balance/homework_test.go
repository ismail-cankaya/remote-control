package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestHomework(t *testing.T) {
	r := newRig(t) // pazar 09.00 UTC, 12.00 TR
	ctx := context.Background()
	word := App{Keys: []string{"start:word"}, Name: "Word"}
	r.see(toy)
	now := r.local(r.accounts[kid], r.wall)
	m := now.Hour() * 60
	sunday, _ := DaysOf([]int{7})
	if err := r.SetHomework(kid, []Window{{Days: sunday, From: m, To: m}}); !errors.Is(err, ErrInvalid) {
		t.Fatalf("boş aralık: %v", err)
	}
	if err := r.SetHomework(kid, []Window{{Days: sunday, From: m, To: m + 60}}); err != nil {
		t.Fatal(err)
	}
	r.open()
	if v := r.see(word); v != nil {
		t.Errorf("ders uygulaması kapalı %+v", v)
	}
	r.zone = "NZ"                      // çocuk saat dilimini değiştirdi
	r.gateApp("file:oyun", AppAllowed) // izinli olması ödev saatinde yetmez
	want := openText(now, now.Add(time.Duration(60-now.Minute())*time.Minute))
	if v := r.see(toy); v == nil || !v.Homework || !v.Blocked || v.Until != want || v.Ask != "closed" {
		t.Fatalf("ödev saati %+v, beklenen bitiş %s", v, want)
	}
	if st := r.of(kid); st.Now.Reason != NowHomework || !st.Homework.On || !st.Limited {
		t.Errorf("durum %+v %+v", st.Now, st.Homework)
	}
	if r.see(App{Keys: []string{"file:sistem"}, Name: "Ayarlar", System: true}) != nil {
		t.Error("Windows'un uygulaması kapalı")
	}
	r.see(toy)
	r.shadeAsk = true
	r.run(tickEvery)
	if n := len(r.of(kid).Wants); n != 0 {
		t.Errorf("ödev saatinde %d istek gitti", n)
	}
	if err := r.SetCategory(ctx, "file:oyun", CategoryStudy); err != nil {
		t.Fatal(err)
	}
	if r.see(toy) != nil {
		t.Error("ders sayılan uygulama kapalı")
	}
	if err := r.SetCategory(ctx, "file:oyun", ""); err != nil {
		t.Fatal(err)
	}
	if err := r.SkipHomework(kid, true); err != nil {
		t.Fatal(err)
	}
	if r.see(toy) != nil || !r.of(kid).Homework.Skipped {
		t.Error("bugün uygulanmayacaktı")
	}
	if err := r.SkipHomework(kid, false); err != nil {
		t.Fatal(err)
	}
	if r.see(toy) == nil {
		t.Error("yeniden uygulanmadı")
	}
	r.run(time.Hour)
	if r.see(toy) != nil || r.of(kid).Homework.On {
		t.Error("saat bitince açılmadı")
	}
	if err := r.SetHomework(kid, nil); err != nil {
		t.Fatal(err)
	}
	r.gateApp("file:oyun", "")
	if r.of(kid).Limited {
		t.Error("kaldırılınca sınırlı kalmamalı")
	}
}

// Dersin öğle arası: ardışık aralıklar tek ödev saatidir, seçilmeyen gün ödev günü değildir.
func TestHomeworkUntil(t *testing.T) {
	r := newRig(t)
	a := r.accounts[kid]
	now := r.local(a, r.wall)
	m := now.Hour() * 60
	sunday, _ := DaysOf([]int{7})
	monday, _ := DaysOf([]int{1})
	a.homework = []Window{{sunday, m, m + 30}, {sunday, m + 30, m + 90}}
	if h := r.homeworkState(a, r.wall); !h.On || h.Until.Sub(now.Truncate(time.Hour)) != 90*time.Minute {
		t.Errorf("ardışık %+v", h)
	}
	a.homework = []Window{{monday, m, m + 30}}
	if h := r.homeworkState(a, r.wall); h.On {
		t.Errorf("seçilmeyen gün %+v", h)
	}
}
