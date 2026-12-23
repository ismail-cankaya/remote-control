//go:build windows

package fsops

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"testing"
	"time"
)

func searchPaths(t *testing.T, f *FS, p, q string, hidden bool) []string {
	t.Helper()
	r, err := f.Search(context.Background(), p, q, hidden)
	if err != nil {
		t.Fatal(err)
	}
	out := []string{}
	for _, e := range r.Entries {
		out = append(out, e.Path)
	}
	slices.Sort(out)
	return out
}

func TestSearchMatchesNames(t *testing.T) {
	root := longTemp(t)
	a := filepath.Join(root, "RAPOR 2026.pdf")
	b := filepath.Join(root, "alt", "derin", "2026 yılı rapor.txt")
	c := filepath.Join(root, "alt", "IŞIK İzin.docx")
	d := filepath.Join(root, "Raporlar")
	mkfile(t, a, "abc")
	mkfile(t, b, "")
	mkfile(t, c, "")
	mkfile(t, filepath.Join(d, "x.txt"), "")
	f := New(Options{})
	for _, tc := range []struct {
		q    string
		want []string
	}{
		{"rapor", []string{a, b, d}},
		{"2026 rapor", []string{a, b}},
		{"*.PDF", []string{a}},
		{"ışık izin", []string{c}},
		{"yok", []string{}},
	} {
		slices.Sort(tc.want)
		if got := searchPaths(t, f, root, tc.q, false); !slices.Equal(got, tc.want) {
			t.Errorf("%q = %q, beklenen %q", tc.q, got, tc.want)
		}
	}
	r, _ := f.Search(context.Background(), root, "2026.pdf", false)
	if len(r.Entries) != 1 || r.Entries[0].Size != 3 || r.Entries[0].Type != "file" || r.Truncated {
		t.Errorf("sonuç = %+v", r)
	}
}

func TestSearchSkipsForbiddenHiddenAndLinks(t *testing.T) {
	root := longTemp(t)
	other := longTemp(t)
	mkfile(t, filepath.Join(root, "Ajan", "hedef.txt"), "")
	mkfile(t, filepath.Join(root, "gizli", "hedef.txt"), "")
	mkfile(t, filepath.Join(other, "hedef.txt"), "")
	setHidden(t, filepath.Join(root, "gizli"))
	junction(t, filepath.Join(root, "hedef-bag"), other)
	junction(t, filepath.Join(root, "dongu"), root)
	f := New(Options{Forbidden: []string{filepath.Join(root, "Ajan")}})
	link := filepath.Join(root, "hedef-bag")
	if got := searchPaths(t, f, root, "hedef", false); !slices.Equal(got, []string{link}) {
		t.Errorf("= %q", got)
	}
	r, _ := f.Search(context.Background(), root, "hedef-bag", false)
	if len(r.Entries) != 1 || r.Entries[0].LinkTarget == nil || *r.Entries[0].LinkTarget != "dir" {
		t.Errorf("bağ = %+v", r)
	}
	want := []string{filepath.Join(root, "gizli", "hedef.txt"), link}
	if got := searchPaths(t, f, root, "hedef", true); !slices.Equal(got, want) {
		t.Errorf("gizli = %q", got)
	}
}

func TestSearchLimits(t *testing.T) {
	root := longTemp(t)
	for _, n := range []string{"a1", "a2", "a3"} {
		mkfile(t, filepath.Join(root, n), "")
	}
	r, err := New(Options{MaxHits: 2}).Search(context.Background(), root, "a", false)
	if err != nil || len(r.Entries) != 2 || !r.Truncated {
		t.Errorf("sonuç sınırı: %+v %v", r, err)
	}
	r, err = New(Options{MaxHits: 3}).Search(context.Background(), root, "a", false)
	if err != nil || len(r.Entries) != 3 || r.Truncated {
		t.Errorf("tam sınırda: %+v %v", r, err)
	}
	r, err = New(Options{SearchTime: -time.Second}).Search(context.Background(), root, "a", false)
	if err != nil || !r.Truncated {
		t.Errorf("süre sınırı: %+v %v", r, err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := New(Options{}).Search(ctx, root, "a", false); !errors.Is(err, context.Canceled) {
		t.Errorf("iptal: %v", err)
	}
}

func TestSearchRejectsBadInput(t *testing.T) {
	root := longTemp(t)
	file := filepath.Join(root, "a.txt")
	mkfile(t, file, "")
	f := New(Options{})
	for _, tc := range [][2]string{{root, " * "}, {root, ""}, {`göreli`, "a"}, {file, "a"}} {
		if _, err := f.Search(context.Background(), tc[0], tc[1], false); !errors.Is(err, ErrInvalidPath) {
			t.Errorf("%q: %v", tc, err)
		}
	}
}

// Yol verilmeyince önce kullanıcının klasörü gezilir ve orası diskte ikinci kez gezilmez.
func TestSearchWholeComputerStartsWithProfile(t *testing.T) {
	root := longTemp(t)
	hit := filepath.Join(root, "rc-arama-benzersiz-ad.txt")
	mkfile(t, hit, "")
	f := New(Options{MaxHits: 1, SearchTime: 2 * time.Second, ProfileDir: func() (string, bool) { return root, true }})
	starts, err := f.searchStarts("")
	if err != nil || len(starts) < 2 || starts[0] != root {
		t.Fatalf("starts = %q %v", starts, err)
	}
	if got := searchPaths(t, f, "", "rc-arama-benzersiz-ad", true); !slices.Equal(got, []string{hit}) {
		t.Errorf("= %q", got)
	}
	// İzinli kökler verilmişse yalnız onlar.
	f = New(Options{Allowed: []string{root}, ProfileDir: func() (string, bool) { return `C:\`, true }})
	if starts, _ := f.searchStarts(""); !slices.Equal(starts, []string{root}) {
		t.Errorf("allowed = %q", starts)
	}
}
