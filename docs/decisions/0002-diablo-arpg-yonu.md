# 0002: Oyun türü ve görsel dil — Diablo tarzı karanlık gotik hikâyeli ARPG

- **Durum:** Taslak (ekip onayı bekleniyor)
- **Tarih:** 2026-12-13
- **İlgili karar:** [0001-motor-ag-ve-platform.md](0001-motor-ag-ve-platform.md)

## Bağlam
Prototip testleri sonucunda tek odalı arena/horde döngüsü yerine, keşif, görev akışı, ganimet (loot) ve boss karşılaşmalarıyla ilerleyen Diablo tarzı karanlık gotik bir aksiyon RPG (ARPG) yönünün *"Over the Violent Sun"* temasına çok daha uygun olduğu değerlendirildi.

## Önerilen karar
1. **Oynanış yapısı:** Bölümlere (Act) ayrılmış ilerlemeli hikâye haritaları, NPC görev vericiler, kilitli kapı/mühür bulmacaları, sandıklar, şifa çeşmeleri, ganimet/ekipman düşüşleri (Sıradan / Büyülü / Nadir / Efsanevi), can iksirleri (`F`) ve çok fazlı bölüm sonu bossları.
2. **Görsel dil:** Diablo II / IV tarzı karanlık gotik atmosfer — düşük anahtarlı (chiaroscuro) meşale ve fener ışığı (Light Radius), karanlık volkanik sis, ıslak kırık parke/bazalt taşlar, kan/altın aksanları ve cam kan/mana küreli karanlık demir arayüz.
3. **Ağ modeli:** 0001 kararındaki sunucu-yetkili host-client modeli (tek oyunculu = `OfflineMultiplayerPeer`) korunur; görev durumu, ganimet düşüşleri, hasar ve boss fazları sunucuda yürütülür.

## Sonuçlar
- Yeni klasör/sistemler (`scripts/quests/`, `scripts/loot/`, `scripts/levels/campaign_act1.gd`, `scripts/ui/diablo_hud.gd`) eklenir.
- Ekip onayından sonra tek tek küçük PR'lara bölünerek `main`'e aktarılabilir.
