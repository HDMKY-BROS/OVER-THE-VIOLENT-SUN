# 0006: Fighter ve Support sınıfları

- **Durum:** Taslak (ekip onayı bekleniyor)
- **Tarih:** 2026-12-22
- **Karar verenler:** SedatAyass (öneren), ekip (onay)
- **İlgili:** [0002](0002-kahraman-veri-yapisi.md) numaralı kararın 2. maddesini (sınıf listesi) genişletir, geri kalanı geçerlidir.

## Bağlam
0002 numaralı kararda üç sınıf var: `TANK`, `WARRIOR`, `MAGE`. Yakın dövüşte hasar veren ve partiyi iyileştiren kahramanlar bu üçüne tam oturmuyor (#88, #108).
Ayrıca 0002 `HeroData` sınıfını anlatır. Oynanan kahramanlar artık `ArpgHeroData` (`scripts/heroes/arpg_hero_data.gd`) kullanıyor.

## Karar
1. **`ArpgHeroData.HeroClass` listesine iki sınıf eklenir:** `FIGHTER` (Dövüşçü) ve `SUPPORT` (Destek). Eski `HeroData` değişmez.
2. **Yeni değerler hep listenin sonuna eklenir.** Enum değerleri dosyalarda sayı olarak saklanır, araya eklemek var olan kayıtların anlamını değiştirir. Aynı kural `AuraType` için de geçerlidir.
3. **Sınıf ile rol ayrı şeylerdir.** `HeroClass` ekranda görünen sınıftır. Partideki görev `main_role` ve `side_role` ile belirlenir, botlar da role ve menzile bakar.
4. **Sınıfın sayıları `ClassData` dosyasındadır:** `fighter.tres` ve `support.tres`.
5. **Destek etkileri sunucuda hesaplanır** (0001 numaralı karar): `REGEN` aurası ve `AoeZone` parti iyileştirmesi. Yerdeki ve ölü kahraman iyileşmez.

## Sonuçlar
- Yeni kahraman PR'ları sadece kahraman kaydını, yeteneklerini ve modelini ekler.
- `REGEN` aurasının gücü saniyedeki orandır: `0.02`, saniyede en yüksek canın %2'si demektir.
- Yeni ırk dosyaları (`ork`, `elf`) karakter ekranında bütün kahramanlar için seçilebilir olur, çünkü ekran ırk klasörünün tamamını okur.

## Değerlendirilen alternatifler
- Yeni sınıf eklemeyip Fighter için `WARRIOR`, Support için `MAGE` kullanmak: kod değişmez ama ekranda yanlış sınıf görünür.
- Sınıf listesini enum yerine tamamen `ClassData` dosyalarından okumak: daha esnek, ama arayüzde ve kahraman kayıtlarında daha büyük bir değişiklik ister.
