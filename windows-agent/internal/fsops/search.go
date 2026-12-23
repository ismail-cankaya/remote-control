//go:build windows

package fsops

import (
	"context"
	"strings"
	"time"
	"unicode/utf8"

	"golang.org/x/sys/windows"
)

const (
	defaultMaxHits    = 500
	defaultSearchTime = 20 * time.Second
	maxQueryRunes     = 200
)

// SearchHit, tam yoluyla bir arama sonucudur.
type SearchHit struct {
	Entry
	Path string `json:"path"`
}

// SearchResult, fs.search sonucudur. Truncated: sonuç ya da süre sınırı doldu.
type SearchResult struct {
	Entries   []SearchHit `json:"entries"`
	Truncated bool        `json:"truncated"`
}

// foldName, büyük/küçük harf ve Türkçe İ/I/ı/i ayrımını kaldırır (rc_ui foldForSearch ile aynı).
func foldName(s string) string {
	return strings.ReplaceAll(strings.ToLower(strings.NewReplacer("İ", "i", "I", "i").Replace(s)), "ı", "i")
}

// queryTerms, sorguyu adda ayrı ayrı aranacak parçalara böler; `*` boşluk sayılır.
func queryTerms(q string) []string {
	return strings.Fields(strings.ReplaceAll(foldName(q), "*", " "))
}

func matches(name string, terms []string) bool {
	n := foldName(name)
	for _, t := range terms {
		if !strings.Contains(n, t) {
			return false
		}
	}
	return true
}

// Search, adı query'nin bütün parçalarını içeren girdileri p'nin altında arar (ADR-0057).
// p boşsa önce etkin kullanıcının klasörü, sonra yerel diskler. Enine gezer: süre dolarsa
// üst düzeydeki sonuçlar bulunmuş olur. Bağların içine girilmez; okunamayan ve yasak
// klasörler atlanır. ctx iptal edilirse ctx.Err() döner.
func (f *FS) Search(ctx context.Context, p, query string, showHidden bool) (SearchResult, error) {
	res := SearchResult{Entries: []SearchHit{}}
	terms := queryTerms(query)
	if len(terms) == 0 || utf8.RuneCountInString(query) > maxQueryRunes {
		return res, ErrInvalidPath
	}
	starts, err := f.searchStarts(p)
	if err != nil {
		return res, err
	}
	deadline := time.Now().Add(f.searchTime)
	stop := func() bool { return res.Truncated || ctx.Err() != nil }
	for i, start := range starts {
		queue := []string{start}
		for len(queue) > 0 && !stop() {
			if time.Now().After(deadline) {
				res.Truncated = true
				break
			}
			dir := queue[0]
			queue = queue[1:]
			// Okunamayan klasör aramayı durdurmaz.
			_ = findEach(dir, func(d *windows.Win32finddata) bool {
				if time.Now().After(deadline) {
					res.Truncated = true
				}
				if stop() {
					return false
				}
				if !showHidden && d.FileAttributes&windows.FILE_ATTRIBUTE_HIDDEN != 0 {
					return true
				}
				name := windows.UTF16ToString(d.FileName[:])
				full := joinPath(dir, name)
				if f.check(full, false) != nil {
					return true
				}
				if matches(name, terms) {
					if len(res.Entries) == f.maxHits {
						res.Truncated = true
						return false
					}
					res.Entries = append(res.Entries, SearchHit{searchEntry(d), full})
				}
				if d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0 && !isLink(d) && !searched(full, starts[:i]) {
					queue = append(queue, full)
				}
				return true
			})
		}
	}
	return res, ctx.Err()
}

// searchEntry, bağın hedef türünü bağın kendi özniteliğinden okur: kapalı bir ağ paylaşımına
// giden bağı çözmek aramayı süre sınırının ötesinde bekletirdi.
func searchEntry(d *windows.Win32finddata) Entry {
	e := baseEntry(d)
	if e.Type == "link" {
		t := "file"
		if d.FileAttributes&windows.FILE_ATTRIBUTE_DIRECTORY != 0 {
			t = "dir"
		}
		e.LinkTarget = &t
	}
	return e
}

// searched, klasör daha önceki bir başlangıçta gezildiyse true döner (kullanıcı klasörü
// diskin de içindedir).
func searched(p string, done []string) bool {
	for _, d := range done {
		if strings.EqualFold(p, d) {
			return true
		}
	}
	return false
}

func (f *FS) searchStarts(p string) ([]string, error) {
	if p != "" {
		dir, err := f.Resolve(p, false)
		if err != nil {
			return nil, err
		}
		a, err := attrs(dir)
		if err != nil {
			return nil, err
		}
		if a&windows.FILE_ATTRIBUTE_DIRECTORY == 0 {
			return nil, ErrInvalidPath
		}
		return []string{dir}, nil
	}
	var out []string
	if len(f.allowed) == 0 && f.profile != nil {
		if prof, ok := f.profile(); ok {
			if dir, err := f.Resolve(prof, false); err == nil {
				out = append(out, dir)
			}
		}
	}
	roots, err := f.Roots()
	if err != nil {
		return nil, err
	}
	for _, r := range roots {
		if r.Kind == "drive" {
			out = append(out, r.Path)
		}
	}
	return out, nil
}
