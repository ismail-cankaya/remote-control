package server

import (
	"net/http"
	"net/http/httptest"
	"testing"

	"remotecontrol/windows-agent/internal/protocol"
)

func TestAllowAudioSetting(t *testing.T) {
	fs := &fakeSettings{method: "password"}
	pe := newPCEnvWith(t, true, func(*ControlDeps) {})
	admin := NewAdminServer(AdminDeps{Control: pe.control, Settings: fs, ID: pe.id})
	r, err := admin.dispatch(protocol.Message{Method: "admin.settings.set", Params: []byte(`{"allowAudio":true}`)})
	if err != nil || r.(map[string]any)["allowAudio"] != true || !fs.audio {
		t.Fatalf("allowAudio kaydedilmedi: %v %v", r, err)
	}
}

func TestAudioRouteOnlyWhenPresent(t *testing.T) {
	for _, with := range []bool{false, true} {
		d := ControlDeps{}
		want := http.StatusNotFound
		if with {
			d.Audio = http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusTeapot) })
			want = http.StatusTeapot
		}
		rec := httptest.NewRecorder()
		(&ControlServer{d: d}).Handler().ServeHTTP(rec, httptest.NewRequest("GET", "/audio/stream", nil))
		if rec.Code != want {
			t.Fatalf("with=%v: %d", with, rec.Code)
		}
	}
}
