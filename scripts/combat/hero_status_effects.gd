class_name HeroStatusEffects
extends Node
## Kahramana işleyen durum etkileri (issue #160): zehir, sersemletme, yavaşlatma, korku. Kurtarma zarı ve
## temizleme de buradadır. Sadece stat sistemi açık kahramanlarda vardır (Player.enable_stats ekler), diğer
## haritalarda etkiler hiç işlemez. Düşmanın etkileri ayrıdır: StatusEffectComponent.
##
## Bağışıklık süresi ve etki sayısı sınırı bilerek yoktur: korunma kaçınmadan, kurtarmadan ve feat'lerden gelir.
## Yeni bir düşman etki verecekse vuruş anında try_apply() çağırması yeter.
##
## Ağ notu: zar, süre ve hasar sadece sunucuda hesaplanır (multiplayer.is_server()). İstemciye Player.net_effects
## gider; istemci sadece simgeleri çizer ve iki paket arasında süreyi kendisi sayar.

enum Kind {
	POISON, ## Süre boyunca can götürür
	STUN, ## Yürüyemez, saldıramaz, yetenek, kaçınma ve iksir kullanamaz
	SLOW, ## Yavaş yürür
	FEAR, ## Az hasar verir
}

const NODE_NAME: String = "HeroStatusEffects"
const GROUP: StringName = &"hero_status_effects"
const NAMES: PackedStringArray = ["Zehir", "Sersemletme", "Yavaşlatma", "Korku"]
const APPLIED_TEXTS: PackedStringArray = ["ZEHİRLENDİ", "SERSEMLEDİ", "YAVAŞLADI", "KORKTU"]
const COLORS: Array[Color] = [Color("7ddc3a"), Color("ffd94a"), Color("73c8ff"), Color("c08bff")]
## İstemciye giden sürenin adımı. Küçülürse ağ trafiği artar.
const NET_STEP: float = 0.5

## Kalan süreler, Kind sırasıyla. 0: etki yok.
var _left: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
## Etki güçlü türden mi, Kind sırasıyla.
var _strong: Array[bool] = [false, false, false, false]

# --- Sadece sunucuda dolar ---
var _slow_amount: float = 0.0
## Zehir hasarının biriken kısmı ve sıradaki hasara kalan süre.
var _poison_pending: float = 0.0
var _poison_timer: float = 0.0
## Zehri veren düşman, CombatLog.enemy_source biçiminde. Düşman ölmüş olabilir, bu yüzden kendisi tutulmaz.
var _poison_source: Array = []
## Geçici kurtarma bonusu (panzehir gibi hazırlıklar için, issue #184).
var _bonus_fort: int = 0
var _bonus_will: int = 0
var _bonus_left: float = 0.0

var _player: Player
var _hero_id: String = ""


static func find(target: Node) -> HeroStatusEffects:
	return target.get_node_or_null(NODE_NAME) as HeroStatusEffects if target != null else null


static func get_or_create(player: Player) -> HeroStatusEffects:
	var effects: HeroStatusEffects = find(player)
	if effects == null:
		effects = HeroStatusEffects.new()
		effects.name = NODE_NAME
		effects._player = player
		player.add_child(effects)
	return effects


## Sunucuda çalışır: etki veren vuruş target'a değdi. Zarı atar, tutmazsa etkiyi işler. İşlediyse true döner.
## Hedef kahraman değilse, kaçınıyorsa ya da bu haritada etkiler kapalıysa bir şey olmaz.
## dc: verenin zorluğu (0: zar yok). source: [EnemyArchetype id'si, instance id].
static func try_apply(target: Node, kind: Kind, is_strong: bool, dc: int, source: Array) -> bool:
	var effects: HeroStatusEffects = find(target)
	if effects == null or not effects.can_receive():
		return false
	var duration_mult: float = 1.0
	if dc > 0 and randf() < effects.get_save_chance(kind, dc):
		VfxHelper.spawn_floating_text(effects._player.get_parent(), effects._player.global_position + Vector3.UP * 0.4, "Direndi", Color(0.55, 0.85, 1.0))
		if not is_strong:
			return false
		duration_mult = HeroStatusTuning.get_tuning().strong_saved_duration
	effects.apply(kind, is_strong, duration_mult, source)
	return true


func _ready() -> void:
	add_to_group(GROUP)
	if _player.arpg_hero_data != null:
		_hero_id = _player.arpg_hero_data.get_net_id()
	_player.hero_changed.connect(_on_hero_changed)
	_player.revived.connect(clear)
	_player.health.died.connect(clear)
	if _player.downed != null:
		_player.downed.revived.connect(func(_helper: Player) -> void: clear())


# --- Sorular (sunucuda ve istemcide) ---

func is_active(kind: Kind) -> bool:
	return _left[kind] > 0.0


func is_strong(kind: Kind) -> bool:
	return is_active(kind) and _strong[kind]


func get_time_left(kind: Kind) -> float:
	return _left[kind]


func get_player() -> Player:
	return _player


# --- Sorular (sunucuda) ---

## Şu an yeni etki alabilir mi? Kaçınan, sinematikte ya da kaldırılınca korunan, yerde yatan ve ölen alamaz.
func can_receive() -> bool:
	return multiplayer.is_server() and _player.health.can_take_damage()


func get_speed_multiplier() -> float:
	return 1.0 - _slow_amount if is_active(Kind.SLOW) else 1.0


## Verdiği hasarın çarpanı (Combo.get_damage_multiplier sorar).
func get_damage_multiplier() -> float:
	return 1.0 - HeroStatusTuning.get_tuning().fear_damage_loss if is_active(Kind.FEAR) else 1.0


## Yerdeyken kanama hızı (DownedState sorar).
func get_bleeding_multiplier() -> float:
	return HeroStatusTuning.get_tuning().poison_bleeding if is_active(Kind.POISON) else 1.0


## Bu etkiden sıyrılma ihtimali: korkuya Will, diğerlerine Fort.
func get_save_chance(kind: Kind, dc: int) -> float:
	var stats: CombatStats = CombatStats.find(_player)
	if stats == null:
		return 0.0
	if kind == Kind.FEAR:
		return StatRules.save_chance(stats.will + _bonus_will, dc)
	var bonus: int = stats.fort + _bonus_fort
	if kind == Kind.POISON and _player.stat_block != null:
		bonus += int(_player.stat_block.sum_feats(&"poison_fort"))
	return StatRules.save_chance(bonus, dc)


# --- Değiştirme (sunucuda) ---

## Zarsız işler (F2 de bunu kullanır). Aynı etki toplanmaz, sadece süresi yenilenir; farklı etkiler birlikte durur.
func apply(kind: Kind, strong: bool, duration_mult: float = 1.0, source: Array = []) -> void:
	if not can_receive():
		return
	var tuning := HeroStatusTuning.get_tuning()
	var was_active: bool = is_active(kind)
	var was_strong: bool = is_strong(kind)
	var duration: float = 0.0
	match kind:
		Kind.POISON:
			duration = tuning.poison_seconds * duration_mult
			# Güçlü zehrin üstüne gelen basit zehir, ancak kalanından çok hasar verecekse onun yerine geçer.
			if was_strong and not strong and _left[kind] * tuning.strong_poison_per_second >= duration * tuning.poison_per_second:
				return
			_poison_source = source
			if not was_active:
				_poison_pending = 0.0
				_poison_timer = tuning.poison_interval
		Kind.STUN:
			# Süren sersemletme uzamaz. Bittikten sonra yenisi tutabilir.
			if was_active:
				return
			duration = tuning.stun_seconds * duration_mult
			_player.on_stunned()
		Kind.SLOW:
			duration = tuning.slow_seconds * duration_mult
			_slow_amount = tuning.slow_amount
		Kind.FEAR:
			duration = tuning.fear_seconds * duration_mult
	# Kısa süreli yenisi (zarı tutan) eskisini kısaltmasın. Gücü değişen zehirde yenisinin süresi geçerlidir.
	var is_replaced: bool = kind == Kind.POISON and was_strong != strong
	_left[kind] = maxf(_left[kind], duration) if not is_replaced else duration
	_strong[kind] = strong
	if not was_active or (strong and not was_strong):
		_show_text(("GÜÇLÜ ZEHİR" if strong and kind == Kind.POISON else APPLIED_TEXTS[kind]), COLORS[kind])
		CombatLog.report_event("%s: %s%s" % [CombatLog.get_actor_name(_player), "güçlü " if strong else "", NAMES[kind].to_lower()])


## Etkiyi temizler: Aelira'nın Q'su, iksir ve ileride panzehir (issue #184) hep bunu çağırır.
## fraction: kalan sürenin silinen kısmı (1: hepsi). Etki yoksa false döner.
func cleanse(kind: Kind, fraction: float = 1.0) -> bool:
	if not multiplayer.is_server() or not is_active(kind) or fraction <= 0.0:
		return false
	_left[kind] *= 1.0 - minf(fraction, 1.0)
	var is_gone: bool = not is_active(kind)
	_show_text("%s %s" % [NAMES[kind].replace("i", "İ").to_upper(), "TEMİZLENDİ" if is_gone else "AZALDI"], Color(0.6, 1.0, 0.75))
	return true


## Süreli kurtarma bonusu. Yenisi eskisinin yerine geçer.
func set_save_bonus(fort: int, will: int, seconds: float) -> void:
	if not multiplayer.is_server():
		return
	_bonus_fort = fort
	_bonus_will = will
	_bonus_left = seconds


## Bütün etkileri sessizce siler: ölüm, canlanma, kaldırılma, kahraman değişimi ve yeni deneme.
func clear() -> void:
	if not multiplayer.is_server():
		return
	_left.fill(0.0)
	_poison_pending = 0.0
	set_save_bonus(0, 0, 0.0)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		# İstemci sadece gösterir: bitişi sunucu bildirir, o yüzden sıfıra inmez.
		for kind: int in _left.size():
			if _left[kind] > 0.0:
				_left[kind] = maxf(_left[kind] - delta, 0.05)
		return
	if _bonus_left > 0.0:
		_bonus_left -= delta
		if _bonus_left <= 0.0:
			set_save_bonus(0, 0, 0.0)
	_update_poison(delta)
	for kind: int in _left.size():
		_left[kind] = maxf(_left[kind] - delta, 0.0)


## Zehir hasarı. Kaçınırken, korunurken ve yerdeyken süre akar ama can gitmez.
func _update_poison(delta: float) -> void:
	if not is_active(Kind.POISON):
		return
	var tuning := HeroStatusTuning.get_tuning()
	if _player.health.can_take_damage():
		var rate: float = tuning.strong_poison_per_second if _strong[Kind.POISON] else tuning.poison_per_second
		if _player.stat_block != null:
			rate *= 1.0 - clampf(_player.stat_block.sum_feats(&"poison_resist"), 0.0, 1.0)
		_poison_pending += float(_player.health.max_health) * rate * minf(delta, _left[Kind.POISON])
	_poison_timer -= delta
	# Son parça etkiyle birlikte işler.
	if _poison_timer > 0.0 and _left[Kind.POISON] > delta:
		return
	_poison_timer += tuning.poison_interval
	var amount: int = roundi(_poison_pending)
	if amount <= 0 or not _player.health.can_take_damage():
		return
	_poison_pending -= float(amount)
	var previous: Node = CombatLog.swap_source(null)
	var previous_enemy: Array = CombatLog.swap_enemy(_poison_source)
	CombatLog.is_effect = true
	_player.health.take_effect_damage(amount)
	CombatLog.is_effect = false
	CombatLog.swap_enemy(previous_enemy)
	CombatLog.swap_source(previous)
	VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position, "-%d" % amount, COLORS[Kind.POISON])


func _show_text(text: String, color: Color) -> void:
	VfxHelper.spawn_floating_text(_player.get_parent(), _player.global_position + Vector3.UP * 0.7, text, color, true)


## Seviye atlamak ve puan vermek de hero_changed yayar, onlarda etkiler kalır.
func _on_hero_changed(hero: ArpgHeroData) -> void:
	if hero.get_net_id() != _hero_id:
		clear()
	_hero_id = hero.get_net_id()


# --- Eşitleme ---

## Sunucuda: Player.net_effects'e yazılan değerler. Her etki için kalan süre (yukarı yuvarlanır), güçlüyse eksi.
func to_net() -> PackedFloat32Array:
	var values: PackedFloat32Array = []
	for kind: int in _left.size():
		values.append(ceilf(_left[kind] / NET_STEP) * NET_STEP * (-1.0 if _strong[kind] else 1.0))
	return values


## İstemcide: sunucudan gelen değerleri uygular.
func apply_net(values: PackedFloat32Array) -> void:
	if multiplayer.is_server() or values.size() != _left.size():
		return
	for kind: int in values.size():
		var seconds: float = absf(values[kind])
		_strong[kind] = values[kind] < 0.0
		# Yuvarlama yüzünden sayaç geri zıplamasın.
		if seconds == 0.0 or _left[kind] == 0.0 or absf(seconds - _left[kind]) > NET_STEP:
			_left[kind] = seconds
