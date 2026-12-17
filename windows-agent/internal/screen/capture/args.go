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

// Args, FFmpeg komut satırıdır: monitör (ddagrab output_idx), 30 fps, imleç çizili,
// GOP 30 (1 sn), B-kare yok, CBR; çıktı stdout'a ham H.264.
func Args(encoder string, monitor int, q Quality) []string {
	br := Bitrate(q)
	a := []string{"-hide_banner", "-nostdin", "-loglevel", "error", "-f", "lavfi",
		"-i", fmt.Sprintf("ddagrab=output_idx=%d:framerate=30:draw_mouse=1", monitor)}
	a = append(a, encoderOpts(encoder)...)
	return append(a,
		"-bf", "0", "-g", "30",
		"-b:v", strconv.Itoa(br), "-maxrate", strconv.Itoa(br), "-bufsize", strconv.Itoa(br/2),
		"-f", "h264", "-")
}
