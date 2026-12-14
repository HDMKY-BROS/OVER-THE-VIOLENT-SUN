# Veyra 3D modeli ve animasyonları: kaynak ve lisans

## Model (`veyra.fbx`)
- Gemini ile çizilen Veyra görselinden **Meshy** (meshy.ai) ile üretildi (Image to 3D, ücretsiz plan).
- Lisans: **CC BY 4.0**. Ticari kullanım serbest, ama oyunun jenerik / hakkında
  bölümünde kaynak belirtilmeli: "Veyra 3D model: Meshy (meshy.ai), CC BY 4.0".
- Ücretli Meshy planına geçilirse bu şart kalkar; o zaman burası güncellenir.

## İskelet ve animasyonlar (`anims/`)
- İskelet (rig) ve animasyonlar **Adobe Mixamo** (mixamo.com) ile yapıldı, "Pro Longbow Pack".
- Mixamo karakter ve animasyonları oyunlarda ticari olarak telif ücreti olmadan kullanılabilir,
  kaynak belirtmek zorunlu değil.
- Dosya adları Mixamo'daki adların küçük harf ve alt çizgili hâlidir
  (ör. "Standing Draw Arrow" -> `standing_draw_arrow.fbx`). Oyunda animasyonun adı dosyanın adıdır.

## Yay ve ok
- Yay ve ok koddan çizilir, dış dosya kullanılmaz (lisans gerekmez):
  `scripts/combat/bow_model.gd`, `scripts/combat/arrow_model.gd`,
  sahneler `scenes/heroes/veyra/veyra_bow.tscn` ve `veyra_arrow.tscn`.
