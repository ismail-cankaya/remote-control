package protocol

import "errors"

// ErrInvalidMessage, protokol zarfına uymayan her girdi için Decode'un döndürdüğü
// hatanın sarmaladığı hatadır: errors.Is(err, ErrInvalidMessage).
var ErrInvalidMessage = errors.New("invalid message")

// Protokol hata kodları — bkz. protocol/README.md §3.
const (
	CodeInvalidMessage     = "invalid_message"
	CodeUnknownMethod      = "unknown_method"
	CodeInvalidParams      = "invalid_params"
	CodeUnauthorized       = "unauthorized"
	CodePermissionDenied   = "permission_denied"
	CodeUnsupportedVersion = "unsupported_version"
	CodeUnavailable        = "unavailable"
	CodeInternal           = "internal"
	CodeNotFound           = "not_found"
	CodeConflict           = "conflict"
)

// AllCodes, README §3'teki tüm hata kodlarıdır.
var AllCodes = []string{
	CodeInvalidMessage, CodeUnknownMethod, CodeInvalidParams, CodeUnauthorized,
	CodePermissionDenied, CodeUnsupportedVersion, CodeUnavailable, CodeInternal,
	CodeNotFound, CodeConflict,
}

// Error, *Error'ı Go hatası olarak kullanılabilir yapar ("kod: mesaj").
func (e *Error) Error() string { return e.Code + ": " + e.Message }
