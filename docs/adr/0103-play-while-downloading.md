# ADR-0103: Video inerken oynar

- **Durum:** Kabul (7.2.0)
- **Tarih:** 2026-12-30
- **Karar veren:** Kullanıcı (inerken oynatma); yöntem öneri

## Bağlam
Dokunulan video önce bütünüyle iniyordu ([ADR-0045](0045-open-remote-files.md)). Uzun videoda dakikalarca beklemek gerekiyordu. İki ajan da dosyanın istenen aralığını zaten veriyor (protocol/README.md §9).

## Karar
1. Uygulama kendi içinde küçük bir adres açar, oynatıcı videoyu oradan okur. Eksik yer ajandan sabitlenmiş şifreli bağlantıyla istenir. Oynatıcılar kendi başına bu bağlantıyı kuramaz.
2. Adres yalnız `127.0.0.1`'i dinler ve içinde her açılışta değişen 128 bitlik bir anahtar vardır. Sayfa kapanınca kapanır.
3. Android şifresiz bağlantıya yalnız `127.0.0.1` için izin verir.
4. Parçalar tek dosyada kendi yerlerine yazılır, inen aralıklar yanındaki `.stream.json` dosyasında durur. Windows'ta dosya seyrek yapılır, yoksa sona yazmak aradaki yeri doldurur.
5. En çok iki indirme olur. Oynatıcının beklediği yer öne geçer, o beklemiyorken boşluklar dolar.
6. Dosya ajanda değişirse (`ETag`) parçalar atılır ve baştan iner.

## Değerlendirilen Alternatifler
- **Oynatıcıya ajanın adresini vermek:** kendi imzaladığımız sertifikayı ve anahtarı oynatıcılara geçirmek gerekirdi, Windows'ta yolu yok.
- **Videoyu ajanda dönüştürmek (HLS):** iki ajana da dönüştürücü eklemek gerekirdi, işlemciyi yorardı.

## Sonuçlar
- Ajanlar değişmedi, eski sürümle de çalışır.
- **Sınır:** bağlantı videonun hızından yavaşsa oynatma arada durur.
- **Sınır:** çubuktaki inen yerler bayta göredir, süreyle tam örtüşmez.
