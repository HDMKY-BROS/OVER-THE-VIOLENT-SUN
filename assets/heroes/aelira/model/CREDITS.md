# Aelira 3D modeli ve animasyonları: kaynak ve lisans

## Model (`aelira.fbx`)
- Tam boy Aelira görselinden **Meshy** (meshy.ai) ile üretildi (Image to 3D).
- Lisans: **CC BY 4.0** (ücretsiz plan). Ticari kullanım serbest, ama oyunun jenerik / hakkında
  bölümünde kaynak belirtilmeli: "Aelira 3D model: Meshy (meshy.ai), CC BY 4.0".
- `aelira_0.png` modelin dokusudur, Godot içe aktarırken modelden çıkarır.

## İskelet ve animasyonlar (`anims/`)
- İskelet (rig) ve animasyonlar **Adobe Mixamo** (mixamo.com) ile yapıldı.
- Mixamo karakter ve animasyonları oyunlarda ticari olarak telif ücreti olmadan kullanılabilir,
  kaynak belirtmek zorunlu değil.
- Dosya adı oyundaki görevidir. Hiçbiri Solarion'un kullandığı animasyon değil:

| Dosya | Oyunda | Mixamo adı |
|---|---|---|
| `idle.fbx` | Bekleme | Idle |
| `run.fbx` | Koşu | Run Forward |
| `attack.fbx` | Normal vuruş | Standing 1H Magic Attack 02 |
| `skill_q.fbx` | Q Şafak Işını | Two Hand Spell Casting |
| `skill_w.fbx` | W Zümrüt Kalkan Çemberi | Wide Arm Spell Casting |
| `skill_e.fbx` | E Işık Sarmaşığı | Spell Casting |
| `skill_r.fbx` | R Hayat Sunağı | Standing 2H Cast Spell 01 |
| `evade.fbx` | Kaçış | Quick Roll To Run |
| `death.fbx` | Ölüm | Standing React Death Right |

## Asa
- Koddan çizilir, dış dosya kullanılmaz (lisans gerekmez): `scripts/combat/staff_model.gd`.
