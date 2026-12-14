class_name DiabloMinimap
extends Control
## Sağ alt köşede kompakt Diablo tarzı canlı mini harita (M tuşu ile aç/kapa).
## Oyuncu yönü, düşmanlar, elit/boss hedefleri, NPC'ler, kitabeler, sandıklar,
## şifa çeşmeleri, mühür/totemler ve kapıları gerçek zamanlı çizer.

const RADAR_RADIUS: float = 46.0
const BG_COLOR := Color(0.04, 0.04, 0.06, 0.78)
const BORDER_COLOR := Color(0.56, 0.42, 0.22, 0.92)
const GRID_COLOR := Color(0.32, 0.30, 0.38, 0.22)

var _player: Player
var _accent_color: Color = Color(0.95, 0.74, 0.28)
var _pulse: float = 0.0


func bind_player(player: Player, accent: Color = Color(0.95, 0.74, 0.28)) -> void:
	_player = player
	_accent_color = accent


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse += delta
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var center: Vector2 = size * 0.5
	var map_half: float = minf(size.x, size.y) * 0.5 - 6.0

	# Karanlık yarı saydam arka plan + ince bronz çerçeve
	draw_rect(rect, BG_COLOR, true)
	draw_rect(rect.grow(-1.0), BORDER_COLOR, false, 1.5)
	draw_rect(rect.grow(-3.5), Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.25), false, 1.0)

	# İnce radar ızgarası + mesafe çemberi
	draw_line(Vector2(center.x, 4.0), Vector2(center.x, size.y - 4.0), GRID_COLOR, 1.0)
	draw_line(Vector2(4.0, center.y), Vector2(size.x - 4.0, center.y), GRID_COLOR, 1.0)
	draw_arc(center, map_half * 0.65, 0.0, TAU, 32, GRID_COLOR, 1.0)

	# Kuzey göstergesi (üst orta minik altın üçgen)
	var n_tri := PackedVector2Array([
		Vector2(center.x, 3.0),
		Vector2(center.x - 4.0, 9.0),
		Vector2(center.x + 4.0, 9.0),
	])
	draw_colored_polygon(n_tri, _accent_color)

	if _player == null or not is_instance_valid(_player):
		return

	var p_pos: Vector3 = _player.global_position
	var world_to_px: float = map_half / RADAR_RADIUS

	# 1. Kilitli/Açık hikâye kapılarını yatay çizgi olarak çiz
	for node: Node in get_tree().get_nodes_in_group("locked_gates"):
		var gate := node as LockedGate
		if gate == null or not is_instance_valid(gate):
			continue
		var rel: Vector2 = Vector2(gate.global_position.x - p_pos.x, gate.global_position.z - p_pos.z) * world_to_px
		if absf(rel.x) > map_half or absf(rel.y) > map_half:
			continue
		var gp: Vector2 = center + rel
		var half_w: float = clampf(gate.gate_width * 0.5 * world_to_px, 6.0, 22.0)
		var g_col: Color = Color(0.35, 0.88, 1.0, 0.55) if gate.is_open else Color(1.0, 0.25, 0.18, 0.92)
		var right_3d: Vector3 = gate.global_transform.basis.x
		var axis2: Vector2 = Vector2(right_3d.x, right_3d.z).normalized() * half_w
		draw_line(gp - axis2, gp + axis2, g_col, 2.5)

	# 2. Etkileşimli nesneler (NPC, Kitabe, Şifa Çeşmesi, Mühür/Totem, Sandık, Portal)
	for node: Node in get_tree().get_nodes_in_group("interactables"):
		var prop := node as InteractableProp
		if prop == null or not is_instance_valid(prop):
			continue
		var rel: Vector2 = Vector2(prop.global_position.x - p_pos.x, prop.global_position.z - p_pos.z) * world_to_px
		if rel.length() > map_half:
			continue
		var pos2: Vector2 = center + rel
		match prop.prop_type:
			InteractableProp.PropType.QUEST_NPC, InteractableProp.PropType.NPC_SCOUT, InteractableProp.PropType.NPC_SEER, InteractableProp.PropType.NPC_BLACKSMITH:
				draw_circle(pos2, 3.8, Color(1.0, 0.86, 0.26))
				draw_arc(pos2, 5.0, 0.0, TAU, 12, Color(0.35, 0.96, 0.72, 0.7), 1.0)
			InteractableProp.PropType.LORE_STONE:
				if not prop.is_used:
					_draw_diamond(pos2, 3.6, Color(1.0, 0.90, 0.45))
			InteractableProp.PropType.HEALING_WELL:
				if not prop.is_used:
					draw_line(pos2 + Vector2(-3.5, 0.0), pos2 + Vector2(3.5, 0.0), Color(1.0, 0.35, 0.42), 2.0)
					draw_line(pos2 + Vector2(0.0, -3.5), pos2 + Vector2(0.0, 3.5), Color(1.0, 0.35, 0.42), 2.0)
			InteractableProp.PropType.RUNE_SHRINE, InteractableProp.PropType.MOON_TOTEM, InteractableProp.PropType.SOLAR_BRAZIER:
				if not prop.is_used:
					var s_col: Color = Color(0.45, 0.96, 1.0) if prop.prop_type == InteractableProp.PropType.MOON_TOTEM else Color(1.0, 0.42, 0.16)
					_draw_diamond(pos2, 4.4, s_col)
			InteractableProp.PropType.SHRINE_FRENZY, InteractableProp.PropType.SHRINE_PROTECTION, InteractableProp.PropType.SHRINE_GREED:
				if not prop.is_used:
					var b_col: Color = Color(1.0, 0.74, 0.16) if prop.prop_type != InteractableProp.PropType.SHRINE_PROTECTION else Color(0.35, 0.85, 1.0)
					_draw_diamond(pos2, 4.2, b_col)
			InteractableProp.PropType.CHEST:
				if not prop.is_used:
					draw_rect(Rect2(pos2 - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), Color(0.95, 0.76, 0.24), true)
			InteractableProp.PropType.ACT_PORTAL:
				var pr: float = 5.0 + sin(_pulse * 4.5) * 1.2
				draw_arc(pos2, pr, 0.0, TAU, 16, Color(0.35, 0.98, 0.75), 2.0)

	# 3. Düşmanlar, Elitler, Ara Bosslar ve Bölüm Bossu
	for node: Node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or not is_instance_valid(enemy) or enemy.health.is_dead():
			continue
		var rel: Vector2 = Vector2(enemy.global_position.x - p_pos.x, enemy.global_position.z - p_pos.z) * world_to_px
		if rel.length() > map_half:
			# Boss harita kenarında nabız atan ok olarak görünür
			if enemy.is_boss or enemy.is_miniboss:
				rel = rel.normalized() * (map_half - 2.0)
			else:
				continue
		var ep: Vector2 = center + rel
		if enemy.is_boss:
			_draw_diamond(ep, 6.2 + sin(_pulse * 5.0) * 0.9, Color(1.0, 0.22, 0.14))
			draw_arc(ep, 7.8, 0.0, TAU, 16, Color(1.0, 0.78, 0.24), 1.3)
		elif enemy.is_miniboss:
			_draw_diamond(ep, 5.2, Color(0.92, 0.28, 0.96))
		elif enemy.is_elite:
			draw_circle(ep, 3.8, Color(1.0, 0.70, 0.18))
		else:
			draw_circle(ep, 2.4, Color(0.95, 0.22, 0.22))

	# 4. Oyuncu yön oku (merkezde)
	var fwd: Vector3 = -_player.global_transform.basis.z
	var dir2: Vector2 = Vector2(fwd.x, fwd.z).normalized()
	if dir2.length_squared() < 0.01:
		dir2 = Vector2(0.0, -1.0)
	var side2: Vector2 = Vector2(-dir2.y, dir2.x)
	var p_tri := PackedVector2Array([
		center + dir2 * 6.5,
		center - dir2 * 4.0 + side2 * 4.2,
		center - dir2 * 2.0,
		center - dir2 * 4.0 - side2 * 4.2,
	])
	draw_colored_polygon(p_tri, Color(0.98, 0.96, 0.90))
	draw_polyline(p_tri, Color(0.10, 0.08, 0.05), 1.2)


func _draw_diamond(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0.0, -r),
		c + Vector2(r, 0.0),
		c + Vector2(0.0, r),
		c + Vector2(-r, 0.0),
	])
	draw_colored_polygon(pts, col)
