class_name SkillData
extends Resource
## Bir yeteneğin sabit verisi: ad, tuş, açıklama, ikon ve sayılar.
##
## Sadece başlangıç değerlerini tutar, oyun sırasında değiştirilmez.
## Kalan bekleme süresi gibi değişen değerler kahraman düğümünde tutulur
## ve sadece sunucuda değişir. Ayrıntı: docs/decisions/0002-kahraman-veri-yapisi.md

## Yeteneğin nasıl hedeflendiği. Hedefleme göstergesi buna göre çizilir.
enum TargetType {
	PASSIVE, ## Kullanılmaz, her zaman etkin (ör. P)
	NO_TARGET, ## Tuşa basınca hemen çalışır
	DIRECTION, ## Bir yöne doğru (çizgi gösterge, ör. Delici Kırağı)
	POINT_AREA, ## Bir noktaya, alan etkili (daire gösterge, ör. Karanlık Tipi)
	UNIT, ## Tek bir hedef birime
}

## Kodda kullanılan kısa ad, boşluksuz ve küçük harf (ör. "delici_kiragi").
@export var skill_id: StringName = &""
## Oyuncunun gördüğü ad.
@export var skill_name: String = ""
## Tuş etiketi: "P", "Q", "W", "E" veya "R".
@export var hotkey: String = ""
## Açıklama kutusunda görünen metin.
@export_multiline var description: String = ""
## İkon dosyasının yolu. Dosya yoksa get_icon() null döner.
@export_file("*.png", "*.jpg", "*.jpeg", "*.webp", "*.svg") var icon_path: String = ""

@export_group("Değerler")
@export var target_type: TargetType = TargetType.NO_TARGET
@export_range(0.0, 300.0, 0.5, "suffix:s") var cooldown: float = 0.0
@export_range(0, 1000, 5) var mana_cost: int = 0
## Ne kadar uzağa kullanılabileceği. 0 = kahramanın kendisi.
@export_range(0.0, 50.0, 0.5, "suffix:m") var cast_range: float = 0.0
## Alan etkili yeteneklerin yarıçapı. Yönlü yeteneklerde çizginin yarı genişliği. 0 = alan yok.
@export_range(0.0, 20.0, 0.25, "suffix:m") var area_radius: float = 0.0
## Yönlü yeteneklerde koni açısı (ör. ok yelpazesi). 0 = düz çizgi.
@export_range(0.0, 180.0, 1.0, "suffix:°") var cone_angle: float = 0.0
@export_range(1, 10) var max_level: int = 4


## Yetenek pasif mi (tuşla kullanılmıyor mu)?
func is_passive() -> bool:
	return target_type == TargetType.PASSIVE


## İkonu yükler. Dosya yoksa veya yol boşsa hata vermeden null döner.
func get_icon() -> Texture2D:
	return _load_texture_or_null(icon_path)


static func _load_texture_or_null(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
