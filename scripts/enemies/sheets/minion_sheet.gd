class_name MinionSheet
extends EnemySheet
## Normal düşmanın karakter kâğıdı (issue #168). Seviye düşmanın kimliğidir: oyuncu seviyesi, kişi sayısı ve
## hayatta kalma çarpanları uygulanmaz. Dosyalar scripts/enemies/sheets/data/ altında durur, Inspector'dan değişir.
##
## Sadece isteyen harita kullanır: CombatTestMap bunları HordeDirector.minion_sheets'e yazar.
##
## Ağ notu: harita kâğıtları istemcide de yükler; istemci sadece ad, seviye ve görünüş için okur (Enemy).

@export var display_name: String = ""
## Burada yazmayan her şey (hız, menzil, saldırı hızı, ödül, taraf) bu EnemyArchetype tipinden gelir.
@export var base_archetype_id: String = "melee"
## BehaviorCatalog'daki davranış, ör. &"flanker". Boşsa hedefe düz koşan eski davranış.
@export var behavior: StringName = &""
## Goblin Şefi (issue #147): başka Şef onu hızlandırmaz, botlar güçlü yeteneklerini ona da harcar.
@export var is_chief: bool = false
## Meydan okunabilir (issue #147). Açık: davranışı ne olursa olsun tankın meydan okumasını dinler.
## Kapalı: davranışı karar verir (Koşucu dinler; Kuşatıcı, Sürü ve Pusucu dinlemez).
@export var is_tauntable: bool = false
## Koordineli dalgada takım lideri olabilir (Squad, issue #147). Tehdit puanı en yüksek olan önce seçilir.
@export var can_lead: bool = false

@export_group("Uyarı veren (issue #160)")
## Kahramana zehir gibi etkiler verir. Dalgadaki payı ortak sınıra girer (ThreatBudget.max_effect_share).
@export var gives_effects: bool = false
## Diğer goblinleri iyileştirir. Can barındaki uyarı simgesi damla yerine artı olur.
@export var is_healer: bool = false
## Yer işaretinin ve can barındaki uyarı simgesinin rengi; botlar bu düşmana öncelik verir. Saydamsa işaret
## kırmızıdır, simge yoktur.
@export var effect_color: Color = Color.TRANSPARENT
## Yer işaretinin deseni.
@export var telegraph_pattern: Telegraph.Pattern = Telegraph.Pattern.NONE
## Dalgada varsa dalga başındaki "... geliyor!" uyarısında geçen kısa ad, ör. "Zehirci".
@export var arrival_name: String = ""

@export_group("Elle ayarlanan güç")
## Can zarı, CON ve feat'ler bunun üstüne eklenir.
@export_range(1, 5000) var base_health: int = 60
## STR ve feat çarpanlarından önceki vuruş hasarı.
@export_range(1, 1000) var weapon_damage: int = 10
## AC'ye eklenen zırh. Sınıfın zırhı yerine geçer.
@export_range(0, 30) var ac_armor: int = 0
## Dalga bütçesindeki bedeli (ThreatBudget, issue #147). Tek kahramana göre ölçüldü.
@export_range(0, 100) var threat_points: int = 1

@export_group("Hız ve menzil (isteğe bağlı)")
## 0: temel tipteki değer kullanılır. Üçü için de geçerli.
@export_range(0.0, 10.0, 0.05, "suffix:vuruş/s") var attack_speed: float = 0.0
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var move_speed: float = 0.0
@export_range(0.0, 20.0, 0.1, "suffix:m") var attack_range: float = 0.0

@export_group("Kontrol direnci (isteğe bağlı)")
## Donma ve sersemletme en fazla bu kadar sürer. 0: sınır da direnç de yok. Hasar, yanma ve yavaşlatma etkilenmez.
@export_range(0.0, 10.0, 0.1, "suffix:s") var max_control_seconds: float = 0.0
## Etki bitince bu kadar süre yenisi tutmaz. max_control_seconds 0 ise kullanılmaz.
@export_range(0.0, 60.0, 0.5, "suffix:s") var control_resist_seconds: float = 0.0


func create_stat_block() -> StatBlock:
	var block: StatBlock = super()
	# Sınıf dosyası kademeler arasında ortaktır, zırh kademeye özel.
	block.class_data = class_data.duplicate() as ClassData
	block.class_data.ac_armor = ac_armor
	return block


## Kahramanlarla aynı toplam: temel can + can zarı + CON + feat'ler.
func get_max_health(block: StatBlock) -> int:
	return base_health + StatRules.level_health(class_data.hit_die, level) \
		+ StatRules.bonus_health(block.get_mod(StatRules.Stat.CON), level) + int(block.sum_feats(&"health"))


func get_damage(block: StatBlock, is_ranged: bool) -> int:
	var stat_multiplier: float = StatRules.attack_damage_multiplier(
		is_ranged, block.get_mod(StatRules.Stat.STR), block.get_mod(StatRules.Stat.DEX))
	return roundi(float(weapon_damage) * stat_multiplier * (1.0 + block.sum_feats(&"attack_damage")))
