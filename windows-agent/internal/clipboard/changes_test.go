package clipboard

import (
	"context"
	"testing"
	"time"
)

func TestDeğişiklikBekleme(t *testing.T) {
	c := NewChanges()
	short, cancel := context.WithTimeout(context.Background(), 20*time.Millisecond)
	defer cancel()
	if got := c.Wait(short, 0); got != (Change{}) {
		t.Fatalf("değişiklik yokken = %+v", got)
	}
	ctx := context.Background()
	got := make(chan Change, 1)
	go func() { got <- c.Wait(ctx, 0) }()
	c.Mark(true)
	if r := <-got; r != (Change{ID: 1, Local: true}) {
		t.Fatalf("yerel = %+v", r)
	}
	// Bekleyen yokken olanların yalnız sonuncusu görülür.
	c.Mark(true)
	c.Mark(false)
	if r := c.Wait(ctx, 1); r != (Change{ID: 3}) {
		t.Fatalf("uzak = %+v", r)
	}
	c.MarkImage()
	if r := c.Current(); r != (Change{ID: 4, Local: true, Image: true}) {
		t.Fatalf("görsel = %+v", r)
	}
	done, stop := context.WithCancel(ctx)
	stop()
	if r := c.Wait(done, 4); r != (Change{ID: 4}) {
		t.Fatalf("iptal = %+v", r)
	}
}
