package balance

import (
	"slices"
	"strings"
	"time"
)

// Tatiller (5.6.3, ADR-0072). Tatil günü hafta sonu gibi sayılır; bütün hesaplara ortaktır.

const (
	maxHolidays = 20
	// maxHolidayDays bir tatilin en uzunudur; yanlış yazılan yıl sınırları süresiz gevşetmesin.
	maxHolidayDays = 120
)

// Holiday, First ile Last arasındaki günlerdir (ikisi dahil, "2006-01-02").
type Holiday struct{ First, Last string }

func (h Holiday) valid() bool {
	a, err1 := time.Parse(dayFormat, h.First)
	b, err2 := time.Parse(dayFormat, h.Last)
	return err1 == nil && err2 == nil && !b.Before(a) && b.Sub(a) < maxHolidayDays*24*time.Hour
}

type calendar []Holiday

func (c calendar) holiday(day string) bool {
	return slices.ContainsFunc(c, func(h Holiday) bool { return h.First <= day && day <= h.Last })
}

// weekday, t gününün hangi hafta günü gibi sayıldığıdır (0 pazartesi). Tatil cumartesi, ertesi
// günü okul olan tatil pazar, ertesi günü tatil olan okul günü cuma gibidir.
func (c calendar) weekday(t time.Time) int {
	own := (int(t.Weekday()) + 6) % 7
	today, next := c.holiday(t.Format(dayFormat)), c.holiday(t.AddDate(0, 0, 1).Format(dayFormat))
	if !today && !next {
		return own
	}
	off, offNext := today || own >= 5, next || own == 4 || own == 5
	switch {
	case off && offNext:
		return 5
	case off:
		return 6
	case offNext:
		return 4
	}
	return own
}

func (c calendar) has(d Days, t time.Time) bool { return d&(1<<c.weekday(t)) != 0 }

// Holidays kayıtlı tatillerdir, tarih sırasında.
func (e *Engine) Holidays() []Holiday {
	e.mu.Lock()
	defer e.mu.Unlock()
	return slices.Clone(e.holidays)
}

// SetHolidays tatilleri değiştirir; geçmişte kalanlar atılır.
func (e *Engine) SetHolidays(list []Holiday) error {
	if slices.ContainsFunc(list, func(h Holiday) bool { return !h.valid() }) {
		return ErrInvalid
	}
	// Dünkü tatil bugüne taşan kullanım saatini etkiler.
	keep := e.o.Now().UTC().AddDate(0, 0, -2).Format(dayFormat)
	next := slices.DeleteFunc(slices.Clone(calendar(list)), func(h Holiday) bool { return h.Last < keep })
	slices.SortFunc(next, func(a, b Holiday) int { return strings.Compare(a.First+a.Last, b.First+b.Last) })
	next = slices.CompactFunc(next, func(a, b Holiday) bool { return a.First == b.First && a.Last == b.Last })
	for i := 1; i < len(next); i++ {
		if next[i].First <= next[i-1].Last {
			return ErrInvalid // çakışıyor
		}
	}
	if len(next) > maxHolidays {
		return ErrTooMany
	}
	e.mu.Lock()
	err := e.s.saveHolidays(next)
	if err == nil {
		e.holidays = next
	}
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (s store) saveHolidays(list calendar) error {
	tx, err := s.db.Begin()
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.Exec(`DELETE FROM balance_holidays`); err != nil {
		return err
	}
	for _, h := range list {
		if _, err := tx.Exec(`INSERT INTO balance_holidays (first, last) VALUES (?, ?)`, h.First, h.Last); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (s store) loadHolidays() (calendar, error) {
	rows, err := s.db.Query(`SELECT first, last FROM balance_holidays ORDER BY first`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out calendar
	for rows.Next() {
		var h Holiday
		if err := rows.Scan(&h.First, &h.Last); err != nil {
			return nil, err
		}
		out = append(out, h)
	}
	return out, rows.Err()
}
