# `balance.*` sözleşmesi — sürüm 1

Uzaktan kontrol (köprü) ile motor arasındaki tek bağ budur; iki depo birbirinin iç kodunu kullanmaz. Karar: [ADR-0002](../docs/adr/0002-contract.md).

## Taşıma ve zarf

Yerel kanaldan UTF-8 JSON, satır başına bir mesaj, en çok 64 MiB. Kanalın adı `\\.\pipe\digital-balance-engine`; yalnız SYSTEM açabilir. Köprü, karşısındakinin de SYSTEM olduğunu denetler. Aynı anda tek köprü olur; yenisi öncekinin yerine geçer.

```json
{"v":1,"id":7,"method":"balance.get","from":{"admin":true},"params":{}}
{"v":1,"id":7,"result":{}}
{"v":1,"id":7,"error":{"code":"conflict","message":"…","data":{"reason":"answered"}}}
{"v":1,"event":"balance.changed","data":{}}
```

`from`'u **köprü** doldurur, kumandadan geleni kullanmaz:

| Alan | Anlamı |
|---|---|
| `local` | İstek bilgisayarın başındaki uygulamadan |
| `admin` | İsteyenin Yönetici Modu açık |
| `proof` | Köprü bu işlem için parolayı ya da imzayı doğruladı |
| `bridge` | Köprünün kendi isteği |

Motor parola bilmez ve saklamaz ([ADR-0003](../docs/adr/0003-passwords-stay-in-the-bridge.md)).

## Köprünün metotları

Yalnız `bridge` ile. Sıra: `hello`, gerekiyorsa `import`, sonra `host`. `host` gelmeden kumandaların istekleri `unavailable` döner ve sayaç çalışmaz.

| Metot | İstek → yanıt |
|---|---|
| `balance.hello` | → `contract`, `minContract`, `engine`, `features`, `imported` (eski veri taşındı mı) |
| `balance.import` | `tables: {ad: {columns, rows}}`, `sequences` → `{}`. Uzaktan kontrol 6.4 ve öncesinin verisi, tek işlemde ve bir kez; ikincisi `conflict` (`imported`). Taşınacak şey yoksa boş yollanır |
| `balance.host` | `parentSet`, `opener`, `revision`, `language`, `programs` → `{}`. Ebeveyn parolası var mı, yoksa ekranı açan Windows hesabı, parolanın sürümü, dil, uzaktan kontrolün klasörleri. Değişince yeniden yollanır |
| `balance.accounts` | → `accounts:[{sid,name,admin,kid,limited,shared,current}]`, `any` (sınır var mı). Köprü yetki kararında kullanır |
| `balance.describe` | `method`, `params` → `detail`: denetim günlüğüne yazılacak metin |
| `balance.sync` (1.6) | `peers: [{sid, peer, name, day, usedSeconds, extraSeconds?}]` → `accounts: [{sid, day, usedSeconds, extraSeconds?}]`. Bağlı bilgisayarların bütün süreleri; öncekinin yerine geçer, bellekte durur. Yanıt aynı hesapların yalnız buradaki süresidir, bilinmeyen hesap atlanır. Süreler en çok 90000 saniye. Yalnız `features` içinde `sync` varsa |

Motorun köprüye tek isteği `balance.verify` `{key, password}`: kararan ekranda yazılan parola doğru mu. Yanıt `{}` ya da `forbidden`, `reason`: `bad_password` (`remainingAttempts`), `locked_out` (`retryAfter`, saniye), `blank_password`, `not_admin`.

## Kumandaların metotları

`balance.get`, `balance.week` ve `balance.childOn` herkese açıktır. `balance.ask` ve `balance.taskDone` yalnız `local` ister. `balance.pause` ve `balance.give` `proof`, ötekiler `admin` ister.

| Metot | `params` |
|---|---|
| `balance.get` | `{}` |
| `balance.save` | `{sid, app?, minutes: 1–1440, action: "warn"\|"lock"\|"dim"\|"sleep"}` — günlük sınırı koyar ya da değiştirir. `dim` ekranı karartır, `sleep` uyutur. `app`: `apps` listesindeki ya da köprünün uygulama listesindeki kimlik; yoksa sınır bilgisayarın tamamınadır. `offDays?: [1–7]`: sınırın uygulanmadığı günler, 1 pazartesi; gelmezse değişmez. `dayMinutes?`: pazartesiden başlayarak günlerin süresi, 7 sayı, 0 ise `minutes` geçer; gelmezse değişmez |
| `balance.holidays` | `{holidays: [{first: "YYYY-AA-GG", last}]}` — tatilleri değiştirir; bütün hesaplara ortaktır, `last` dahildir. En çok 20 tatil, biri en çok 120 gün; çakışma `invalid_params` |
| `balance.remove` | `{sid, id}` |
| `balance.skip` | `{sid, id, skip: bool}` — "Bugün uygulama" |
| `balance.ask` | `{id}` — kural için ek süre ister. Yalnız `local`; kuralın hesabı ekranda olmalıdır |
| `balance.answer` | `{sid, id, request, minutes: 0…1440}` — ek süre isteğini yanıtlar. 0 reddeder. `giveMax` bildirmeyen motor (1.0) yalnız 0, 15, 30 ve 60 alır |
| `balance.hours` | `{sid, windows: [{days: [1–7], from: "HH:MM", to: "HH:MM"}], action}` — bilgisayarın kullanım saatlerini koyar ya da değiştirir; en çok `hoursMax` aralık. `to` `from`'dan küçükse ertesi gündür. `closed?: [1–7]` (1.8): bütün gün kapalı günler; o günlere aralık konmaz ve hafta tümüyle kapatılamaz. Gelmezse aralık almayan kapalı günler kapalı kalır. `balance.remove` ile kalkar |
| `balance.exempt` | `{sid, app, exempt: bool}` — uygulamayı sınıra sayılmayanlara ekler ya da çıkarır |
| `balance.share` | `{sid, shared: bool}` — hesap ortak: ebeveyn de kullanıyor. Parolayı köprü daha önce doğrular ve buraya yollamaz |
| `balance.childOnly` | `{sid, on: bool}` — ortak hesapta süre yalnız çocuk kullanırken işlesin. Açınca `child` `off` olur |
| `balance.childOn`, `balance.childOff` | `{sid?, profile?}` / `{sid}` — "Şimdi çocuk kullanıyor". `childOn` `admin` istemez, `sid` yoksa ekrandaki hesaptır. `childOnly` açık değilse `unavailable` (`no_child_mode`). `profile` kullanan çocuktur, yoksa son seçilen; açıkken başka çocuğa geçmek `admin` ister (`admin_required`) |
| `balance.kidSave` | `{sid?, name, age?}` — çocuk profili ekler ya da adını ve yaşını değiştirir. `name` 1-40 karakter, `age` `2-4` \| `5-7` \| `8-12` \| `13-17` ya da boş. Aynı ad `conflict` (`name_taken`), en çok 10 profil |
| `balance.kidRemove` | `{sid}` — profili, sınırlarını ve kullanım kaydını siler. 1.3: bağlı hesabın kendi eski sınırları da kalkar, ortak hesabınkiler kalır |
| `balance.profile` | `{sid, profile}` — Windows hesabını profile bağlar; boş `profile` ayırır. Başka yönetici kalmıyorsa hata `balance.save` ile aynıdır |
| `balance.adopt` (1.3) | `{sid, profile}` ya da `{sid, name, age?}` — Windows hesabını kişiye bağlar ve hesabın sınırlarını, görevlerini, izinli uygulamalarını, bugünkü ve ek süresini, kullanım kaydını kişiye geçirir. `profile` yoksa kişi de açılır. Tek işlemdir: ya hepsi geçer ya hiçbiri. İkisinde de olan sınırda kişininki kalır, `lock` ve `sleep` `dim` olur. Hesap zaten bağlıysa `invalid_params`. Yalnız `balance.get` yanıtında `adopt: true` varsa sorulabilir |
| `balance.align` | `{sid}` — sayılan günü ve saat dilimini bilgisayarınkine getirir |
| `balance.gate` | `{sid, mode: "open"\|"allow"\|"approve"}` — listede olmayan uygulama açılsın mı. `allow`: yalnız izinliler. `approve`: yalnız seçildiği anda bilgisayarda olanlar; uygulama listesi hazır değilse hata |
| `balance.gateApp` | `{sid, app, rule: "allow"\|"block"\|""}` — uygulamayı izinlilere ya da engellilere koyar, `""` listeden çıkarır. `app` `balance.save`'deki gibidir; en çok 200 uygulama |
| `balance.appAnswer` | `{sid, request, allow}` — uygulama izni isteğini yanıtlar; uygulama izinlilere ya da engellilere girer. İstek kalmadıysa `reason: "answered"` |
| `balance.category` | `{app, category: "game"\|"video"\|"chat"\|"study"\|"none"\|""}` — uygulamanın kategorisi, bütün hesaplar için. `none`: hiçbiri; `""`: yeniden tahmin edilsin |
| `balance.homework` | `{sid, windows: [{days, from, to}]}` — ödev saatleri, `balance.hours` biçiminde; boş liste kaldırır. `{sid, skip: true\|false}`: yalnız bugün uygulanmasın ya da yeniden uygulansın |
| `balance.week` | `{sid, back}` → haftalık özet, aşağıda. `admin` istemez; bilgisayarın başındaki yalnız kendi hesabını sorabilir (`admin_required`) |
| `balance.breaks` | `{sid, breaks: {eyes, every, length, force}}` — mola ayarı. `eyes`: 20 dakikada bir göz dinlendirme; `every` 0 (mola yok) ya da 15–240, `length` 1–60 dakika; `force`: ekran kararır |
| `balance.taskSave` | `{sid, id?, name, minutes, daily, app?}` — görev ekler (`id` yok) ya da değiştirir. `minutes` 5–120; `app` sürenin eklendiği uygulama ya da kategori, yoksa günlük süre. Sınır yoksa `unavailable`, `reason: "no_limit"` |
| `balance.taskRemove` | `{sid, id}` — görevi siler |
| `balance.taskAnswer` | `{sid, id, allow}` — görevi onaylar (süre bugüne eklenir) ya da reddeder; bugün onaylanmışsa `conflict` |
| `balance.taskDone` | `{id}` — ekrandaki hesap görevi bitirdiğini bildirir; yalnız `local` |
| `balance.pause` | `{sid, on: bool}` — ekran kararır, süre durur; `false` devam ettirir |
| `balance.give` | `{sid, id?, minutes: 1…1440}` — istek gelmeden süre verir; `id` yoksa bilgisayarın süresi |

`balance.week` dışında hepsi güncel listeyi döner: `{accounts: [{sid, name, admin, current, day, usedSeconds, zone?, clockBehind?, rules: [{id, minutes, action, skipped, over, remainingSeconds, app?: {id, name}, extraSeconds?, request?: {id, at, state, minutes}, offDays?, off?, exempt?, todayMinutes, dayMinutes?}], apps?: [{id, name, usedSeconds}], hours?, exempt?: [{id, name}], now?, shared?, child?}], holidays?: [{first, last}]}`.

- `name`: `BILGISAYAR\ad`. `current`: şu an ekranda oturumu olan hesap. `zone` ve `clockBehind` yalnız sınırı olan hesapta gelir.
- `apps`: bugün önde duran uygulamalar, çoktan aza en çok 50. Sınıra sayılmayan uygulama yoksa toplamları `usedSeconds`'i aşmaz. Kuralda `app` yoksa sınır bilgisayarın tamamınadır; uygulama başına tek kural vardır, hesap başına en çok 50.
- `todayMinutes`: bugünün sınırı, ek süresiz. `dayMinutes` yalnız günlere ayrı süre varsa gelir. `holidays` alanı varsa bilgisayar `dayMinutes` kabul eder. Tatilde `days` ve `offDays` cumartesiye, tatilin okuldan önceki son gününde pazara, tatilden önceki okul gününde cumaya göre uygulanır.
- `child` (yalnız ortak hesapta): süre ne zaman işler: `always` \| `off` (ebeveyn kullanıyor, sınır uygulanmaz; `now.reason` `parent`) \| `on` (çocuk kullanıyor).
- Çocuk profili listede `kid: true`, `age` ve `sid: "child:<n>"` ile bir hesaptır; öteki `balance.*` istekleri onda da geçerlidir (`action` yalnız `warn` ve `dim`). Windows hesabında `profile` bağlı olduğu profildir, boş: yok; alan yoksa bilgisayar profil bilmez. Süre profile işlerken ikisi de `current` olur, kurallar profilin kurallarıdır.
- `private: true` (`local` ve `admin` değilken): başkasının hesabı. Yalnız `sid`, `name`, `admin`, `current`, `kid`, `profile`, `shared`, `child` ve `limited` (sınırı var mı) gelir.
- `doors: [{kind, account?}]`: sınırın aşılabileceği açık kapılar: `admin` (sınırlı hesap yönetici, ortak değil), `uac` (Windows izni şifre sormuyor), `unlimited` (sınırsız standart hesap). Hiçbir hesapta sınır yoksa boştur; `local` ve `admin` değilken gelmez. Tanınmayan `kind` gösterilmez.
- `paused: true`: telefondan ara verildi; ekran kararık, süre işlemiyor. `now.reason` `paused` olur.
- `gate: {mode, apps: [{id, name, rule}]}`: izinli ve engelli uygulamalar; alan yoksa bilgisayar bilmez. Kapalı uygulama öndeyken `now` `{reason: "blocked", app}` olur ve ekran kararır. `requests: [{id, at, app: {id, name}}]`: bekleyen izin istekleri; alan yoksa bilgisayar `approve` bilmez.
- Kategoriler: `balance.save` `app: "cat:game"` (`video`, `chat`, `study`) ile kategoriye ortak süre koyar; kural `category` taşır. Uygulama ve kategori kurallarında `usedSeconds` bugün sayılan süredir. `apps` öğelerinde `category` (yoksa kategorisiz). Yanıtın üst düzeyinde `categories: [{id, name, category}]` elle seçilenlerdir; alan yoksa bilgisayar kategori bilmez.
- `homework: {windows, on, until, skipped}`: ödev saatleri; `on` ise şu an sürüyor ve `until` bitişi (bilgisayarın saatiyle). Alan yoksa bilgisayar bilmez. Ders olmayan uygulama öndeyken `now` `{reason: "homework", app}`.
- `giveMax` (1.1): `balance.give` ve `balance.answer` ile bir kerede verilebilecek en uzun süre, dakika. Alan yoksa yalnız 15, 30 ve 60 verilir. Ek süre yalnız o gün geçerlidir; ertesi güne kalmaz.
- `hoursMax` (1.8): `balance.hours` ve `balance.homework` için en çok aralık. Alan yoksa 20'dir ve bilgisayar `closed` bilmez.
- `sites: true` (1.7): tarayıcıdaki siteler de uygulama gibidir. Kimlik `site:<ad>` (`site:poki.com`), alt adları da kapsar; uygulama kimliği alan bütün isteklerde geçer ve `balance.apps` listesinde olması gerekmez. Bilinen ya da seçilen siteler `apps` listesinde ayrı gelir, ötekiler tarayıcının süresindedir.
- Haftalık özet: `balance.get` yanıtında `week: true` varsa `balance.week` sorulabilir. `back` 0–`weeksBack` hafta önce. Yanıt `{sid, back, weeksBack, days: [{day, usedSeconds, extraSeconds, offSeconds}], apps, categories: {game: saniye}, previousSeconds}`; `days` yedi gündür, `offSeconds` hizmetin kapalı kaldığı (kaydı eksik) süredir, `previousSeconds` önceki yedi günün toplamıdır.
- `breaks`: mola ayarı, `balance.breaks` biçiminde; kapalı olanlar yazılmaz, alan yoksa bilgisayar bilmez. Zorunlu mola sürerken `now` `{reason: "rest"}`.
- `tasks`: `[{id, name, minutes, daily, app?, state?}]`; `state` `waiting`\|`done`\|`denied` bugünkü durumdur. Alan yoksa bilgisayar bilmez. `waiting` olunca uyarı akışına `ask` düşer: `what: "task"`, `name` görevin adı.
- `extraSeconds`: yalnız bugün için eklenen süre; `remainingSeconds` onu içerir. `request`: bugünkü son istek, `state` `pending` \| `granted` \| `denied`. İkinci yanıt ve gününden sonraki yanıt `conflict` (`answered`); yanıttan sonraki 5 dakikada yeni istek `conflict` (`too_soon`). Bekleyen istek varken `balance.ask` yenisini açmaz, güncel listeyi döner.
- `elsewhere: [{peer, name, usedSeconds}]` (1.6): bugün bağlı bilgisayarlarda geçen süre. `usedSeconds`'e girmez ama günlük sınırdan düşer; `remainingSeconds` ikisini de içerir. Yoksa gelmez.
- `day`: sayılan gün (`YYYY-MM-DD`). `clockBehind`: bilgisayarın saati geri alınmış, gün bekliyor.
- `hours`: `{id, windows, closed?, action, skipped, over, remainingSeconds?, until?, extraSeconds?, request?}`. `rules` içinde değildir: uzaktan kontrol 5.3 ve öncesi onu günlük sınır sanardı. `until`: bitiş, `over` ise yeniden başlama; hesabın dilimindeki saattir, dilim yazılmaz (`2026-12-24T21:00:00`). Ne `until` ne `remainingSeconds` varsa bitiş yoktur; `over` ise ne zaman açılacağı belli değildir. `skip`, `remove`, `ask` ve `answer` onun `id`'siyle de çalışır.
- `shared`: ortak hesap. Tek yönetici de olsa sınır konabilir; eylem yalnız `warn` ya da `dim` olur (`conflict`, `shared_action`) ve kararan ekran parola sorar.
- `off`: bugün uygulanmayan gün. Kuraldaki `exempt`: uygulaması sınıra sayılmadığı için uygulanmaz.
- `now`: bilgisayarda şu an geçerli olan, `{reason: "none"\|"exempt"\|"dayOff"\|"skipped"\|"parent"\|"paused"\|"blocked"\|"homework"\|"rest"\|"hours"\|"limit", rule?, app?, over?, remainingSeconds?, until?}`. Uygulanan eylem `rule` kuralınındır.
- Yalnız dosya adından tanınan uygulama istisna olamaz: `unavailable` (`weak_app`).
- **Olay:** `balance.changed` → `{}`; kural değişince, süre dolunca ve gün dönünce. Kullanılan süre olayla gelmez, `balance.get` ile okunur.
- **Hatalar:** sayaç kullanılamıyor `unavailable`, `{reason: "unsupported"}`; başka yönetici hesabı yok `unavailable`, `{reason: "no_other_admin"}`; bilinmeyen hesap ya da kural `invalid_params`; uygulama bulunamadı ya da oturum açık değil `unavailable`, `{reason: "no_app"}`.

## Telefon
Telefonun günlük süresini motor değil telefon sayar ([ADR-0010](../docs/adr/0010-phone-limit.md)). `balance.phone.get` · `set` · `give` · `free` şu nesneyi döner:

| Alan | Anlamı |
|---|---|
| `allowed` | Telefonda **Süreyi başka cihazdan ayarla** açık. Kapalıyken değişiklikler `permission_denied`, `reason: phone_time_off` |
| `access` | Erişilebilirlik izni açık; kapalıyken süre işlemez |
| `days` | Pazartesiden başlayan 7 günün dakikaları, 0: sınır yok |
| `windows`, `closed` | Günlerin kullanım saatleri (1.8), `balance.hours` biçiminde, en çok 60 aralık. Alan yoksa telefon eskidir ve saatleri yalnız `from`, `to` ile değişir |
| `opens`, `date` | `over: hours` iken yeniden açılacağı an (`2027-01-11T09:00:00`) ve bugün, telefonun saatiyle (1.8) |
| `from`, `to` | 1.7 ve öncesinin her gün aynı saati, gün başından dakika. Aynıysa saat sınırı yok, `from > to` gece yarısını aşar. Yeni telefonda günler ayrıysa ikisi de 0'dır |
| `apps` | Sayılmayan ve süre dolunca da açılan paketler (en çok 200) |
| `today`, `used`, `left` | Bugünün sınırı (dakika), kullanılan ve kalan (saniye). `left: null` bugün kapanmaz |
| `over` | Telefon şu an kapalıysa nedeni: `time` ya da `hours`; değilse `null` |
| `free` | Bugün sınır uygulanmıyor |

- `balance.phone.set {days, from, to, windows?, closed?, apps}`. `windows` varsa `from`, `to` kullanılmaz. Yoksa istek eski uygulamadandır: `from`, `to` değişmemişse günlerin saatleri kalır, değişmişse yeni saat her güne konur
- `balance.phone.give {minutes}` (1–1440, yalnız bugün), `balance.phone.free {on}` (yalnız bugün)
- `balance.phone.apps` → `{apps: [{id, name}]}`

## Olaylar

| Olay | `data` |
|---|---|
| `balance.changed` | `{}`; art arda gelenler birleşir |
| `balance.event` | Günlüğe yazılacak ve telefonlara bildirilecek olay: `kind`, `account`, `kid`, `app`, `action`, … ([`contract.go`](contract.go) `Event`) |

Köprü yokken en çok 200 olay bekler, bağlanınca yollanır. Köprü 2 dakikadan uzun yoksa sayaç durur ve kararan ekran açılır ([ADR-0004](../docs/adr/0004-bridge-loss.md)).

## Sürüm

Köprünün sürümü `minContract`–`contract` aralığında değilse kurallar olduğu gibi durur, ekranda "güncelle" yazar. `v` aralık dışındaysa `hello` dışındaki her istek `update_required` alır.

## Örnekler

`vectors/messages.json`: boş bir motora sırayla istekler, yanıtları ve günlük metinleri. Yanıtlar uzaktan kontrol 6.4.3'ün kendisinden kaydedildi; motor ve köprü kendi testinde koşar.
