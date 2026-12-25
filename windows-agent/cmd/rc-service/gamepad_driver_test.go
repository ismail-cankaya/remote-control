package main

import (
	"errors"
	"testing"

	"remotecontrol/windows-agent/internal/driversetup"
)

func TestPadExitCode(t *testing.T) {
	for reason, want := range map[string]int{
		driversetup.ReasonOffline: 11, driversetup.ReasonDownload: 11, driversetup.ReasonHash: 12,
		driversetup.ReasonSignature: 12, driversetup.ReasonInstaller: 13, driversetup.ReasonBusy: 14, driversetup.ReasonFailed: 1,
	} {
		if got := padExitCode(false, &driversetup.Error{Reason: reason, Err: errors.New("x")}); got != want {
			t.Errorf("%s = %d", reason, got)
		}
	}
	if padExitCode(true, nil) != 10 || padExitCode(false, nil) != 0 {
		t.Error("başarı kodları")
	}
	for _, c := range []command{cmdPadInstall, cmdPadStatus} {
		if got, err := parseCommand([]string{string(c)}); err != nil || got != c {
			t.Errorf("%s: %v %v", c, got, err)
		}
	}
}

func TestGuardExitCode(t *testing.T) {
	for reason, want := range map[string]int{
		driversetup.ReasonOffline: 11, driversetup.ReasonDownload: 15, driversetup.ReasonHash: 12, driversetup.ReasonBusy: 14,
	} {
		if got := guardExitCode(&driversetup.Error{Reason: reason, Err: errors.New("x")}); got != want {
			t.Errorf("%s: %d", reason, got)
		}
	}
	if guardExitCode(nil) != 0 {
		t.Error("başarı 0 değil")
	}
}

func TestUpdateExitCode(t *testing.T) {
	for reason, want := range map[string]int{
		driversetup.ReasonOffline: 11, driversetup.ReasonDownload: 15, driversetup.ReasonMissing: 15, driversetup.ReasonHash: 12,
		driversetup.ReasonSignature: 12, driversetup.ReasonBusy: 14, driversetup.ReasonUnsupported: 16, driversetup.ReasonInstaller: 13,
	} {
		if got := updateExitCode(&driversetup.Error{Reason: reason, Err: errors.New("x")}); got != want {
			t.Errorf("%s: %d", reason, got)
		}
	}
	if updateExitCode(nil) != 0 {
		t.Error("başarı 0 değil")
	}
	for _, c := range []command{cmdUpdateCheck, cmdUpdateInstall, cmdUpdateStatus} {
		if got, err := parseCommand([]string{string(c)}); err != nil || got != c {
			t.Errorf("%s: %v %v", c, got, err)
		}
	}
}
