// Package sas, uzaktan Ctrl+Alt+Del'i (SendSAS) ve onu mümkün kılan Windows ilkesini yönetir
// (ADR-0035 §5).
//
// Windows, SendSAS'ı servislerden ancak SoftwareSASGeneration ilkesinin "servisler" biti
// açıkken kabul eder. Bit yalnız PC'deki izin açıkken açılır; yalnız bizim açtığımız bit
// kapatılır (ilkeyi başka bir yönetici de ayarlamış olabilir).
package sas

import "errors"

// servicesBit, SoftwareSASGeneration'da "servisler" bitidir (2: erişilebilirlik uygulamaları).
const servicesBit = 1

// Policy, SoftwareSASGeneration ilkesidir.
type Policy interface {
	Get() (uint32, error)
	Set(v uint32) error
}

// Settings, kalıcı izindir (config.Settings). SasTouched: ilkedeki biti biz açtık.
type Settings interface {
	AllowSas() bool
	SetAllowSas(v bool) error
	SasTouched() bool
	SetSasTouched(v bool) error
}

// Apply ilkeyi izne uydurur; nowTouched, bitin artık bizim olup olmadığıdır.
func Apply(p Policy, allow, touched bool) (nowTouched bool, err error) {
	v, err := p.Get()
	if err != nil {
		return touched, err
	}
	on := v&servicesBit != 0
	switch {
	case allow && !on:
		if err := p.Set(v | servicesBit); err != nil {
			return touched, err
		}
		return true, nil
	case allow:
		return touched, nil
	case touched && on:
		if err := p.Set(v &^ servicesBit); err != nil {
			return touched, err
		}
	}
	return false, nil
}

func apply(s Settings, p Policy, allow bool) error {
	was := s.SasTouched()
	now, err := Apply(p, allow, was)
	if err != nil || now == was {
		return err
	}
	if err := s.SetSasTouched(now); err != nil {
		_, undo := Apply(p, !allow, now)
		return errors.Join(err, undo)
	}
	return nil
}

// Sync kayıtlı izni ilkeye uygular (servis açılışında).
func Sync(s Settings, p Policy) error { return apply(s, p, s.AllowSas()) }

// SetAllow izni ve ilkeyi birlikte değiştirir; biri yazılamazsa ikisi de eski halinde kalır.
func SetAllow(s Settings, p Policy, v bool) error {
	if err := apply(s, p, v); err != nil {
		return err
	}
	if err := s.SetAllowSas(v); err != nil {
		return errors.Join(err, Sync(s, p))
	}
	return nil
}

// Cleanup kaldırmada bizim açtığımız biti kapatır; izin kayıtlı kalır.
func Cleanup(s Settings, p Policy) error { return apply(s, p, false) }
