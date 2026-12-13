class_name HeroData
extends Resource
## Bir kahramanın sabit verisi: kimliği, sınıfı, görselleri, statları ve yetenekleri.
##
## Yeni kahraman eklemek için Inspector'da yeni bir HeroData (.tres) oluştur ve doldur.
## Sadece başlangıç değerlerini tutar, oyun sırasında değiştirilmez: aynı dosya
## o kahramanı seçen herkes arasında paylaşılır. Oyun sırasında değişen can, mana
## gibi değerler kahraman düğümünde tutulur ve sadece sunucuda değişir.
## Ayrıntı: docs/decisions/0002-kahraman-veri-yapisi.md

## Kahraman sınıfları.
enum HeroClass {
	TANK, ## Önde durur, hasar emer
	WARRIOR, ## Savaşçı: asıl hasarı verir (yakın veya uzak)
	MAGE, ## Büyücü: yeteneklerle alan hasarı ve kontrol
}

## Sınıfların oyuncuya görünen Türkçe adları, HeroClass sırasıyla.
const CLASS_DISPLAY_NAMES: Array[String] = ["Tank", "Savaşçı", "Büyücü"]

@export_group("Kimlik")
## Kodda kullanılan kısa ad, boşluksuz ve küçük harf (ör. "veyra").
@export var hero_id: StringName = &""
@export var hero_name: String = ""
## Unvan (ör. "Kara Ayaz").
@export var hero_title: String = ""
@export var hero_class: HeroClass = HeroClass.WARRIOR
## Seçim ekranında görünen kısa hikâye.
@export_multiline var short_bio: String = ""

@export_group("Görseller")
## Portre (HUD ve seçim ekranı). Dosya yoksa get_portrait() null döner.
@export_file("*.png", "*.jpg", "*.jpeg", "*.webp") var portrait_path: String = ""
## Oyun içi görüntü (3D modeli gelene kadar). Dosya yoksa get_sprite() null döner.
@export_file("*.png", "*.jpg", "*.jpeg", "*.webp") var sprite_path: String = ""

@export_group("Statlar")
@export_range(1, 10000, 10) var max_health: int = 500
@export_range(0, 10000, 10) var max_mana: int = 200
@export_range(0.5, 20.0, 0.1, "suffix:m/s") var move_speed: float = 5.0
@export_range(0, 1000, 1) var attack_damage: int = 30
@export_range(0.1, 10.0, 0.05, "suffix:/s") var attacks_per_second: float = 1.0
@export_range(0, 100, 1) var armor: int = 0
## Saldırı menzili. Yakın dövüş için ~2 m, okçu için ~12 m.
@export_range(0.5, 30.0, 0.5, "suffix:m") var attack_range: float = 2.0

@export_group("Yetenekler")
## Sırasıyla P, Q, W, E, R.
@export var skills: Array[SkillData] = []


## Sınıfın oyuncuya görünen adı (ör. "Savaşçı").
func get_class_display_name() -> String:
	return CLASS_DISPLAY_NAMES[hero_class]


## Uzaktan mı saldırıyor? Yakın dövüş ile ayırmak için basit eşik.
func is_ranged() -> bool:
	return attack_range > 3.0


## Verilen tuşa ("Q" gibi) atanmış yeteneği bulur, yoksa null döner.
func get_skill_by_hotkey(key: String) -> SkillData:
	for skill: SkillData in skills:
		if skill != null and skill.hotkey == key:
			return skill
	return null


## Portreyi yükler. Dosya yoksa hata vermeden null döner.
func get_portrait() -> Texture2D:
	return SkillData._load_texture_or_null(portrait_path)


## Oyun içi görüntüyü yükler. Dosya yoksa hata vermeden null döner.
func get_sprite() -> Texture2D:
	return SkillData._load_texture_or_null(sprite_path)
