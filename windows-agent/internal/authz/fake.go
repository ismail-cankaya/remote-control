package authz

import "errors"

// FakePassword, sahte doğrulayıcının kabul ettiği paroladır.
const FakePassword = "test-parola"

// FakeVerifier yalnız rc-testagent ve testler içindir.
type FakeVerifier struct{}

// Verify yalnız FakePassword'ü kabul eder.
func (FakeVerifier) Verify(_, password string) error {
	if password != FakePassword {
		return errors.New("parola yanlış")
	}
	return nil
}

// FakeConsoleUser, sahte oturum kullanıcısıdır.
func FakeConsoleUser() (string, error) { return `TEST\kullanıcı`, nil }
