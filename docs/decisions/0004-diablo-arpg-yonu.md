# 0004: Oyun türü ve görsel dil — Diablo tarzı karanlık gotik hikâyeli ARPG

- **Durum:** Taslak (ekip onayı bekleniyor)
- **Tarih:** 2026-12-13
- **İlgili karar:** [0001-motor-ag-ve-platform.md](0001-motor-ag-ve-platform.md)

## Bağlam
Prototip testleri sonucunda tek odalı arena/horde döngüsü yerine, keşif, görev akışı, ganimet (loot) ve boss karşılaşmalarıyla ilerleyen Diablo tarzı karanlık gotik bir aksiyon RPG (ARPG) yönünün *"Over the Violent Sun"* temasına çok daha uygun olduğu değerlendirildi.

## Önerilen karar
1. **Oynanış yapısı:** Bölümlere (Act) ayrılmış, her biri farklı mekânsal mimariye sahip (Katedral kuşatması, 360° radyal orman hub'ı, S-kıvrımlı volkanik lav köprüleri) ilerlemeli hikâye haritaları, NPC görev vericiler, ahlaki RPG seçimleri, kilitli kapı/mühür bulmacaları, sandıklar, şifa çeşmeleri, ganimet/ekipman düşüşleri (Sıradan / Büyülü / Nadir / Efsanevi), can iksirleri (`F`), kaçınma taklası (`Shift`) ve çok fazlı bölüm sonu bossları.
2. **Görsel dil:** Diablo II / IV tarzı karanlık gotik atmosfer — düşük anahtarlı (chiaroscuro) meşale ve fener ışığı (Light Radius), karanlık volkanik sis, ıslak kırık parke/bazalt taşlar, kan/altın aksanları ve cam kan/mana küreli kompakt arayüz.
3. **Ağ modeli:** 0001 kararındaki sunucu-yetkili host-client modeli (tek oyunculu = `OfflineMultiplayerPeer`) korunur; görev durumu, ganimet düşüşleri, hasar ve boss fazları sunucuda yürütülür.

## Sonuçlar
- Yeni klasör/sistemler (`scripts/quests/`, `scripts/loot/`, `scripts/campaign/`, `scripts/levels/campaign_act1-3.gd`, `scripts/ui/diablo_hud.gd`, `scripts/ui/diablo_minimap.gd`) eklenir.
- Mevcut `Hero` / `HeroData` / `SkillData` (0002, 0003) ve `test_map.tscn` / `bridge_01.tscn` sahneleri bozulmadan korunur; ARPG prototipi kendi `ArpgHeroData` / `ArpgSkillData` veri sınıflarını kullanır.
