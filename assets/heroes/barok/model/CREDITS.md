# Barok 3D modeli ve animasyonları: kaynak ve lisans

## Model (`barok.fbx`)
- Gemini ile çizilen tam boy Barok görselinden **Meshy** (meshy.ai) ile üretildi (Image to 3D, ücretsiz plan).
- Lisans: **CC BY 4.0**. Ticari kullanım serbest, ama oyunun jenerik / hakkında
  bölümünde kaynak belirtilmeli: "Barok 3D model: Meshy (meshy.ai), CC BY 4.0".
- Ücretli Meshy planına geçilirse bu şart kalkar; o zaman burası güncellenir.
- `barok_0.png` modelin dokusudur, Godot içe aktarırken modelden çıkarır.

## İskelet ve animasyonlar (`anims/`)
- İskelet (rig) ve animasyonlar **Adobe Mixamo** (mixamo.com) ile yapıldı, "Pro Sword and Shield Pack".
- Mixamo karakter ve animasyonları oyunlarda ticari olarak telif ücreti olmadan kullanılabilir,
  kaynak belirtmek zorunlu değil.
- Dosya adı oyundaki görevidir. Mixamo'daki karşılıkları:

| Dosya | Oyunda | Mixamo adı |
|---|---|---|
| `idle.fbx` | Bekleme | Sword And Shield Idle |
| `run.fbx` | Koşu | Sword And Shield Run |
| `attack.fbx` | Normal vuruş | Sword And Shield Attack (yukarıdan vuruş) |
| `skill_q.fbx` | Q Kalkan Darbesi | Sword And Shield Attack (öne atılma) |
| `skill_w.fbx` | W Demir Kalkan | Sword And Shield Block Idle |
| `skill_e.fbx` | E Hücum Kırıcı | Sword And Shield Attack (Jump Attack) |
| `skill_r.fbx` | R Güneş Kalesi | Sword And Shield Slash (sıçrayıp diz çökerek vuruş) |
| `evade.fbx` | Kaçış | Sword And Shield Jump (Running Jump) |
| `death.fbx` | Ölüm | Sword And Shield Death (Falling Back Death) |

## Kılıç ve kalkan
- Koddan çizilir, dış dosya kullanılmaz (lisans gerekmez):
  `scripts/combat/sword_model.gd`, `scripts/combat/shield_model.gd`.
