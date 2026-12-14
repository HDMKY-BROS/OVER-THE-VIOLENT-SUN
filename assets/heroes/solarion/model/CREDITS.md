# Solarion 3D modeli ve animasyonları: kaynak ve lisans

## Model (`solarion.fbx`)
- Gemini ile çizilen tam boy Solarion görselinden **Meshy** (meshy.ai) ile üretildi (Image to 3D, ücretsiz plan).
- Lisans: **CC BY 4.0**. Ticari kullanım serbest, ama oyunun jenerik / hakkında
  bölümünde kaynak belirtilmeli: "Solarion 3D model: Meshy (meshy.ai), CC BY 4.0".
- Ücretli Meshy planına geçilirse bu şart kalkar; o zaman burası güncellenir.
- `solarion_0.png` modelin dokusudur, Godot içe aktarırken modelden çıkarır.

## İskelet ve animasyonlar (`anims/`)
- İskelet (rig) ve animasyonlar **Adobe Mixamo** (mixamo.com) ile yapıldı, "Pro Magic Pack".
- Mixamo karakter ve animasyonları oyunlarda ticari olarak telif ücreti olmadan kullanılabilir,
  kaynak belirtmek zorunlu değil.
- Dosya adı oyundaki görevidir. Mixamo'daki karşılıkları:

| Dosya | Oyunda | Mixamo adı |
|---|---|---|
| `idle.fbx` | Bekleme | Standing Idle 03 |
| `run.fbx` | Koşu | Standing Run Forward |
| `attack.fbx` | Normal vuruş | Standing 1H Magic Attack 01 |
| `skill_q.fbx` | Q Alev Küresi | Standing 2H Magic Attack 01 |
| `skill_w.fbx` | W Güneş Patlaması | Standing 2H Magic Area Attack 01 |
| `skill_e.fbx` | E Kor Sıçraması | Standing 1H Cast Spell 01 |
| `skill_r.fbx` | R Kıyamet Güneşi | Standing 2H Magic Area Attack 02 |
| `evade.fbx` | Kaçış | Standing Jump Running |
| `death.fbx` | Ölüm | Standing React Death Backward |

## Asa
- Koddan çizilir, dış dosya kullanılmaz (lisans gerekmez): `scripts/combat/staff_model.gd`.
