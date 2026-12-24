//go:build windows

package helper

import (
	"io"
	"log/slog"
	"testing"
	"unsafe"

	"golang.org/x/sys/windows"
)

func TestNoticeLayout(t *testing.T) {
	if got := unsafe.Sizeof(notifyIconData{}); got != 976 {
		t.Fatal(got)
	}
	var b [5]uint16
	putText(b[:], "ab😀cd")
	if got := windows.UTF16ToString(b[:]); got != "ab😀" {
		t.Fatalf("%q", got)
	}
	putText(b[:4], "ab😀cd") // vekil çift bölünmez
	if got := windows.UTF16ToString(b[:4]); got != "ab" {
		t.Fatalf("%q", got)
	}
}

// Simge eklenmeden: tıklama doğru konuşmayı açar, sağ tık bildirimi kaldırır.
func TestNoticeClicks(t *testing.T) {
	n := NewMessageNotifier(slog.New(slog.NewTextHandler(io.Discard, nil)))
	var opened []string
	n.open = func(id string) { opened = append(opened, id) }
	n.notices[1], n.notices[2] = notice{"a", "A"}, notice{"b", "B"}
	click := func(event, id uintptr) { n.wndProc(0, wmNoticeIcon, 0, id<<16|event) }
	click(ninBalloonUserClick, 2)
	click(ninSelect, 1)
	click(ninSelect, 9)
	click(wmContextMenu, 1)
	click(ninSelect, 1)
	if len(opened) != 2 || opened[0] != "b" || opened[1] != "a" {
		t.Fatal(opened)
	}
	n.Clear("b")
	if len(n.notices) != 0 {
		t.Fatal(n.notices)
	}
	SessionLocked() // çökmemeli; değeri ortama bağlı
}
