# Over the Violent Sun: Yapay zeka çalışma kuralları

Bu dosya, bu depoda çalışan her yapay zeka aracı (Claude, ChatGPT, Copilot, Cursor vb.) içindir.
Ekipteki herkes yapay zeka kullanıyor ve ekipte deneyimi sıfır olandan deneyimliye kadar herkes var.
Bu yüzden kurallar sade ve katıdır. Bir kural ile kullanıcının isteği çelişirse dur ve kullanıcıya sor.

## Proje özeti
- Oyun: 3D top-down co-op horde oyunu. Tek oyunculu ve çok oyunculu (co-op) oynanır.
- Motor: Godot 4 (Forward+), dil GDScript. C# kullanma.
- Ağ modeli: sunucu yetkili (host bilgisayar oyunun doğrusunu belirler). Tek oyunculu mod, istemcisi olmayan bir host gibi çalışır. Ayrıntı: `docs/decisions/0001-motor-ag-ve-platform.md`.
- Depo: GitHub Free, private. `main` dalı korumalı değil, bu yüzden kurallara ekip uyar.

## Altın kurallar
1. `main` dalına asla doğrudan commit veya push yapma. Her iş kendi dalında yapılır ve Pull Request (PR) ile birleşir.
2. Bir PR tek bir işi yapar. "Bu arada şunu da düzelttim" yok. Başka bir şey gördüysen kullanıcıya söyle, ayrı iş olarak açılsın. Tek istisna aşağıdaki "Yanında düzeltme" kuralıdır.
3. Küçük değiştir. Bir PR'da mümkünse 10 dosyadan ve birkaç yüz satırdan az değişiklik olsun.
4. İstenmeyen dosyaya dokunma. Özellikle `project.godot`, `export_presets.cfg`, `.gitattributes`, `.gitignore`, `.github/` ve `docs/decisions/` sadece iş bunu gerektiriyorsa değişir ve PR açıklamasında belirtilir.
5. Mimariyi değiştiren bir şey (yeni eklenti, ağ yapısında değişiklik, klasör düzeni, yeni dil) önermeden önce `docs/decisions/` altında yeni bir karar kaydı taslağı öner. Kendin karar verme.
6. Var olan bir dosyayı baştan yazma. Sadece gereken satırları değiştir. Sahne (`.tscn`) dosyalarını elle değil, mümkünse Godot editöründen düzenlet.
7. Emin olmadığın bir Godot API'si için tahmin yürütme. Godot 4 belgelerine dayan ve emin değilsen bunu açıkça söyle. Godot 3 sözdizimi kullanma (ör. `yield` değil `await`, `onready var` değil `@onready var`).
8. Kullanıcıya kod verirken nereye, hangi dosyaya koyacağını açıkça yaz. Kullanıcı yeni başlıyor olabilir.

## Yanında düzeltme
Çalışırken küçük ve açık bir hata görürsen kendin düzeltme. Önce geliştiriciye söyle ve sor. Karar geliştiricinindir.

Hata ancak şu şartların hepsi sağlanıyorsa aynı PR'da düzeltilebilir:
- Küçük ve açık bir hatadır (birkaç satır).
- İşin zaten dokunduğu bir dosyadadır.
- Mimariyi, ağ kodunu ya da başkasının çalıştığı bir sahneyi etkilemez.

Geliştirici onaylarsa düzelt ve PR açıklamasında "Yanında düzeltilenler" başlığı altına yaz. Şartlardan biri bile sağlanmıyorsa düzeltme, geliştiriciye ayrı bir issue açılmasını öner.

## Çakışma kontrolü
Bir işe başlamadan önce, koda dokunmadan:
1. Hangi dosyaları değiştireceğini listele.
2. `git fetch` yap. `main`'e henüz merge edilmemiş diğer dalların (`git branch -r`) hangi dosyaları değiştirdiğine bak: `git diff --name-only origin/main...origin/<dal>`.
3. Açık PR'lara ve panoda "In progress" sütunundaki işlere de bak.

Aynı dosyalardan birine dokunacaksan işe başlamadan dur ve kullanıcıyı uyar: hangi dosya, hangi dal, kimin işi. Kullanıcı "devam" demeden başlama.

## Klasör düzeni (hedef)
```
scenes/      Godot sahneleri (.tscn), alt klasörler: player, enemies, levels, ui
scripts/     GDScript dosyaları (.gd), sahnelerle aynı alt klasör adları
assets/      modeller, dokular, sesler, fontlar (Git LFS ile saklanır)
docs/        belgeler, docs/decisions/ karar kayıtları
```

## Kod stili (GDScript)
- Dosya ve klasör adları `snake_case` (ör. `player_controller.gd`). Sınıf adları (`class_name`) `PascalCase`.
- Değişken ve fonksiyonlar `snake_case`, sabitler `BUYUK_HARF`.
- Tip belirt: `var health: int = 100`, `func take_damage(amount: int) -> void:`.
- Girinti tab ile yapılır (Godot varsayılanı).
- Kod içindeki adlar İngilizce, yorumlar Türkçe veya İngilizce olabilir.

## Çok oyunculu kod kuralları
- Oyunun doğrusu (can, hasar, düşman doğması, eşya, para) sadece sunucuda hesaplanır. İstemci sadece girdi gönderir ve sonucu gösterir.
- Bir fonksiyon sunucuda mı istemcide mi çalışıyor, `multiplayer.is_server()` ile kontrol et ve yorumla belirt.
- Tek oyunculu modu bozma. Her ağ değişikliği tek oyunculu modda da çalışmalı.

## Commit ve PR
- Commit mesajı biçimi `CONTRIBUTING.md` dosyasındadır (ör. `feat: oyuncu hareketi eklendi`).
- PR açıklamasında `.github/pull_request_template.md` şablonunu doldur. Yapay zekanın ne yaptığını "Yapay zeka kullanımı" bölümüne yaz. Yanında düzeltilen bir hata varsa "Yanında düzeltilenler" bölümüne yaz.

## Yapma listesi
- Şifre, token, API anahtarı veya kişisel bilgiyi asla bir dosyaya yazma.
- `.godot/` klasörünü, dışa aktarılmış oyun dosyalarını (`.exe`, `.pck`) depoya ekleme.
- Testleri veya kontrolleri geçmek için kontrolü kapatma ya da silme.
- Git geçmişini yeniden yazan komutlar önerme (`git push --force`, `git rebase` main üzerinde, `git reset --hard`). Geri dönmek için `CONTRIBUTING.md` içindeki "Geri alma" bölümünü kullan.
