// Package capture, ekranı FFmpeg alt süreciyle (ddagrab + donanım kodlayıcı) yakalar ve
// H.264 Annex-B akışı üretir (ADR-0027).
package capture

import (
	"fmt"
	"strconv"
)

// Quality, yayın kalitesidir; bit hızını belirler.
type Quality string

const (
	Low    Quality = "low"
	Medium Quality = "medium"
	High   Quality = "high"
)

// ParseQuality protokol değerini çözer.
func ParseQuality(s string) (Quality, bool) {
	switch q := Quality(s); q {
	case Low, Medium, High:
		return q, true
	}
	return "", false
}

// Bitrate kaliteye göre bit/sn; tanınmayan değer Medium sayılır.
func Bitrate(q Quality) int {
	switch q {
	case Low:
		return 2_000_000
	case High:
		return 8_000_000
	}
	return 4_000_000
}

// EncoderOrder, denenecek kodlayıcı sırasıdır (donanım önce, MF yazılım en son).
var EncoderOrder = []string{"h264_nvenc", "h264_qsv", "h264_amf", "h264_mf"}

// encoderOpts: kodlayıcıya göre filtre ve seçenekler. ddagrab kareleri ekranı süren GPU'nun
// D3D11 yüzeyleridir; hibrit dizüstünde bu başka bir GPU olabildiği için QSV dışında kareler
// sistem belleğine indirilir (Task 2 sivri ucu).
func encoderOpts(enc string) []string {
	switch enc {
	case "h264_nvenc":
		return []string{"-vf", "hwdownload,format=bgra", "-c:v", enc,
			"-preset", "p1", "-tune", "ull", "-zerolatency", "1", "-rc", "cbr"}
	case "h264_qsv":
		return []string{"-vf", "hwmap=derive_device=qsv,format=qsv", "-c:v", enc,
			"-preset", "veryfast", "-low_power", "1"}
	case "h264_amf":
		return []string{"-vf", "hwdownload,format=bgra", "-c:v", enc,
			"-usage", "ultralowlatency", "-rc", "cbr"}
	default: // h264_mf
		return []string{"-vf", "hwdownload,format=bgra,format=nv12", "-c:v", enc,
			"-hw_encoding", "0", "-scenario", "display_remoting", "-rate_control", "cbr"}
	}
}

// Source, yakalanacak monitördür: Index ddagrab output_idx, öteki alanlar sanal masaüstü pikseli.
type Source struct{ Index, X, Y, Width, Height int }

// Args, FFmpeg komut satırıdır: monitör (ddagrab output_idx), 30 fps, imleç çizili,
// GOP 30 (1 sn), B-kare yok, CBR; çıktı stdout'a ham H.264.
func Args(encoder string, src Source, q Quality) []string {
	a := []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "lavfi",
		"-i", fmt.Sprintf("ddagrab=output_idx=%d:framerate=30:draw_mouse=1", src.Index)}
	return withOutput(append(a, encoderOpts(encoder)...), q)
}

// GDIArgs, yedek yakalamadır (gdigrab): Windows, ddagrab'ı reddedince kullanılır. Kareler sistem
// belleğinde gelir; daha yavaştır ve işlemciyi yorar.
func GDIArgs(encoder string, src Source, q Quality) []string {
	a := []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "gdigrab",
		"-framerate", "30", "-draw_mouse", "1",
		"-offset_x", strconv.Itoa(src.X), "-offset_y", strconv.Itoa(src.Y),
		"-video_size", fmt.Sprintf("%dx%d", src.Width, src.Height), "-i", "desktop"}
	opts := encoderOpts(encoder)
	opts[1] = "format=nv12" // -vf: ekran kartından indirme yok
	return withOutput(append(a, opts...), q)
}

// probeArgs, ddagrab'ın yeniden açılıp açılmadığını tek kareyle dener.
func probeArgs(src Source) []string {
	return []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "lavfi",
		"-i", fmt.Sprintf("ddagrab=output_idx=%d:framerate=30", src.Index), "-frames:v", "1", "-f", "null", "-"}
}

func withOutput(a []string, q Quality) []string {
	br := Bitrate(q)
	return append(a,
		"-bf", "0", "-g", "30",
		"-b:v", strconv.Itoa(br), "-maxrate", strconv.Itoa(br), "-bufsize", strconv.Itoa(br/2),
		"-f", "h264", "-")
}
