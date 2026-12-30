class_name CombatLog
extends RefCounted
## Savaş olaylarını ölçüme bildiren ince köprü (issue #86). Hasarı ve zarı değiştirmez, sadece haber verir.
##
## Health hasarın kimden geldiğini bilmez. Bu yüzden vuran, vuruştan önce kendini "source" yapar, sonra
## eskisini geri koyar (swap_source). Mermi, alan ve yanma, oluştuğu andaki source'u saklar ve vururken
## geri koyar. Kahraman vurmuyorsa source null'dır (düşmanlar kendini yazmaz).
##
## Dinleyen yoksa (TestMetrics sadece savaş testi haritasında var) hiçbir şey olmaz.
##
## Olay günlüğü (issue #87): kombolar ve can simidi buraya satır yazar. F4 kutusu son satırları gösterir,
## debug build'de konsola da basılır.
##
## Ağ notu: sadece sunucuda dolar, çünkü hasar ve isabet zarı sadece orada hesaplanır.

## Şu an vuran kahraman. Kahraman değilse null.
static var source: Node = null
## Şu an vuran düşman: [EnemyArchetype id'si, instance id]. Düşman vurmuyorsa boş. source gibi mermi ve alan
## saklar. Düşmanın kendisi tutulmaz, çünkü mermi varmadan ölmüş olabilir.
static var enemy_source: Array = []
## Şu an işleyen hasarın geldiği yer (issue #160): merminin geliş yönü, alanın merkezi. null: vuran kahramanın yeri.
## Sadece hasarın yönüne bakan düşman okur (ShieldbearerBehavior).
static var hit_origin: Variant = null
## Şu an işleyen hasar bir durum etkisinden mi (zehir, issue #160)?
static var is_effect: bool = false
## (target: Node, lost_health: int). Gerçekten kaybedilen can; kalkanın emdiği ve ölümden artan sayılmaz.
static var on_damage: Callable
## (target: Node, is_hit: bool). Sadece zar atılan saldırılarda.
static var on_roll: Callable
## (setter: Player, detonator: Player). Sadece kuran ile patlatan farklıysa (issue #87).
static var on_combo: Callable
## Son olaylar, en yenisi sonda.
static var recent_events: PackedStringArray = []

const MAX_EVENTS: int = 6
## hit_origin: hasarın yönü yok (yanma).
const NO_ORIGIN := Vector3.INF
## Kahramanın canını en son azaltan düşmanın tipi (issue #146, sonuç kartı).
const LAST_HIT_META: StringName = &"last_hit_type"


## Yeni kaynağı yazar, eskisini döner. İş bitince dönen değerle tekrar çağır.
## Variant: saklanan kaynak bu arada silinmiş olabilir (oyundan çıkan oyuncu).
static func swap_source(new_source: Variant) -> Node:
	var previous: Node = source if is_instance_valid(source) else null
	source = new_source if is_instance_valid(new_source) else null
	return previous


## swap_source'un düşman hali: yenisini yazar, eskisini döner.
static func swap_enemy(new_enemy: Array) -> Array:
	var previous: Array = enemy_source
	enemy_source = new_enemy
	return previous


## swap_source'un hasarın yeri için olanı: yenisini yazar, eskisini döner.
static func swap_origin(new_origin: Variant) -> Variant:
	var previous: Variant = hit_origin
	hit_origin = new_origin
	return previous


static func report_damage(target: Node, lost_health: int) -> void:
	if lost_health <= 0:
		return
	if target is Player and not enemy_source.is_empty():
		target.set_meta(LAST_HIT_META, enemy_source[0])
	if target is Enemy:
		var threat: Threat = Threat.find(source)
		if threat != null:
			threat.add_damage_dealt(lost_health)
			threat.provoke(target)
	if on_damage.is_valid():
		on_damage.call(target, lost_health)


static func report_roll(target: Node, is_hit: bool) -> void:
	if on_roll.is_valid():
		on_roll.call(target, is_hit)


## Günlüğe bir satır ekler.
static func report_event(text: String) -> void:
	recent_events.append(text)
	if recent_events.size() > MAX_EVENTS:
		recent_events.remove_at(0)
	if OS.is_debug_build():
		print("[Savaş] ", text)


## Komboyu yazar, ör. "Veyra dondurdu, Barok parçaladı". Kuran bu arada silinmiş olabilir.
static func report_combo(setter: Variant, setter_did: String, detonator_did: String) -> void:
	report_event("%s %s, %s %s" % [get_actor_name(setter), setter_did, get_actor_name(source), detonator_did])
	if on_combo.is_valid() and is_instance_valid(setter) and setter != source and setter is Player and source is Player:
		on_combo.call(setter, source)


## Kahramanın adı. Kahraman değilse ya da silindiyse "?".
static func get_actor_name(actor: Variant) -> String:
	if not is_instance_valid(actor) or not (actor is Player) or (actor as Player).arpg_hero_data == null:
		return "?"
	return (actor as Player).arpg_hero_data.display_name
