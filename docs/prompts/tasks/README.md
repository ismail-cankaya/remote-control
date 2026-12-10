# Asistan Görevleri

Bu klasördeki her dosya, bir yapay zekâ asistanına verilmiş tek bir görevdir. Kullanıcı görevi yazar; asistan alır, yapar ve sonucu aynı dosyaya yazar.

## Asistan için akış

1. **Görevi seç.** Kullanıcı bir görev numarası verdiyse o dosyayı aç. Vermediyse aşağıdaki dizinde `todo` durumundaki en küçük numaralı görevi al ve kullanıcıya hangi görevi aldığını tek satırla söyle. `todo` görev yoksa bunu kullanıcıya bildir ve dur.
2. **Sahiplen.** Görev dosyasının başlığında `status: in-progress` ve `assignee: <asistan adı>` yaz; dizindeki satırı da güncelle. Bu, iki asistanın aynı görevi almasını önler.
3. **Bağlamı oku.** Görevin "Bağlam" bölümündeki her linki ve [`docs/development-guidelines.md`](../../development-guidelines.md) dosyasını oku.
4. **Yap.** Görev, "Kabul Ölçütleri"ndeki her madde işaretlenebilir olduğunda bitmiştir — maddeler tek tek doğrulanır, varsayılmaz.
5. **Raporla.** Görev dosyasının "Sonuç" bölümünü doldur (ne yapıldı, hangi dosyalar/commit'ler, doğrulama çıktıları, açık kalanlar). `status: done` yap; ilerleyemiyorsan `status: blocked` ve nedenini yaz. Dizini güncelle.

## Kullanıcı için: yeni görev

1. [`_template.md`](_template.md) dosyasını kopyala, ad: `NNNN-short-name.md` (sıradaki 4 haneli numara, İngilizce kısa ad).
2. Başlık alanlarını ve bölümleri doldur; `status: todo`.
3. Aşağıdaki dizine bir satır ekle.

## Durumlar

`todo` → `in-progress` → `done` · takılırsa `blocked`

## Dizin

| # | Görev | Faz | Durum | Atanan |
|---|---|---|---|---|
| — | Henüz görev yok | | | |
