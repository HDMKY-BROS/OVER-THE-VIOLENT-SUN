class_name HeroAbilityKit
extends RefCounted
## Bir kahramanın pasifi ve Q / W / E / R yetenekleri. Bu temel sınıf hiçbir şey yapmaz,
## her kahraman kendi dosyasında bundan türer (ör. BarokKit).
##
## Mana, bekleme süresi, yetenek ağacı ve ortak yardımcılar HeroAbilityController'dadır (ctrl).
## Yeni kahraman: buradan türeyen bir script yaz, HeroAbilityController._create_kit'e ekle.
##
## Ağ notu: bütün yöntemler sadece sunucuda çağrılır (HeroAbilityController). Tek istisna,
## istemcide de çalışan ve oyunun doğrusunu değiştirmeyen get_passive_max ve reset_passive'dir.

const Effect = SkillModifier.Effect

var ctrl: HeroAbilityController


func _init(p_ctrl: HeroAbilityController) -> void:
	ctrl = p_ctrl


## Kitin sayı tablosu: yetenek id -> {ad: sayı}. Sadece okunur.
func get_numbers() -> Dictionary[String, Dictionary]:
	return {}


## Yetenek ağır darbe mi, yani kombo patlatır mı (Combo)? Test botları sorar (issue #148).
func is_heavy_blow(_skill_id: String) -> bool:
	return false


## Yetenek düşmanları üstüne çekiyor mu (meydan okuma)? Test botları sorar (issue #147).
func is_taunt(_skill_id: String) -> bool:
	return false


## Yetenek gücüyle büyüyen miktar (hasar, kalkan, iyileştirme). bonus: ek çarpan, ör. ağacın kalkan bonusu.
static func scale_amount(base: float, power: float, bonus: float = 1.0) -> int:
	return roundi(base * power * bonus)


## HUD'da gösterilen en yüksek pasif yükü. 0: yük yok.
func get_passive_max() -> int:
	return 0


## Kahraman değişince ya da mana sıfırlanınca çağrılır.
func reset_passive() -> void:
	ctrl.passive_counter = 0


## Yakın dövüş normal saldırısı değdi.
func on_auto_attack_hit(_target_enemy: Enemy) -> void:
	pass


## Menzilli normal saldırı atılıyor: mermi işaret taşısın mı? Hazırsa harcar.
func take_mark_shot() -> bool:
	return false


## Mana ödendikten sonra, yetenekten hemen önce: güç ve yarıçap çarpanı.
func prepare_cast(_slot_index: int, _skill: ArpgSkillData) -> Dictionary:
	return {"power": 1.0, "radius": 1.0}


## Yeteneği çalıştırır. Bu kitte olmayan yetenek: false.
func cast_skill(_skill_id: String, _target_point: Vector3, _mult: float, _radius_mult: float) -> bool:
	return false
