package balance

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"
)

func TestTasks(t *testing.T) {
	r := newRig(t)
	read := Task{Name: " Kitap oku ", Minutes: 20, Daily: true}
	if err := r.SaveTask(kid, read); !errors.Is(err, ErrNoLimit) {
		t.Fatalf("sınır yokken: %v", err)
	}
	r.limit(60, ActionLock)
	for _, bad := range []Task{{Name: " ", Minutes: 20}, {Name: "a", Minutes: 4}, {Name: strings.Repeat("ü", 61), Minutes: 20}, {Name: "a\nb", Minutes: 20}} {
		if err := r.SaveTask(kid, bad); !errors.Is(err, ErrInvalid) {
			t.Errorf("%q: %v", bad.Name, err)
		}
	}
	if err := r.SaveTask(kid, read); err != nil {
		t.Fatal(err)
	}
	if err := r.SaveTask(kid, Task{Name: "Odanı topla", Minutes: 15}); err != nil {
		t.Fatal(err)
	}
	one := func(i int) Task {
		t.Helper()
		return r.of(kid).Tasks[i]
	}
	id, once := one(0).ID, one(1).ID
	if one(0).Name != "Kitap oku" || id <= firstTask {
		t.Fatalf("görev %+v", one(0))
	}
	extra := func() time.Duration { return r.of(kid).Rules[0].Extra }
	if err := r.FinishTask(id); err != nil {
		t.Fatal(err)
	}
	if err := r.FinishTask(id); err != nil { // ikinci basış yeni istek değil
		t.Fatal(err)
	}
	if x := r.eventsOf(EventAsk); len(x) != 1 || x[0].Task != "Kitap oku" || x[0].Ask != id {
		t.Fatalf("olay %+v", x)
	}
	if one(0).State != TaskWaiting || extra() != 0 {
		t.Fatalf("onaysız süre verildi %+v %v", one(0), extra())
	}
	r.open()
	r.run(tickEvery)
	if err := r.AnswerTask(kid, id, true); err != nil {
		t.Fatal(err)
	}
	if one(0).State != TaskDone || extra() != 20*time.Minute {
		t.Errorf("onay %+v %v", one(0), extra())
	}
	r.run(tickEvery)
	if x := r.eventsOf(EventAskDone); len(x) != 1 || x[0].Ask != id {
		t.Errorf("bildirim kalkmalı %+v", x)
	}
	if err := r.AnswerTask(kid, id, true); !errors.Is(err, ErrAnswered) {
		t.Errorf("aynı gün ikinci onay: %v", err)
	}
	if err := r.FinishTask(id); !errors.Is(err, ErrAnswered) {
		t.Errorf("onaylanan görev yeniden bildirildi: %v", err)
	}
	r.open()
	if extra() != 20*time.Minute || one(0).State != TaskDone {
		t.Error("yeniden başlayınca kayboldu")
	}
	// Ebeveyn, bildirim gelmeden de onaylar; tek seferlik görev silinir.
	if err := r.AnswerTask(kid, once, true); err != nil {
		t.Fatal(err)
	}
	if n := len(r.of(kid).Tasks); n != 1 || extra() != 35*time.Minute {
		t.Errorf("tek seferlik: %d görev, %v", n, extra())
	}
	if w, err := r.Week(kid, 0); err != nil || w.Days[6].Extra != 35*time.Minute {
		t.Errorf("özet %+v %v", w, err)
	}
	// Ertesi gün görev yeniden yapılabilir, ek süre kalmaz.
	r.wall, r.up = r.wall.Add(24*time.Hour), r.up+24*time.Hour
	r.run(tickEvery)
	if one(0).State != "" || extra() != 0 {
		t.Errorf("ertesi gün %+v %v", one(0), extra())
	}
	if err := r.FinishTask(id); err != nil {
		t.Fatal(err)
	}
	if err := r.AnswerTask(kid, id, false); err != nil {
		t.Fatal(err)
	}
	if one(0).State != TaskDenied || extra() != 0 {
		t.Errorf("ret %+v", one(0))
	}
	if err := r.FinishTask(id); !errors.Is(err, ErrTooSoon) {
		t.Errorf("hemen yeniden: %v", err)
	}
	r.run(askAgain)
	if err := r.FinishTask(id); err != nil {
		t.Errorf("sonra yeniden: %v", err)
	}
	if err := r.RemoveTask(kid, id); err != nil || len(r.of(kid).Tasks) != 0 {
		t.Errorf("silinmedi: %v", err)
	}
}

func TestTaskForCategory(t *testing.T) {
	r := newRig(t)
	if err := r.Save(context.Background(), kid, "cat:game", 30, ActionDim); err != nil {
		t.Fatal(err)
	}
	if err := r.SaveTask(kid, Task{Name: "Ödev", Minutes: 30, App: "cat:game"}); err != nil {
		t.Fatal(err)
	}
	id := r.of(kid).Tasks[0].ID
	if err := r.Remove(kid, r.of(kid).Rules[0].ID); err != nil {
		t.Fatal(err)
	}
	if err := r.AnswerTask(kid, id, true); !errors.Is(err, ErrNoLimit) {
		t.Errorf("sınır kaldırılmış: %v", err)
	}
	if err := r.Save(context.Background(), kid, "cat:game", 30, ActionDim); err != nil {
		t.Fatal(err)
	}
	if err := r.AnswerTask(kid, id, true); err != nil || r.of(kid).Rules[0].Extra != 30*time.Minute {
		t.Errorf("%v %+v", err, r.of(kid).Rules)
	}
}
