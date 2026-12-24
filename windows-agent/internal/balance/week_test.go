package balance

import (
	"errors"
	"testing"
	"time"
)

func TestWeek(t *testing.T) {
	r := newRig(t) // 2027-01-10, 12.00 TR
	r.limit(60, ActionWarn)
	game := App{Keys: []string{"steam:1"}, Name: "Yarış"}
	r.front(game)
	r.run(30 * time.Minute)
	if err := r.Give(kid, 0, 15); err != nil {
		t.Fatal(err)
	}
	near := func(what string, got, want time.Duration) {
		t.Helper()
		if (got - want).Abs() > 3*tickEvery {
			t.Errorf("%s: %v, beklenen %v", what, got, want)
		}
	}
	// Gece yarısını kapsayan kapalı süre iki güne bölünür (TR 23.00–02.00).
	end := time.Date(2027, 1, 8, 23, 0, 0, 0, time.UTC)
	if err := r.s.addOff(end, 3*time.Hour); err != nil {
		t.Fatal(err)
	}
	w, err := r.Week(kid, 0)
	if err != nil {
		t.Fatal(err)
	}
	if len(w.Days) != 7 || w.Days[0].Day != "2027-01-04" || w.Days[6].Day != "2027-01-10" {
		t.Fatalf("günler %+v", w.Days)
	}
	near("bugün", w.Days[6].Used, 30*time.Minute)
	near("ek süre", w.Days[6].Extra, 15*time.Minute)
	near("cuma", w.Days[4].Off, time.Hour)
	near("cumartesi", w.Days[5].Off, 2*time.Hour)
	if len(w.Apps) != 1 || w.Apps[0].Name != "Yarış" || w.Previous != 0 {
		t.Errorf("uygulamalar %+v, önceki %v", w.Apps, w.Previous)
	}
	near("oyun", w.Categories[CategoryGame], 30*time.Minute)

	r.act.App = nil
	r.wall, r.up = r.wall.Add(7*24*time.Hour), r.up+7*24*time.Hour
	r.run(tickEvery)
	if w, err = r.Week(kid, 0); err != nil {
		t.Fatal(err)
	}
	near("önceki hafta", w.Previous, 30*time.Minute)
	if len(w.Apps) != 0 || w.Days[6].Extra != 0 {
		t.Errorf("yeni hafta %+v", w)
	}
	if w, err = r.Week(kid, 1); err != nil || len(w.Apps) != 1 {
		t.Errorf("geçen hafta %+v %v", w, err)
	}
	if _, err := r.Week(kid, MaxWeeksBack+1); !errors.Is(err, ErrInvalid) {
		t.Errorf("çok eski: %v", err)
	}
	if _, err := r.Week("S-1-yok", 0); !errors.Is(err, ErrUnknown) {
		t.Errorf("bilinmeyen: %v", err)
	}
}
