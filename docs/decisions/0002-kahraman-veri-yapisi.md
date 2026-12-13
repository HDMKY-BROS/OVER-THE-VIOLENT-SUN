# 0002: Kahraman ve yetenek veri yapısı

- **Durum:** Öneri (ekip onayı bekleniyor)
- **Tarih:** 2026-12-13
- **Karar verenler:** SedatAyass (öneren), TuncaG (onay)

## Bağlam
Oyunda Tank, Savaşçı ve Büyücü sınıflarından kahramanlar olacak (#16). İlk kahraman Veyra (#17), sonra her sınıftan en az bir kahraman ve ileride daha fazlası gelecek.
Her kahramanın statları (can, mana, hız, hasar...), hikâyesi, görselleri ve 5 yeteneği (P, Q, W, E, R) var. Bu değerler kodun içine gömülürse her yeni kahraman için kod kopyalanır, denge ayarı için de kod değiştirmek gerekir.

## Karar
1. **Veri Godot `Resource` dosyalarında tutulur.** İki sınıf:
   - `HeroData` (`scripts/heroes/hero_data.gd`): ad, unvan, sınıf, kısa hikâye, portre ve sprite yolu, statlar, yetenek listesi.
   - `SkillData` (`scripts/heroes/skill_data.gd`): ad, tuş, açıklama, ikon yolu, bekleme süresi, mana maliyeti, hedefleme türü, menzil, alan yarıçapı.
   Yeni kahraman eklemek = Inspector'da yeni bir `.tres` dosyası doldurmak. Kod değişmez.
2. **Sınıf bir enum'dur:** `HeroData.HeroClass` = `TANK`, `WARRIOR` (Savaşçı), `MAGE` (Büyücü).
3. **Veri dosyaları sadece "başlangıç değerlerini" tutar.** Oyun sırasındaki can, mana, bekleme süresi gibi değişen değerler kahraman düğümünde tutulur ve sadece sunucuda değişir (0001 numaralı karar). `.tres` dosyaları oyun sırasında asla değiştirilmez, çünkü bir `Resource` aynı kahramanı seçen herkes arasında paylaşılır.
4. **Görseller dosya yolu olarak tutulur, doğrudan bağlanmaz.** `get_portrait()` gibi fonksiyonlar dosya yoksa `null` döner, oyun hata vermez. Böylece görseli henüz gelmemiş bir kahraman da denenebilir.
5. **Birimler 3D dünyaya göredir:** hız m/sn, menzil metre. Dota değerlerinden çevirirken kaba kural: `Dota değeri / 50` (ör. 240 hız ≈ 4.8 m/sn, 600 menzil = 12 m).
6. **Klasörler:** betikler `scripts/heroes/`, kahraman veri dosyaları ve sahneleri `scenes/heroes/<kahraman>/`, görseller `assets/heroes/<kahraman>/` (Git LFS).

## Sonuçlar
- Denge ayarı (ör. Veyra'nın canı) kodu açmadan Inspector'dan yapılır.
- Yeteneklerin davranışı (ne yaptığı) yine kodda yazılır. `SkillData` sadece sayıları ve görünüşü tutar. Davranışın nasıl bağlanacağı yetenek işinde (#19) belirlenir.
- `scripts/heroes/` yeni bir alt klasördür, CLAUDE.md'deki klasör listesine eklenmesi gerekebilir.

## Değerlendirilen alternatifler
- Statları kahraman betiğinde `@export` olarak tutmak: her kahraman için ayrı sahne ve betik kopyası gerekir, karakter seçim ekranı ve HUD veriyi sahne açmadan okuyamaz.
- JSON / CSV tablosu: Inspector'da düzenlenemez, görsel bağlamak zorlaşır, yeni başlayanlar için hata riski daha yüksek.
