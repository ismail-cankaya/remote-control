package balance

import (
	"context"
	"errors"
	"maps"
	"slices"
	"strings"
	"time"
	"unicode"
)

// Uygulama kategorileri (5.6.10, ADR-0079). Kategori sınırı, uygulaması "cat:<kategori>" adlı
// bir uygulama kuralıdır; süresi o kategorideki uygulamaların toplamıdır. Uygulamanın kategorisi
// tahmin edilir, elle düzeltilir ve bilgisayardaki bütün hesaplara ortaktır.

const (
	CategoryGame  = "game"
	CategoryVideo = "video"
	CategoryChat  = "chat"
	CategoryStudy = "study"
	// CategoryNone: elle "hiçbiri" seçildi; tahmin edilmez.
	CategoryNone = "none"

	categoryKey = "cat:"
	// maxCategorized elle seçilen uygulama sayısıdır.
	maxCategorized = 500
)

// Categories, sınır konabilen kategorilerdir.
var Categories = []string{CategoryGame, CategoryVideo, CategoryChat, CategoryStudy}

// Categorized, kategorisi elle seçilen uygulamadır; Category "none" olabilir.
type Categorized struct {
	App
}

func categoryName(c string) string {
	switch c {
	case CategoryGame:
		return "Oyunlar"
	case CategoryVideo:
		return "Video"
	case CategoryChat:
		return "Sohbet"
	}
	return "Ders"
}

// categoryApp, kategori sınırının uygulamasıdır; id kategori değilse ok=false.
func categoryApp(id string) (App, bool) {
	c, ok := strings.CutPrefix(id, categoryKey)
	if !ok || !slices.Contains(Categories, c) {
		return App{}, false
	}
	return App{Keys: []string{id}, Name: categoryName(c), Category: c}, true
}

// Category, kuralın kategorisidir; "" ise kategori sınırı değildir.
func (r Rule) Category() string {
	if r.whole() {
		return ""
	}
	c, _ := strings.CutPrefix(r.App.Keys[0], categoryKey)
	if c == r.App.Keys[0] {
		return ""
	}
	return c
}

// categoryOf uygulamanın kategorisidir; yoksa "". Elle seçilen önce asıl adıyla aranır. Dosyasından
// tanınan uygulama listeden başka adıyla seçilmiş olabilir: o ad da geçer. Tarayıcıdan kurulan
// uygulamanın asıl adı dosyası değildir, tarayıcınınkini almaz. Yardımcı yanıt vermezken yalnız
// dosyanın adı bilinir: o ad seçilen bir uygulamanınkiyse onunki geçer. e.mu altında.
func (e *Engine) categoryOf(a App) string {
	if len(a.Keys) == 0 {
		return ""
	}
	i := slices.IndexFunc(e.categorized, func(x Categorized) bool { return x.Keys[0] == a.Keys[0] })
	if i < 0 && byFile(a) {
		i = slices.IndexFunc(e.categorized, func(x Categorized) bool { return slices.Contains(a.Keys, x.Keys[0]) })
	}
	if i < 0 && len(a.Keys) == 1 {
		i = slices.IndexFunc(e.categorized, func(x Categorized) bool { return slices.Contains(x.Keys, a.Keys[0]) })
	}
	if i >= 0 {
		if c := e.categorized[i].Category; c != CategoryNone {
			return c
		}
		return ""
	}
	return guessCategory(a)
}

// byFile: uygulamanın asıl adı dosyasındandır.
func byFile(a App) bool {
	return strings.HasPrefix(a.Keys[0], "file:") || strings.HasPrefix(a.Keys[0], "exe:")
}

// appOf, süresi k adına yazılan uygulamadır. Sınır başka adından konmuşsa ad kuralınkidir: önce o
// adı taşıyan görülmüş uygulama, yoksa kuralınki. e.mu altında.
func (e *Engine) appOf(a *account, k string) App {
	if x, ok := e.apps[k]; ok {
		return x
	}
	for _, r := range a.rules {
		if r.whole() || r.App.Keys[0] != k {
			continue
		}
		for _, id := range slices.Sorted(maps.Keys(e.apps)) {
			if x := e.apps[id]; byFile(x) && slices.Contains(x.Keys, k) {
				return x
			}
		}
		return r.App
	}
	return App{Keys: []string{k}}
}

// tag öndeki uygulamanın kategorisini doldurur. e.mu altında.
func (e *Engine) tag(a *App) *App {
	if a == nil {
		return nil
	}
	x := *a
	x.Category = e.categoryOf(x)
	return &x
}

// usedFor kuralın saydığı bugünkü süredir. e.mu altında.
func (e *Engine) usedFor(a *account, r Rule) time.Duration {
	if r.whole() {
		return a.used
	}
	var d time.Duration
	if c := r.Category(); c != "" {
		for k, t := range a.apps {
			app := e.appOf(a, k)
			if e.categoryOf(app) == c && a.exemptApp(&app) == nil {
				d += t
			}
		}
		return d
	}
	for i, k := range r.App.Keys {
		if !slices.Contains(r.App.Keys[:i], k) {
			d += a.apps[k]
		}
	}
	return d
}

// SetCategory uygulamanın kategorisini seçer; "none" hiçbiri, "" yeniden tahmin edilsin.
func (e *Engine) SetCategory(ctx context.Context, id, category string) error {
	if category != "" && category != CategoryNone && !slices.Contains(Categories, category) {
		return ErrInvalid
	}
	x, err := e.resolve(ctx, "", id)
	if category == "" && err != nil { // kaldırılmış uygulama da listeden çıkarılabilsin
		x, err = App{Keys: []string{id}}, nil
	}
	if err != nil {
		return err
	}
	x.Category = category
	e.mu.Lock()
	err = e.setCategory(Categorized{x})
	e.mu.Unlock()
	if err == nil {
		e.changed()
	}
	return err
}

func (e *Engine) setCategory(x Categorized) error {
	i := slices.IndexFunc(e.categorized, func(y Categorized) bool { return y.Keys[0] == x.Keys[0] })
	if i < 0 && x.Category != "" && len(e.categorized) >= maxCategorized {
		return ErrTooMany
	}
	if err := e.s.saveCategory(x); err != nil {
		return err
	}
	switch {
	case i >= 0 && x.Category == "":
		e.categorized = slices.Delete(e.categorized, i, i+1)
	case i >= 0:
		e.categorized[i] = x
	case x.Category != "":
		e.categorized = append(e.categorized, x)
	}
	return nil
}

// Categorized, kategorisi elle seçilen uygulamalardır; ada göre sıralı.
func (e *Engine) Categorized() []Categorized {
	e.mu.Lock()
	defer e.mu.Unlock()
	out := slices.Clone(e.categorized)
	slices.SortStableFunc(out, func(x, y Categorized) int {
		return strings.Compare(strings.ToLower(x.Name), strings.ToLower(y.Name))
	})
	return out
}

// knownCategories, uygulama adlarında aranan sözcüklerdir; "=" ile başlayan, adın tamamı olmalıdır.
var knownCategories = []struct {
	category string
	words    []string
}{
	{CategoryGame, []string{"roblox", "minecraft", "fortnite", "valorant", "league of legends", "leagueclient", "riot client", "genshin", "counter strike", "cs2", "gta", "grand theft auto", "among us", "brawl stars", "bluestacks", "geometry dash", "solitaire", "candy crush", "pubg", "rocket league", "the sims", "terraria", "fall guys", "osu", "steam", "epic games", "epicgameslauncher", "battle net", "ea app", "ubisoft connect", "gog galaxy", "xbox", "mayın tarlası", "minesweeper"}},
	{CategoryVideo, []string{"youtube", "netflix", "vlc", "disney", "prime video", "twitch", "blutv", "exxen", "=gain", "tiktok", "=max", "medya oynatıcı", "media player", "mpc hc", "kodi", "plex", "=filmler ve tv", "=movies tv", "=films tv", "tabii", "puhutv"}},
	{CategoryChat, []string{"discord", "whatsapp", "telegram", "=signal", "skype", "messenger", "instagram", "snapchat", "facebook", "bip"}},
	{CategoryStudy, []string{"=word", "=excel", "=powerpoint", "microsoft word", "microsoft excel", "microsoft powerpoint", "winword", "powerpnt", "onenote", "libreoffice", "wordpad", "notepad", "not defteri", "hesap makinesi", "calculator", "eba", "geogebra", "scratch", "duolingo", "khan academy", "anki", "acrobat", "adobe reader", "classroom", "microsoft teams", "ms teams", "msteams", "zoom"}},
}

// guessCategory bilinen adlardan ve kaynaktan tahmin eder; emin değilse "".
func guessCategory(a App) string {
	if strings.HasPrefix(a.Keys[0], "steam:") || strings.HasPrefix(a.Keys[0], "epic:") {
		return CategoryGame
	}
	name := " " + words(a.Name) + " "
	text := name + words(strings.TrimPrefix(a.Keys[0], "start:")) + " "
	for _, k := range knownCategories {
		for _, w := range k.words {
			if x, ok := strings.CutPrefix(w, "="); ok && name == " "+x+" " || !ok && strings.Contains(text, " "+w+" ") {
				return k.category
			}
		}
	}
	return ""
}

// words küçük harfe çevirir ve harf ile rakam dışındakileri tek boşluk yapar.
func words(s string) string {
	return strings.Join(strings.FieldsFunc(strings.ToLower(s), func(r rune) bool { return !unicode.IsLetter(r) && !unicode.IsDigit(r) }), " ")
}

func (s store) saveCategory(x Categorized) (err error) {
	if x.Category == "" {
		_, err = s.db.Exec(`DELETE FROM balance_categories WHERE app = ?`, x.Keys[0])
		return err
	}
	_, err = s.db.Exec(`INSERT INTO balance_categories (app, name, keys, category) VALUES (?, ?, ?, ?)
		ON CONFLICT (app) DO UPDATE SET name = excluded.name, keys = excluded.keys, category = excluded.category`, x.Keys[0], x.Name, encodeKeys(x.Keys), x.Category)
	return err
}

func (s store) loadCategories() (out []Categorized, err error) {
	rows, err := s.db.Query(`SELECT app, name, keys, category FROM balance_categories`)
	if err != nil {
		return nil, err
	}
	defer func() { err = errors.Join(err, rows.Close()) }()
	for rows.Next() {
		var x Categorized
		var app, keys string
		if err := rows.Scan(&app, &x.Name, &keys, &x.Category); err != nil {
			return nil, err
		}
		x.Keys = decodeKeys(app, keys)
		out = append(out, x)
	}
	return out, rows.Err()
}
