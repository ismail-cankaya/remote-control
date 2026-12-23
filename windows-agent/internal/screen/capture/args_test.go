package capture

import (
	"slices"
	"strings"
	"testing"
)

func argAfter(args []string, flag string) string {
	i := slices.Index(args, flag)
	if i < 0 || i+1 >= len(args) {
		return ""
	}
	return args[i+1]
}

func TestArgsBitrateAndMonitor(t *testing.T) {
	a := Args("h264_nvenc", Source{Index: 1}, Medium)
	if got := argAfter(a, "-b:v"); got != "4000000" {
		t.Errorf("-b:v = %q", got)
	}
	if got := argAfter(a, "-maxrate"); got != "4000000" {
		t.Errorf("-maxrate = %q", got)
	}
	if got := argAfter(a, "-bufsize"); got != "2000000" {
		t.Errorf("-bufsize = %q", got)
	}
	if got := argAfter(a, "-bf"); got != "0" {
		t.Errorf("-bf = %q", got)
	}
	if got := argAfter(a, "-g"); got != "30" {
		t.Errorf("-g = %q", got)
	}
	if got := argAfter(a, "-i"); !strings.Contains(got, "ddagrab=output_idx=1:") || !strings.Contains(got, "framerate=30") || !strings.Contains(got, "draw_mouse=1") {
		t.Errorf("-i = %q", got)
	}
	if got := argAfter(a, "-c:v"); got != "h264_nvenc" {
		t.Errorf("-c:v = %q", got)
	}
	if a[len(a)-3] != "-f" || a[len(a)-2] != "h264" || a[len(a)-1] != "-" {
		t.Errorf("çıkış = %v", a[len(a)-3:])
	}
}

func TestBitrate(t *testing.T) {
	for q, want := range map[Quality]int{Low: 2_000_000, Medium: 4_000_000, High: 8_000_000, "": 4_000_000} {
		if got := Bitrate(q); got != want {
			t.Errorf("Bitrate(%q) = %d, want %d", q, got, want)
		}
	}
}

func TestArgsEveryEncoder(t *testing.T) {
	for _, enc := range EncoderOrder {
		if got := argAfter(Args(enc, Source{}, Low), "-c:v"); got != enc {
			t.Errorf("%s: -c:v = %q", enc, got)
		}
	}
}

func TestParseQuality(t *testing.T) {
	for in, want := range map[string]Quality{"low": Low, "medium": Medium, "high": High} {
		if q, ok := ParseQuality(in); !ok || q != want {
			t.Errorf("ParseQuality(%q) = %q, %v", in, q, ok)
		}
	}
	if _, ok := ParseQuality("ultra"); ok {
		t.Error("ultra kabul edildi")
	}
}

func TestGDIArgs(t *testing.T) {
	src := Source{Index: 1, X: -1920, Y: 40, Width: 1920, Height: 1080}
	for _, enc := range EncoderOrder {
		a := GDIArgs(enc, src, Medium)
		for flag, want := range map[string]string{
			"-f": "gdigrab", "-offset_x": "-1920", "-offset_y": "40", "-video_size": "1920x1080",
			"-i": "desktop", "-vf": "format=nv12", "-c:v": enc, "-b:v": "4000000", "-bf": "0",
		} {
			if got := argAfter(a, flag); got != want {
				t.Errorf("%s: %s = %q, want %q", enc, flag, got, want)
			}
		}
	}
	if got := argAfter(Args("h264_nvenc", src, Medium), "-vf"); !strings.Contains(got, "hwdownload") {
		t.Errorf("ddagrab -vf = %q", got)
	}
}
