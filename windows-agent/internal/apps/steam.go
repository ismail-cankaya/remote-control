package apps

import (
	"context"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

// Steam, kurulu Steam oyunlarını kütüphane dosyalarından okur.
type Steam struct {
	// Root, Steam klasörünü döner; Steam kurulu değilse "".
	Root func() string
}

const (
	steamFullyInstalled = 4
	steamRedistID       = 228980 // Steamworks Common Redistributables
)

func (s Steam) List(ctx context.Context) ([]App, error) {
	root := s.Root()
	if root == "" {
		return nil, nil
	}
	libs := []string{root}
	seen := map[string]bool{pathKey(root): true}
	if b, err := readFile(filepath.Join(root, "steamapps", "libraryfolders.vdf")); err == nil {
		if v, err := parseVDF(b); err == nil {
			for _, p := range libraryPaths(v) {
				if k := pathKey(p); !seen[k] {
					seen[k] = true
					libs = append(libs, p)
				}
			}
		}
	} else if !errors.Is(err, os.ErrNotExist) {
		return nil, err
	}
	var out []App
	for _, lib := range libs {
		files, _ := filepath.Glob(filepath.Join(globEscape(lib), "steamapps", "appmanifest_*.acf"))
		for _, f := range files {
			if ctx.Err() != nil {
				return nil, ctx.Err()
			}
			if a, ok := steamApp(f, lib); ok {
				out = append(out, a)
			}
		}
	}
	return out, nil
}

// globEscape, klasör adındaki köşeli ayracın kalıp sayılmasını önler. Windows'ta kaçış yoktur;
// "[" yerine tek karakter kalıbı konur.
func globEscape(p string) string { return strings.ReplaceAll(p, "[", "?") }

func pathKey(p string) string { return strings.ToLower(filepath.Clean(p)) }

func steamApp(file, lib string) (App, bool) {
	b, err := readFile(file)
	if err != nil {
		return App{}, false
	}
	v, err := parseVDF(b)
	if err != nil {
		return App{}, false
	}
	st := v.child("appstate")
	id, err := strconv.ParseUint(st.str("appid"), 10, 32)
	if err != nil || id == 0 || id == steamRedistID {
		return App{}, false
	}
	flags, err := strconv.ParseUint(st.str("stateflags"), 10, 32)
	if err != nil || flags&steamFullyInstalled == 0 {
		return App{}, false
	}
	name := st.str("name")
	if name == "" || strings.HasPrefix(name, "Proton ") || strings.HasPrefix(name, "Steam Linux Runtime") {
		return App{}, false
	}
	n := strconv.FormatUint(id, 10)
	a := App{ID: SourceSteam + ":" + n, Name: name, Source: SourceSteam, Open: "steam://rungameid/" + n}
	if d := st.str("installdir"); d != "" && filepath.IsLocal(d) {
		a.Dir = filepath.Join(lib, "steamapps", "common", d)
	}
	return a, true
}

func libraryPaths(v *vdf) []string {
	var out []string
	lf := v.child("libraryfolders")
	if lf == nil {
		return nil
	}
	for _, e := range lf.items {
		if _, err := strconv.Atoi(e.key); err != nil {
			continue
		}
		p := e.value // eski biçim: "1" "D:\\Steam"
		if e.node != nil {
			p = e.node.str("path")
		}
		if filepath.IsAbs(p) {
			out = append(out, p)
		}
	}
	return out
}

func readFile(name string) ([]byte, error) {
	f, err := os.Open(name)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	b, err := io.ReadAll(io.LimitReader(f, maxFileBytes+1))
	if err == nil && len(b) > maxFileBytes {
		return nil, errors.New("dosya çok büyük")
	}
	return b, err
}

// vdf, Valve'ın anahtar-değer metin biçimidir. Anahtarlar küçük harfe çevrilir.
type vdf struct{ items []vdfItem }

type vdfItem struct {
	key, value string
	node       *vdf
}

func (v *vdf) child(key string) *vdf {
	if v == nil {
		return nil
	}
	for _, e := range v.items {
		if e.key == key && e.node != nil {
			return e.node
		}
	}
	return nil
}

func (v *vdf) str(key string) string {
	if v == nil {
		return ""
	}
	for _, e := range v.items {
		if e.key == key && e.node == nil {
			return e.value
		}
	}
	return ""
}

var errVDF = errors.New("VDF çözülemedi")

const maxVDFDepth = 16

func parseVDF(b []byte) (*vdf, error) {
	p := &vdfParser{b: b}
	return p.node(0)
}

type vdfParser struct {
	b []byte
	i int
}

// next sıradaki parçayı döner: tür 's' (metin), '{', '}' ya da 0 (son).
func (p *vdfParser) next() (byte, string, error) {
	for p.i < len(p.b) {
		c := p.b[p.i]
		switch {
		case c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == 0xEF || c == 0xBB || c == 0xBF:
			p.i++
		case c == '/' && p.i+1 < len(p.b) && p.b[p.i+1] == '/':
			for p.i < len(p.b) && p.b[p.i] != '\n' {
				p.i++
			}
		case c == '{' || c == '}':
			p.i++
			return c, "", nil
		case c == '"':
			s, err := p.quoted()
			return 's', s, err
		default:
			return 0, "", errVDF
		}
	}
	return 0, "", nil
}

func (p *vdfParser) quoted() (string, error) {
	var sb strings.Builder
	for p.i++; p.i < len(p.b); p.i++ {
		switch c := p.b[p.i]; c {
		case '"':
			p.i++
			return sb.String(), nil
		case '\\':
			p.i++
			if p.i >= len(p.b) {
				return "", errVDF
			}
			switch e := p.b[p.i]; e {
			case 'n':
				sb.WriteByte('\n')
			case 't':
				sb.WriteByte('\t')
			default:
				sb.WriteByte(e)
			}
		default:
			sb.WriteByte(c)
		}
	}
	return "", errVDF
}

func (p *vdfParser) node(depth int) (*vdf, error) {
	if depth > maxVDFDepth {
		return nil, errVDF
	}
	n := &vdf{}
	for {
		t, key, err := p.next()
		if err != nil {
			return nil, err
		}
		switch {
		case t == 0 && depth == 0, t == '}' && depth > 0:
			return n, nil
		case t != 's':
			return nil, errVDF
		}
		t, val, err := p.next()
		if err != nil {
			return nil, err
		}
		item := vdfItem{key: strings.ToLower(key), value: val}
		switch t {
		case 's':
		case '{':
			if item.node, err = p.node(depth + 1); err != nil {
				return nil, err
			}
		default:
			return nil, errVDF
		}
		n.items = append(n.items, item)
	}
}
