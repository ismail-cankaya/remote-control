// Package protocol, ajan ile kumanda arasındaki mesaj zarfını (protokol v1) uygular.
// Sözleşme: depo kökündeki protocol/README.md ve protocol/vectors.
package protocol

import (
	"bytes"
	"encoding/json"
	"fmt"
	"strconv"
)

// Version, bu paketin konuştuğu protokol sürümüdür.
const Version = 1

const maxID = 9007199254740991 // 2^53 - 1

// Kind, mesajın türüdür.
type Kind int

const (
	KindRequest Kind = iota + 1
	KindResponse
	KindError
	KindEvent
)

func (k Kind) String() string {
	switch k {
	case KindRequest:
		return "request"
	case KindResponse:
		return "response"
	case KindError:
		return "error"
	case KindEvent:
		return "event"
	}
	return "Kind(" + strconv.Itoa(int(k)) + ")"
}

// Message, dört mesaj türünü tek yapıda taşır; hangi alanların anlamlı olduğunu Kind belirler:
//   - KindRequest:  ID, Method, Params
//   - KindResponse: ID, Result (JSON "null" olabilir)
//   - KindError:    ID, Error
//   - KindEvent:    Event, Data
type Message struct {
	Kind   Kind
	ID     int64
	Method string
	Params json.RawMessage
	Result json.RawMessage
	Error  *Error
	Event  string
	Data   json.RawMessage
}

// Error, hata yanıtının gövdesidir.
type Error struct {
	Code    string          `json:"code"`
	Message string          `json:"message"`
	Data    json.RawMessage `json:"data,omitempty"`
}

var emptyObject = json.RawMessage("{}")

func invalid(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalidMessage, fmt.Sprintf(format, args...))
}

// Decode, ham JSON'u bir Message'a çözer. Sınıflandırma sırası protocol/README.md §2'dedir.
func Decode(raw []byte) (Message, error) {
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil || fields == nil {
		return Message{}, invalid("kök değer JSON nesnesi olmalı")
	}

	_, hasMethod := fields["method"]
	_, hasEvent := fields["event"]
	switch {
	case hasMethod && hasEvent:
		return Message{}, invalid("method ve event birlikte olamaz")
	case hasMethod:
		id, err := decodeID(fields)
		if err != nil {
			return Message{}, err
		}
		method, err := decodeName(fields, "method")
		if err != nil {
			return Message{}, err
		}
		params, err := decodeObject(fields, "params")
		if err != nil {
			return Message{}, err
		}
		return Message{Kind: KindRequest, ID: id, Method: method, Params: params}, nil
	case hasEvent:
		name, err := decodeName(fields, "event")
		if err != nil {
			return Message{}, err
		}
		data, err := decodeObject(fields, "data")
		if err != nil {
			return Message{}, err
		}
		return Message{Kind: KindEvent, Event: name, Data: data}, nil
	}

	result, hasResult := fields["result"]
	errRaw, hasError := fields["error"]
	if hasResult == hasError {
		return Message{}, invalid("yanıtta result veya error alanlarından tam olarak biri olmalı")
	}
	id, err := decodeID(fields)
	if err != nil {
		return Message{}, err
	}
	if hasResult {
		return Message{Kind: KindResponse, ID: id, Result: result}, nil
	}
	e, err := decodeError(errRaw)
	if err != nil {
		return Message{}, err
	}
	return Message{Kind: KindError, ID: id, Error: e}, nil
}

func decodeID(fields map[string]json.RawMessage) (int64, error) {
	raw, ok := fields["id"]
	if !ok {
		return 0, invalid("id eksik")
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.UseNumber()
	var v any
	if err := dec.Decode(&v); err != nil {
		return 0, invalid("id çözülemedi")
	}
	n, ok := v.(json.Number)
	if !ok {
		return 0, invalid("id sayı olmalı")
	}
	id, err := strconv.ParseInt(n.String(), 10, 64) // "1.5", "1e3" burada reddedilir
	if err != nil || id < 0 || id > maxID {
		return 0, invalid("geçersiz id: %s", n)
	}
	return id, nil
}

func decodeName(fields map[string]json.RawMessage, key string) (string, error) {
	var s string
	if err := json.Unmarshal(fields[key], &s); err != nil || s == "" {
		return "", invalid("%s boş olmayan string olmalı", key)
	}
	return s, nil
}

func decodeObject(fields map[string]json.RawMessage, key string) (json.RawMessage, error) {
	raw, ok := fields[key]
	if !ok {
		return emptyObject, nil
	}
	var obj map[string]json.RawMessage
	if err := json.Unmarshal(raw, &obj); err != nil || obj == nil {
		return nil, invalid("%s JSON nesnesi olmalı", key)
	}
	return raw, nil
}

func decodeError(raw json.RawMessage) (*Error, error) {
	var fields map[string]json.RawMessage
	if err := json.Unmarshal(raw, &fields); err != nil || fields == nil {
		return nil, invalid("error JSON nesnesi olmalı")
	}
	var e Error
	var ok bool
	if e.Code, ok = decodeString(fields["code"]); !ok {
		return nil, invalid("error.code string olmalı")
	}
	if e.Message, ok = decodeString(fields["message"]); !ok {
		return nil, invalid("error.message string olmalı")
	}
	e.Data = fields["data"]
	return &e, nil
}

// decodeString, alan eksikse veya JSON null ise (json.Unmarshal null'ı hatasız "" yapar)
// ok=false döner — Dart tarafı ile aynı davranış.
func decodeString(raw json.RawMessage) (string, bool) {
	var s *string
	if err := json.Unmarshal(raw, &s); err != nil || s == nil {
		return "", false
	}
	return *s, true
}

// Encode, mesajı kanonik JSON biçimine kodlar (protocol/README.md §2, "Kodlayıcı").
func Encode(m Message) ([]byte, error) {
	switch m.Kind {
	case KindRequest:
		return json.Marshal(struct {
			ID     int64           `json:"id"`
			Method string          `json:"method"`
			Params json.RawMessage `json:"params"`
		}{m.ID, m.Method, orEmptyObject(m.Params)})
	case KindResponse:
		result := m.Result
		if len(result) == 0 {
			result = json.RawMessage("null")
		}
		return json.Marshal(struct {
			ID     int64           `json:"id"`
			Result json.RawMessage `json:"result"`
		}{m.ID, result})
	case KindError:
		if m.Error == nil {
			return nil, invalid("KindError mesajında Error nil")
		}
		return json.Marshal(struct {
			ID    int64  `json:"id"`
			Error *Error `json:"error"`
		}{m.ID, m.Error})
	case KindEvent:
		return json.Marshal(struct {
			Event string          `json:"event"`
			Data  json.RawMessage `json:"data"`
		}{m.Event, orEmptyObject(m.Data)})
	}
	return nil, invalid("bilinmeyen tür: %s", m.Kind)
}

func orEmptyObject(raw json.RawMessage) json.RawMessage {
	if len(raw) == 0 {
		return emptyObject
	}
	return raw
}
