package balance

import (
	"encoding/json"
	"errors"
	"time"
)

// Mola ve göz dinlendirme (5.6.13, ADR-0082). Aralıksız ekran başında geçen süreyi sayar; süre
// sınırından ayrıdır, sınıra sayılmayan uygulamada da işler. Sayaç bellektedir.

const (
	eyeEvery = 20 * time.Minute
	// eyeRest kadar dokunulmamışsa gözler dinlenmiş sayılır.
	eyeRest = 2 * time.Minute
	// away: bu kadar dokunulmayan ve ses gelmeyen ekranın başında kimse yok sayılır.
	away = time.Minute
	// breakSoon, zorunlu moladan önceki uyarıdır.
	breakSoon = time.Minute

	minBreakEvery, maxBreakEvery = 15, 240
	maxBreakLength               = 60
)

// Breaks, hesabın mola ayarıdır.
type Breaks struct {
	Eyes   bool `json:"eyes,omitempty"`   // 20 dakikada bir uzağa bakma hatırlatması
	Every  int  `json:"every,omitempty"`  // dakika; 0: mola yok
	Length int  `json:"length,omitempty"` // dakika
	Force  bool `json:"force,omitempty"`  // hatırlatma değil: mola boyunca ekran kararır
}

func (b Breaks) valid() bool {
	if b.Every == 0 {
		return b.Length == 0 && !b.Force
	}
	return b.Every >= minBreakEvery && b.Every <= maxBreakEvery && b.Length >= 1 && b.Length <= maxBreakLength
}

// rest, hesabın o anki mola durumudur; zamanlar Uptime'dır: uyku da moladır.
type rest struct {
	sat, eyes time.Duration // moladan ve göz dinlendirmeden beri ekran başında
	last      time.Duration // ekran başında görülen son an
	warned    bool          // zorunlu mola yaklaştı dendi
	until     time.Duration // süren zorunlu mola; 0: yok
	free      time.Duration // parolayla ertelendi
	freeDay   string        // parolayla bugünlük kaldırıldı
}

// breathe bir adım sayar. shade doluysa zorunlu mola sürüyor. mayTell: uyarı gösterilebilir;
// değilse sonraki adıma kalır. e.mu altında.
func (a *account) breathe(present bool, up, step time.Duration, mayTell bool) (left time.Duration, n *Notice) {
	b, r := a.breaks, &a.rest
	if b == (Breaks{}) {
		*r = rest{}
		return 0, nil
	}
	length := time.Duration(b.Length) * time.Minute
	if r.until > 0 {
		if up < r.until && b.Force {
			return r.until - up, nil
		}
		*r = rest{last: up, free: r.free, freeDay: r.freeDay}
	}
	if up-r.last >= length {
		r.sat, r.warned = 0, false
	}
	if up-r.last >= eyeRest {
		r.eyes = 0
	}
	if present {
		r.sat, r.eyes, r.last = r.sat+step, r.eyes+step, up
	}
	every := time.Duration(b.Every) * time.Minute
	switch {
	case b.Every == 0 || up < r.free || r.freeDay == a.day:
	case b.Force && r.sat >= every && r.warned:
		r.until = up + length
		return length, nil
	case b.Force && r.sat >= every && !mayTell:
		// Uyarı gösterilemiyor (yardımcı kapatılmış olabilir): molayı süresiz ertelemesin.
		r.warned, r.sat = true, every-breakSoon
	case b.Force && r.sat >= every-breakSoon && !r.warned && mayTell:
		// Uyarı gecikmişse mola da gecikir: her zaman breakSoon kadar önce söylenir.
		r.warned, r.sat = true, every-breakSoon
		return 0, &Notice{Kind: NoticeBreakSoon, Left: length, In: breakSoon, Action: ActionDim}
	case !b.Force && r.sat >= every && mayTell:
		r.sat, r.eyes = 0, 0
		return 0, &Notice{Kind: NoticeBreak, Left: length, Action: ActionWarn}
	}
	if b.Eyes && r.eyes >= eyeEvery && mayTell {
		r.eyes = 0
		return 0, &Notice{Kind: NoticeEyes, Action: ActionWarn}
	}
	return 0, nil
}

// skipBreak süren molayı bitirir ve d kadar, d 0 ise bugünlük yeni mola vermez.
func (e *Engine) skipBreak(a *account, d time.Duration) {
	a.rest = rest{last: e.o.Uptime()}
	if d > 0 {
		a.rest.free = e.o.Uptime() + d
	} else {
		a.rest.freeDay = a.day
	}
}

// SetBreaks hesabın mola ayarını değiştirir. Zorunlu mola ekranı karartır; sınır gibi, bilgisayarda
// başka bir yönetici ya da ortak hesap ister.
func (e *Engine) SetBreaks(sid string, b Breaks) error {
	if !b.valid() {
		return ErrInvalid
	}
	return e.changeGate(sid, func(a *account, list []Account) error {
		if b.Force {
			if err := e.canGate(a, list); err != nil {
				return err
			}
		}
		if err := e.s.saveBreaks(a, b); err != nil {
			return err
		}
		a.breaks, a.rest = b, rest{last: e.o.Uptime()}
		return nil
	})
}

func (s store) saveBreaks(a *account, b Breaks) error {
	raw := ""
	if b != (Breaks{}) {
		j, err := json.Marshal(b)
		if err != nil {
			return err
		}
		raw = string(j)
	}
	err := s.saveAccount(a)
	if err == nil {
		_, err = s.db.Exec(`UPDATE balance_accounts SET breaks = ? WHERE sid = ?`, raw, a.sid)
	}
	return err
}

func (s store) loadBreaks(accounts map[string]*account) (err error) {
	rows, err := s.db.Query(`SELECT sid, breaks FROM balance_accounts WHERE breaks <> ''`)
	if err != nil {
		return err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var sid, raw string
		if err := rows.Scan(&sid, &raw); err != nil {
			return err
		}
		if a := accounts[sid]; a != nil {
			if err := json.Unmarshal([]byte(raw), &a.breaks); err != nil {
				return err
			}
		}
	}
	return rows.Err()
}
