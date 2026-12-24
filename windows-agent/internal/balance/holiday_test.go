package balance

import (
	"context"
	"errors"
	"testing"
	"time"
)

// 2027-01-10 pazardır; 11 pazartesi.
func TestHolidayWeekday(t *testing.T) {
	c := calendar{{"2027-01-13", "2027-01-13"}, {"2027-01-25", "2027-01-29"}, {"2027-02-08", "2027-02-08"}}
	for day, want := range map[string]int{
		"2027-01-11": 0, // tatilsiz pazartesi
		"2027-01-12": 4, // ertesi gün tatil: cuma gibi
		"2027-01-13": 6, // ertesi gün okul: pazar gibi
		"2027-01-14": 3,
		"2027-01-24": 5, // pazar, ertesi gün tatil: cumartesi gibi
		"2027-01-25": 5,
		"2027-01-29": 5, // cuma tatil, ardından hafta sonu
		"2027-01-30": 5,
		"2027-01-31": 6,
		"2027-02-05": 4,
		"2027-02-07": 5,
		"2027-02-08": 6,
	} {
		d, _ := time.Parse(dayFormat, day)
		if got := c.weekday(d); got != want {
			t.Errorf("%s: %d, beklenen %d", day, got, want)
		}
	}
}

func TestDayMinutes(t *testing.T) {
	r := newRig(t)
	save := func(m int, d *DayMinutes) error {
		return r.SaveLimit(context.Background(), kid, "", m, ActionDim, LimitDays{Minutes: d})
	}
	// Bugün (pazar) 5 dakika, yarın 60.
	if err := save(30, &DayMinutes{60, 0, 0, 0, 0, 90, 5}); err != nil {
		t.Fatal(err)
	}
	if v := r.rule(); v.Today != 5 || v.Remaining != 5*time.Minute {
		t.Fatalf("bugün %+v", v.Verdict)
	}
	r.run(7 * time.Minute)
	if r.shade == nil || r.shade.Minutes != 5 {
		t.Fatalf("5 dakikada kararmalı: %+v", r.shade)
	}
	// Tatil eklenince bugün cumartesi gibi sayılır.
	if err := r.SetHolidays([]Holiday{{"2027-01-11", "2027-01-15"}}); err != nil {
		t.Fatal(err)
	}
	r.run(tickEvery)
	if v := r.rule(); r.shade != nil || v.Today != 90 {
		t.Fatalf("tatil öncesi pazar: %+v", v.Verdict)
	}
	// Eski uygulama günleri göndermez: korunur. Yeniden açılışta da durur.
	if err := save(45, nil); err != nil {
		t.Fatal(err)
	}
	r.open()
	if v := r.rule(); v.Minutes != 45 || v.DayMinutes[0] != 60 || v.Today != 90 {
		t.Fatalf("saklanmadı %+v", v)
	}
	// Ek süre o günün sınırına eklenir.
	r.run(tickEvery)
	if err := r.Ask("", r.rule().ID); err != nil {
		t.Fatal(err)
	}
	if err := r.Answer(kid, r.rule().ID, r.rule().Ask.ID, 15); err != nil {
		t.Fatal(err)
	}
	if v := r.rule(); v.Remaining < 95*time.Minute || v.Today != 90 {
		t.Fatalf("ek süre %+v", v.Verdict)
	}
	if err := save(30, &DayMinutes{-1}); !errors.Is(err, ErrInvalid) {
		t.Fatalf("eksi süre: %v", err)
	}
	if err := save(30, &DayMinutes{MaxMinutes + 1}); !errors.Is(err, ErrInvalid) {
		t.Fatalf("bir günden uzun: %v", err)
	}
}

// Okul gecesi 20:30, hafta sonu gecesi 23:00; tatil gecesi de 23:00.
func TestHolidayHours(t *testing.T) {
	r := Rule{Hours: []Window{{days(1, 2, 3, 4, 7), 9 * 60, 20*60 + 30}, {days(5, 6), 9 * 60, 23 * 60}}, Action: ActionDim}
	open := func(now time.Time) bool { return !EvaluateHours(r, now.Format(dayFormat), now, time.Time{}).Over }
	if open(at(12, 21, 0)) || !open(at(15, 21, 0)) {
		t.Fatal("tatilsiz hafta")
	}
	r.cal = calendar{{"2027-01-13", "2027-01-14"}}
	for d, want := range map[int]bool{11: false, 12: true, 13: true, 14: false, 15: true} {
		if got := open(at(d, 21, 0)); got != want {
			t.Errorf("%d ocak 21:00: %v", d, got)
		}
	}
}

func TestSetHolidays(t *testing.T) {
	r := newRig(t)
	for name, bad := range map[string][]Holiday{
		"ters":     {{"2027-01-12", "2027-01-11"}},
		"biçim":    {{"12.01.2027", "2027-01-13"}},
		"çok uzun": {{"2027-01-12", "2028-01-13"}},
		"çakışan":  {{"2027-01-12", "2027-01-20"}, {"2027-01-20", "2027-01-21"}},
	} {
		if err := r.SetHolidays(bad); !errors.Is(err, ErrInvalid) {
			t.Errorf("%s: %v", name, err)
		}
	}
	if err := r.SetHolidays([]Holiday{{"2027-02-01", "2027-02-05"}, {"2026-12-01", "2026-12-02"}, {"2027-01-20", "2027-01-20"}}); err != nil {
		t.Fatal(err)
	}
	r.open()
	if l := r.Holidays(); len(l) != 2 || l[0].First != "2027-01-20" || l[1].Last != "2027-02-05" {
		t.Fatalf("saklanan %v", l)
	}
}
