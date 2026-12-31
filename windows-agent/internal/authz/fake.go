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

// FakeAdmin, sahte bilgisayarın Windows yönetici hesabıdır.
const (
	FakeAdmin    = "yonetici"
	FakeAdminSID = "S-1-5-21-0-1002"
)

// VerifyAdmin yalnız FakeAdmin'i FakePassword ile kabul eder.
func (v FakeVerifier) VerifyAdmin(account, password string) (string, error) {
	if err := v.Verify("", password); err != nil {
		return "", err
	}
	if account != FakeAdmin {
		return "", ErrNotAdmin
	}
	return FakeAdminSID, nil
}

// FakeConsoleUser, sahte oturum kullanıcısıdır.
func FakeConsoleUser() (string, error) { return `TEST\kullanıcı`, nil }
