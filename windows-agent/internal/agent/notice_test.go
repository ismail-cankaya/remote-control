package agent

import (
	"reflect"
	"testing"

	"remotecontrol/windows-agent/internal/authz"
	"remotecontrol/windows-agent/internal/digitalbalance"
	"remotecontrol/windows-agent/internal/parent"
)

func TestNotice(t *testing.T) {
	accounts := []parent.Account{{SID: "k", Name: `PC\kardes`}, {SID: "b", Name: `pc\ismail`, Admin: true}, {SID: "d", Name: `IS\ismail`, Admin: true}, {SID: "s", Name: `PC\eski`, Admin: true}}
	allowed := func(sid string) bool { return sid != "s" }
	kid := digitalbalance.Account{SID: "child:1", Name: "Ali", Kid: true, Limited: true}
	limited := digitalbalance.Account{SID: "k", Name: `PC\kardes`, Limited: true}
	free := digitalbalance.Account{SID: "b", Name: `PC\ismail`}
	admins := []string{"ismail", `IS\ismail`} // etki alanı adı kalır, izni olmayan yazılmaz
	for name, c := range map[string]struct {
		user, sid string
		known     []digitalbalance.Account
		want      authz.Notice
	}{
		"sınır başka hesapta":  {`PC\ismail`, "b", []digitalbalance.Account{free, limited, kid}, authz.Notice{User: "ismail", Limited: []string{"kardes"}, Admins: admins}},
		"sınır ekrandakinde":   {`PC\kardes`, "k", []digitalbalance.Account{limited}, authz.Notice{User: "kardes", UserLimited: true, Limited: []string{"kardes"}, Admins: admins}},
		"oturum yok":           {"", "", []digitalbalance.Account{limited}, authz.Notice{Limited: []string{"kardes"}, Admins: admins}},
		"yalnız çocuk profili": {`PC\ismail`, "b", []digitalbalance.Account{free, kid}, authz.Notice{User: "ismail", Limited: []string{"Ali"}, Admins: admins}},
	} {
		if got := noticeOf(c.user, c.sid, "PC", c.known, accounts, allowed); !reflect.DeepEqual(got, c.want) {
			t.Errorf("%s: %+v, beklenen %+v", name, got, c.want)
		}
	}
}
