package service

import "time"

// retryWhile, f'yi retryable(err) doğru oldukça interval aralıkla timeout dolana dek
// yeniden çağırır; son hatayı döner. Servis kaydı silindikten hemen sonraki "silinmek
// üzere işaretli" penceresi için (kurulum paketi kaldırıp hemen yeniden kurar).
func retryWhile(f func() error, retryable func(error) bool, timeout, interval time.Duration) error {
	deadline := time.Now().Add(timeout)
	for {
		err := f()
		if err == nil || !retryable(err) || !time.Now().Before(deadline) {
			return err
		}
		time.Sleep(interval)
	}
}
