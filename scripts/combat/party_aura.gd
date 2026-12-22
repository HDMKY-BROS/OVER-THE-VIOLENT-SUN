class_name PartyAura
extends Node3D
## Aura sistemi (issue #87). Her kahramanda bir tane vardır: hem kahramanın yaydığı aurayı
## (ArpgHeroData.aura_*) hem de aldıklarını tutar. Aynı tür aura üst üste binmez, en güçlüsü çalışır.
## Yerdeki kahraman aura yaymaz ve almaz. Gücü CHA, yarıçapı Ateşli Hitabet büyütür.
##
## Ağ notu: kimin ne aldığı sadece sunucuda hesaplanır (multiplayer.is_server()). İstemciye sadece
## yerdeki halkanın yarıçapı gider (Player.net_aura).

const NODE_NAME: String = "PartyAura"
const CHECK_INTERVAL: float = 0.25
const RING_COLOR := Color(1.0, 0.72, 0.2, 0.55)
const REGEN_RING_COLOR := Color(0.3, 0.85, 0.55, 0.55)

## Şu an yaydığı auranın yarıçapı. 0: aura yok ya da yerde.
var radius: float = 0.0

var _player: Player
var _timer: float = 0.0
## Tür -> {"power": float, "owner": String}.
var _received: Dictionary[ArpgHeroData.AuraType, Dictionary] = {}
var _ring: MeshInstance3D
## Can yenileme aurasından biriken, henüz 1 cana ulaşmamış miktar.
var _regen_accum: float = 0.0


static func find(target: Node) -> PartyAura:
	return target.get_node_or_null(NODE_NAME) as PartyAura if target != null else null


static func get_or_create(player: Player) -> PartyAura:
	var aura: PartyAura = find(player)
	if aura == null:
		aura = PartyAura.new()
		aura.name = NODE_NAME
		aura._player = player
		player.add_child(aura)
	return aura


## Bu kahramanın aldığı bonus, 0.12 = +%12. Yoksa 0.
func get_received(type: ArpgHeroData.AuraType) -> float:
	return _received[type]["power"] if _received.has(type) else 0.0


## F4 kutusu için, ör. "+%12 hasar (Solarion)". Aura yoksa boş.
func describe() -> String:
	var parts: PackedStringArray = []
	for type: ArpgHeroData.AuraType in _received:
		parts.append("+%%%d %s (%s)" % [
			roundi(_received[type]["power"] * 100.0), ArpgHeroData.AURA_NAMES[type], _received[type]["owner"]])
	return ", ".join(parts)


## Auranın gücü: kahramanın değeri × CHA çarpanı.
func get_power() -> float:
	if _player.stat_block == null:
		return 0.0
	return _player.arpg_hero_data.aura_power * StatRules.aura_power_multiplier(_player.stat_block.get_mod(StatRules.Stat.CHA))


## Sunucuda çalışır: can yenilemeyi her karede, yarıçapı ve alınan auraları saniyede dört kez işler.
func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_apply_regen(delta)
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = CHECK_INTERVAL
	set_radius(_get_own_radius())
	_received.clear()
	if not _can_use_auras():
		return
	for node: Node in get_tree().get_nodes_in_group(&"players"):
		var other: PartyAura = find(node)
		if other == null or not other._reaches(_player):
			continue
		var type: ArpgHeroData.AuraType = other._player.arpg_hero_data.aura_type
		if other.get_power() > get_received(type):
			_received[type] = {"power": other.get_power(), "owner": other._player.arpg_hero_data.display_name}


## Sunucuda çalışır: REGEN aurası saniyede en yüksek canın oranı kadar iyileştirir (0.02 = %2).
## Yerdeki ve ölü kahraman iyileşmez, biriken miktar da silinir.
func _apply_regen(delta: float) -> void:
	var rate: float = get_received(ArpgHeroData.AuraType.REGEN)
	if rate <= 0.0 or not _can_use_auras():
		_regen_accum = 0.0
		return
	_regen_accum += rate * float(_player.health.max_health) * delta
	var whole: int = floori(_regen_accum)
	if whole > 0:
		_regen_accum -= float(whole)
		_player.health.heal(whole)


func _can_use_auras() -> bool:
	return not _player.health.is_dead() and not _player.is_lying()


func _get_own_radius() -> float:
	var hero: ArpgHeroData = _player.arpg_hero_data
	if hero == null or hero.aura_type == ArpgHeroData.AuraType.NONE or _player.stat_block == null or not _can_use_auras():
		return 0.0
	return hero.aura_radius * (1.0 + _player.stat_block.sum_feats(&"aura_radius"))


func _reaches(ally: Player) -> bool:
	var own_radius: float = _get_own_radius()
	var offset: Vector3 = ally.global_position - _player.global_position
	offset.y = 0.0
	return own_radius > 0.0 and offset.length() <= own_radius


func _get_ring_color() -> Color:
	var hero: ArpgHeroData = _player.arpg_hero_data
	return REGEN_RING_COLOR if hero != null and hero.aura_type == ArpgHeroData.AuraType.REGEN else RING_COLOR


## Her bilgisayarda: halkayı aktif kahramanın aura rengine boyar. İstemcide yarıçap kahramandan
## önce gelebilir ya da iki kahramanda aynı olabilir; renk o zaman da doğru kalsın (issue #124).
func refresh_color() -> void:
	if _ring != null:
		(_ring.material_override as StandardMaterial3D).albedo_color = _get_ring_color()


## Her bilgisayarda: yerdeki halkayı günceller (istemcide Player.net_aura çağırır).
func set_radius(new_radius: float) -> void:
	refresh_color()
	if is_equal_approx(new_radius, radius):
		return
	radius = new_radius
	if _ring == null:
		_ring = MeshInstance3D.new()
		_ring.mesh = TorusMesh.new()
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.position.y = 0.08
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ring.material_override = material
		add_child(_ring)
		refresh_color()
	_ring.visible = radius > 0.0
	if radius > 0.0:
		var torus := _ring.mesh as TorusMesh
		torus.outer_radius = radius
		torus.inner_radius = radius - 0.08
