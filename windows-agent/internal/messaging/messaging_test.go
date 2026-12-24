package messaging

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"remotecontrol/windows-agent/internal/db"
)

var ctx = context.Background()

func open(t *testing.T) (*Store, *time.Time) {
	t.Helper()
	d, err := db.Open(filepath.Join(t.TempDir(), "data.db"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { d.Close() })
	now := time.Date(2026, 12, 24, 10, 0, 0, 0, time.UTC)
	s, err := Open(d, func() time.Time { return now })
	if err != nil {
		t.Fatal(err)
	}
	return s, &now
}

func send(t *testing.T, s *Store, client string, fromPC bool, key, text string) Message {
	t.Helper()
	m, fresh, err := s.Send(ctx, client, fromPC, key, text)
	if err != nil || !fresh {
		t.Fatalf("Send(%s) fresh=%v err=%v", key, fresh, err)
	}
	return m
}

func texts(list []Message) string {
	var out []string
	for _, m := range list {
		out = append(out, m.Text)
	}
	return strings.Join(out, ",")
}

func TestRepeatedKeyIsStoredOnce(t *testing.T) {
	s, _ := open(t)
	first := send(t, s, "a", false, "k", "merhaba")
	var wg sync.WaitGroup
	for range 10 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			if m, fresh, err := s.Send(ctx, "a", false, "k", "merhaba"); err != nil || fresh || m.ID != first.ID {
				t.Errorf("yineleme: %+v %v %v", m, fresh, err)
			}
		}()
	}
	wg.Wait()
	if _, _, err := s.Send(ctx, "a", false, "k", "başka"); !errors.Is(err, ErrInvalidKey) {
		t.Fatalf("aynı key başka metin: %v", err)
	}
	// Aynı key'i öteki taraf ya da başka kumanda kullanabilir.
	send(t, s, "a", true, "k", "selam")
	send(t, s, "b", false, "k", "öteki")
	if list, more, err := s.List(ctx, "a", 0, 0); err != nil || more || texts(list) != "merhaba,selam" {
		t.Fatalf("%v %v %v", texts(list), more, err)
	}
}

func TestTextLimits(t *testing.T) {
	s, _ := open(t)
	send(t, s, "a", false, "tam", strings.Repeat("ş", MaxText))
	for _, bad := range []string{"", " \n ", strings.Repeat("a", MaxText+1), "a\x00b", "\xff"} {
		if _, _, err := s.Send(ctx, "a", false, "x", bad); !errors.Is(err, ErrInvalidText) {
			t.Errorf("%.10q kabul edildi: %v", bad, err)
		}
	}
	for _, key := range []string{"", strings.Repeat("k", maxKey+1)} {
		if _, _, err := s.Send(ctx, "a", false, key, "x"); !errors.Is(err, ErrInvalidKey) {
			t.Errorf("key %q: %v", key, err)
		}
	}
}

func TestPages(t *testing.T) {
	s, _ := open(t)
	for i := range 5 {
		send(t, s, "a", i%2 == 0, fmt.Sprint(i), fmt.Sprint(i))
	}
	list, more, err := s.List(ctx, "a", 0, 2)
	if err != nil || !more || texts(list) != "3,4" {
		t.Fatalf("%v %v %v", texts(list), more, err)
	}
	list, more, _ = s.List(ctx, "a", list[0].ID, 3)
	if more || texts(list) != "0,1,2" {
		t.Fatalf("%v %v", texts(list), more)
	}
}

func TestPageFitsBluetooth(t *testing.T) {
	s, _ := open(t)
	for i := range MaxPage {
		send(t, s, "a", false, fmt.Sprint(i), strings.Repeat("<", MaxText)) // JSON'da altı kat büyür
	}
	total, before := 0, int64(0)
	for {
		list, more, err := s.List(ctx, "a", before, MaxPage)
		if err != nil || len(list) == 0 {
			t.Fatal(len(list), err)
		}
		if b, _ := json.Marshal(list); len(b) > 255<<10 {
			t.Fatalf("sayfa %d bayt", len(b))
		}
		total, before = total+len(list), list[0].ID
		if !more {
			break
		}
	}
	if total != MaxPage {
		t.Fatalf("%d mesaj geldi", total)
	}
}

func TestReadAndConversations(t *testing.T) {
	s, _ := open(t)
	send(t, s, "a", false, "1", "bir")
	two := send(t, s, "a", false, "2", "iki")
	send(t, s, "a", false, "3", "üç")
	send(t, s, "a", true, "4", "yanıt")
	send(t, s, "b", false, "1", "tablet")
	count := func(client string, pc bool) int {
		n, err := s.Unread(ctx, client, pc)
		if err != nil {
			t.Fatal(err)
		}
		return n
	}
	if ok, err := s.Read(ctx, "a", true, two.ID); err != nil || !ok {
		t.Fatal(ok, err)
	}
	if ok, _ := s.Read(ctx, "a", true, two.ID); ok {
		t.Error("ikinci okuma değişiklik sayıldı")
	}
	if count("a", true) != 1 || count("a", false) != 1 || count("b", true) != 1 {
		t.Fatal("okunmamış sayıları yanlış")
	}
	conv, err := s.Conversations(ctx)
	if err != nil || len(conv) != 2 || conv[0].ClientID != "b" || conv[1].Last.Text != "yanıt" || conv[1].Unread != 1 {
		t.Fatalf("%+v %v", conv, err)
	}
}

func TestCleanup(t *testing.T) {
	s, now := open(t)
	send(t, s, "a", false, "eski", "eski")
	*now = now.Add(keepFor + time.Second)
	send(t, s, "a", false, "yeni", "yeni")
	send(t, s, "b", false, "x", "kaldırılmış cihaz")
	if n, err := s.Cleanup(ctx, []string{"a"}); err != nil || n != 2 {
		t.Fatal(n, err)
	}
	if list, _, _ := s.List(ctx, "a", 0, 0); texts(list) != "yeni" {
		t.Fatal(texts(list))
	}
	if n, err := s.Cleanup(ctx, nil); err != nil || n != 1 {
		t.Fatal("eşleşme yokken kalan konuşma", n, err)
	}
}

func TestNewestAndNotified(t *testing.T) {
	s, _ := open(t)
	if _, n, err := s.Newest(ctx, "a", true); n != 0 || err != nil {
		t.Fatal(n, err)
	}
	first := send(t, s, "a", false, "1", "bir")
	last := send(t, s, "a", false, "2", "iki")
	send(t, s, "a", true, "3", "benden")
	if m, n, err := s.Newest(ctx, "a", true); err != nil || n != 2 || m.ID != last.ID || m.Text != "iki" {
		t.Fatal(m, n, err)
	}
	for _, upTo := range []int64{last.ID, first.ID} { // geri gitmez
		if err := s.SetNotified(ctx, "a", upTo); err != nil {
			t.Fatal(err)
		}
	}
	if got, err := s.Notified(ctx, "a"); err != nil || got != last.ID {
		t.Fatal(got, err)
	}
	if _, err := s.Cleanup(ctx, nil); err != nil {
		t.Fatal(err)
	}
	if got, _ := s.Notified(ctx, "a"); got != 0 {
		t.Fatal(got)
	}
}
