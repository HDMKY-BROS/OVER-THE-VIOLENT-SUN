# 0007: Büyük harita yeni kahraman sistemini kullanır

- **Durum:** Taslak (ekip onayı bekleniyor)
- **Tarih:** 2026-12-22
- **Karar verenler:** SedatAyass (öneren), ekip (onay)
- **İlgili:** [0004](0004-diablo-arpg-yonu.md) numaralı taslağın "`bridge_01.tscn` bozulmadan korunur" maddesini `bridge_01` için değiştirir, geri kalanı aynıdır.

## Bağlam
0004, eski kahraman sistemini (`Hero`, `HeroData`, `SkillData`) ve `test_map` ile `bridge_01` sahnelerini olduğu gibi korumayı öneriyordu.
Yeni kahramanlar ve paneller bu yüzden büyük haritaya gelmedi: orada sadece eski Veyra vardı ve yetenek çubuğu yoktu (#130).

## Karar
1. **`bridge_01` yeni sistemi kullanır:** sahnedeki kahraman `player.tscn` olur, 5 kahraman arasında geçilebilir.
2. **Alt panel `ArenaHud`'dur.** Haritaya özel kurulum `scripts/levels/bridge_map.gd` içindedir.
3. **Ödül son vuruşa verilir.** Bu haritada düşman tarafları birbirini de öldürür, onların kavgası altın ve XP kazandırmaz.
4. **Stat, feat ve yetenek ağacı bu haritada kapalı kalır.** Açılması ayrı bir iştir.
5. **Eski sistem silinmez:** `veyra.tscn` ve `test_map.tscn` aynen kalır.

## Sonuçlar
- Eski Veyra'nın statları ve yetenekleri yerine yeni Veyra'nınkiler geçerlidir.
- Yeni kahraman boştayken yakındaki düşmana kendiliğinden saldırmaz (eski `Hero.auto_attack_when_idle`).
- Harita hâlâ tek oyunculudur. Co-op için `CoopMap`'e geçmesi gerekir (0005).

## Değerlendirilen alternatifler
- Eski Veyra'yı bırakıp hazır `game_hud.tscn` panelini eklemek: küçük bir iş, ama yeni kahramanlar büyük haritada oynanamaz.
- Haritayı hemen `CoopMap` ve stat sistemine taşımak: tek PR için çok büyük.
