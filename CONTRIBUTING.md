# Katkı rehberi

Bu rehber, ekipte herkesin aynı şekilde çalışması için. Git'i yeni öğreniyorsan sorun değil, adımları sırayla takip et.
Takıldığın yerde sormak, tahmin edip ilerlemekten her zaman daha iyidir.

## Temel kavramlar (kısaca)
- **Depo (repository):** projenin tüm dosyaları ve tüm geçmişi.
- **Commit:** dosyalarda yaptığın değişikliklerin kaydedilmiş bir fotoğrafı. Her commit'e geri dönülebilir.
- **Dal (branch):** `main`'den ayrılan kendi çalışma alanın. Burada ne yaparsan yap, `main`'i bozmaz.
- **Pull Request (PR):** "Benim dalımdaki değişiklikleri `main`'e katalım mı?" diye sorduğun istek. Ekip bakar, onaylar, sonra birleştirilir (merge).
- **Merge:** dalındaki değişikliklerin `main`'e katılması.
- **Revert:** bir değişikliği geri alan yeni bir commit. Geçmiş silinmez, üstüne "geri al" kaydı eklenir.
- **Tag (etiket):** belli bir commit'e verilen sürüm adı, ör. `v0.1.0`. "Oyunun çalışan hali buydu" diye işaret koymak gibi.

## Günlük akış
1. **İşi seç.** GitHub'da Issues sekmesinde bir iş (issue) aç ya da var olanı al. Kendini "Assignees" kısmına ekle ki başkası aynı işe başlamasın.
2. **main'i güncelle.** GitHub Desktop'ta Current branch: `main` seç, üstte **Fetch origin** ve varsa **Pull origin** bas.
3. **Dal aç.** Current branch > **New branch**. Adı aşağıdaki kurala uysun.
4. **Çalış ve küçük küçük commit at.** Her anlamlı adımdan sonra commit at.
5. **Publish branch** ile dalını GitHub'a gönder.
6. **PR aç.** Şablonu doldur. Issue numarasını yaz (ör. `Closes #12`).
7. **İnceleme.** En az bir kişi PR'a bakar ve oyunu kendi bilgisayarında açıp dener. GitHub Actions kontrolü yeşil olmalı.
8. **Merge.** Onaydan sonra PR'ı açan kişi **Squash and merge** ile birleştirir ve dalı siler.

## Dal adları
```
feature/kisa-aciklama   yeni özellik      (ör. feature/oyuncu-hareketi)
fix/kisa-aciklama       hata düzeltme     (ör. fix/dusman-duvardan-geciyor)
docs/kisa-aciklama      belge             (ör. docs/kurulum-rehberi)
art/kisa-aciklama       model, ses, doku  (ör. art/tank-karakter-modeli)
chore/kisa-aciklama     ayar, araç, düzen (ör. chore/gitattributes)
```
Küçük harf, Türkçe karakter yok, boşluk yerine tire.

## Commit mesajları
Biçim: `tür: ne yapıldı` (kısa, en fazla 72 karakter)
```
feat: oyuncu WASD ile hareket ediyor
fix: düşmanlar duvarın içinden geçmiyor
docs: kurulum adımları eklendi
art: tank karakter modeli eklendi
chore: .gitattributes eklendi
refactor: hasar hesabı ayrı dosyaya taşındı
```

## Yanında düzeltme
Normalde bir PR tek bir iş yapar. Çalışırken başka bir hata görürsen genelde ayrı bir issue açılır. Tek istisna şudur:

Aşağıdaki şartların **hepsi** sağlanıyorsa hatayı aynı PR'da düzeltebilirsin:
- Küçük ve açık bir hatadır (birkaç satır).
- İşin zaten dokunduğu bir dosyadadır.
- Mimariyi, ağ kodunu ya da başkasının çalıştığı bir sahneyi etkilemez.

Bu durumda PR açıklamasındaki **Yanında düzeltilenler** bölümüne ne düzelttiğini yaz. Şartlardan biri bile sağlanmıyorsa düzeltme, ayrı bir issue aç.

Yapay zeka böyle bir hata görürse önce sana sorar. Düzeltilip düzeltilmeyeceğine sen karar verirsin.

## Çakışma kontrolü
Bir işe başlamadan önce, koda dokunmadan:
1. Hangi dosyaları değiştireceğini listele.
2. `git fetch` yap. `main`'e henüz merge edilmemiş diğer dalların (`git branch -r`) hangi dosyaları değiştirdiğine bak: `git diff --name-only origin/main...origin/<dal>`.
3. Açık PR'lara ve panoda "In progress" sütunundaki işlere de bak.

Aynı dosyalardan birine dokunacaksan işe başlamadan dur. Hangi dosya, hangi dal, kimin işi olduğunu not et ve o kişiyle konuş. Yapay zeka bunu senin yerine kontrol eder ve çakışma bulursa seni uyarır. Sen "devam" demeden başlamaz.

## Godot'ya özel kurallar
- **Aynı sahneyi aynı anda iki kişi düzenlemesin.** `.tscn` dosyalarında çakışma çözmek zordur. Bir sahne üzerinde çalışacaksan issue'da ya da sohbette "X sahnesindeyim" de.
- Büyük sahneleri parçala: oyuncu, düşman, arayüz ayrı sahneler olsun ve ana sahneye eklensin.
- `project.godot` dosyasını değiştirdiysen (ör. yeni tuş ataması) PR açıklamasında belirt.
- Ekipte herkes aynı Godot sürümünü kullanır. Sürüm değişikliği bir karar kaydı ile yapılır.

## Yapay zeka kullanımı
- Yapay zekaya işe başlamadan önce `CLAUDE.md` dosyasını okut.
- Yapay zekanın yazdığı kodu anlamadan commit atma. Anlamadıysan yapay zekaya açıklat ya da PR'da sor.
- PR şablonundaki "Yapay zeka kullanımı" bölümünü dürüstçe doldur. Bu bir suçlama değil, incelemeyi yapanın nereye dikkat edeceğini bilmesi için.

## Geri alma (bir şey bozulursa)
Panik yok. Git'te kaydedilmiş hiçbir şey kaybolmaz.

| Durum | Ne yapılır |
|---|---|
| Henüz commit atmadım, değişikliği istemiyorum | GitHub Desktop > Changes'te dosyaya sağ tık > **Discard changes** |
| Kendi dalımda son commit'i geri almak istiyorum (henüz push etmedim) | History > son commit'e sağ tık > **Undo commit** |
| Kendi dalımda push ettiğim bir commit'i geri almak istiyorum | History > commit'e sağ tık > **Revert changes in commit** |
| Merge edilmiş bir PR `main`'i bozdu | GitHub'da o PR sayfasının altında **Revert** düğmesi var. Bu, geri alan yeni bir PR açar. O PR'ı merge et |
| Her şey karıştı, dalımı kurtaramıyorum | Değişikliklerini bir kenara kopyala, `main`'den yeni dal aç, baştan uygula. Ekipten yardım iste |

Yapılmayacaklar: `git push --force`, `main` üzerinde `rebase` veya `reset`. Bunlar başkalarının işini silebilir.

## Sürüm etiketleri (tag)
Oyun çalışır bir noktaya geldiğinde (ör. bir aşama bitince) `main` üzerine etiket konur:
- Biçim: `v0.AŞAMA.YAMA`, ör. `v0.1.0` (ilk oynanabilir hal), `v0.1.1` (küçük düzeltme), `v0.2.0` (sonraki aşama).
- Nasıl: GitHub'da sağdaki **Releases** > **Create a new release** > "Choose a tag" kutusuna `v0.1.0` yaz > Target: `main` > kısa bir not yaz > **Publish release**.
- Bir şey çok kötü bozulursa, en son etiketin halini Releases sayfasından indirip açabilirsiniz.

## Büyük dosyalar (Git LFS)
Modeller, dokular ve sesler Git LFS ile saklanır (`.gitattributes` dosyasında listeli). GitHub Desktop bunu otomatik yapar. Depoyu ilk açtığında "Initialize Git LFS" sorarsa **Initialize** de.
GitHub Free'de LFS için ücretsiz kota sınırlıdır. Ham çalışma dosyalarını (`.blend`, `.psd`) gerçekten gerekmedikçe depoya koyma, oyunda kullanılan dışa aktarılmış hali (`.glb`, `.png`) yeterli.

## Karar kayıtları
Önemli kararlar `docs/decisions/` altında numaralı dosyalarda tutulur (`0001-...md`, `0002-...md`). Bir karar değişirse eski dosya silinmez, yeni bir kayıt açılır ve eskisinin durumu "Yerini aldı: 000X" olarak güncellenir.
