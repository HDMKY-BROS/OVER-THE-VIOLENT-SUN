class_name CoopMap
extends Node3D
## Co-op oynanabilen haritaların ortak kökü (karar kaydı 0005, issue #85). ArenaMap'teki yöntemin
## aynısıdır: her oyuncuya bir kahraman doğar, düşmanlar ve efektler istemcilere gider.
## Haritanın scripti bundan türer, _ready'de setup_coop çağırır ve alttaki _on_... yöntemlerini doldurur.
##
## Ağ notu: doğurma ve eşitleme sadece sunucudadır (multiplayer.is_server()). Sahnedeki
## kahraman host'undur; tek oyunculuda istemci olmadığı için hiçbir şey doğmaz ve gönderilmez.

const PLAYER_SCENE_PATH: String = "res://scenes/player/player.tscn"
const ENEMY_SCENE_PATH: String = "res://scenes/enemies/enemy.tscn"

## Bu bilgisayarın kahramanı. Host'ta sahnedeki; istemcide doğunca atanır.
var local_player: Player
var _host_player: Player
var _players_container: Node3D
var _player_spawner: MultiplayerSpawner
## Sunucuda: haritayı yüklemiş istemciler.
var _ready_peers: Array[int] = []
## Son verilen bot numarası. Hep eksi, bir kez kullanılır.
var _last_bot_id: int = 0


## enemies: düşmanların doğduğu düğüm.
func setup_coop(host_player: Player, enemies: Node) -> void:
	_host_player = host_player
	_players_container = Node3D.new()
	_players_container.name = "Players"
	add_child(_players_container)

	_player_spawner = MultiplayerSpawner.new()
	_player_spawner.name = "PlayerSpawner"
	_player_spawner.spawn_function = _spawn_player
	add_child(_player_spawner)
	_player_spawner.spawn_path = _player_spawner.get_path_to(_players_container)
	_player_spawner.spawned.connect(_on_player_spawned)

	var enemy_spawner := MultiplayerSpawner.new()
	enemy_spawner.name = "EnemySpawner"
	enemy_spawner.add_spawnable_scene(ENEMY_SCENE_PATH)
	add_child(enemy_spawner)
	enemy_spawner.spawn_path = enemy_spawner.get_path_to(enemies)

	add_to_group(VfxHelper.RELAY_GROUP)
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		enemies.child_entered_tree.connect(_on_enemy_entered)
		host_player.died.connect(_on_player_died.bind(host_player))
		_on_player_joined(host_player)
		local_player = host_player
		_on_local_player_ready(host_player)
	else:
		# İstemci: kendi kahramanı doğana kadar arayüz kimseye bağlı değil.
		_notify_ready.call_deferred()


# --- Haritanın dolduracağı yöntemler ---

## Sunucuda: yeni bir kahraman haritada (host'unki dahil).
func _on_player_joined(_player: Player) -> void:
	pass


## Her bilgisayarda: kendi kahramanı hazır; kamera ve arayüz buna bağlanır.
func _on_local_player_ready(_player: Player) -> void:
	pass


## Sunucuda: bir kahraman öldü.
func _on_player_died(_player: Player) -> void:
	pass


func get_all_players() -> Array[Player]:
	var list: Array[Player] = [_host_player]
	for child: Node in _players_container.get_children():
		if child is Player and not child.is_queued_for_deletion():
			list.append(child as Player)
	return list


## Botlar hariç (issue #87).
func get_real_players() -> Array[Player]:
	return get_all_players().filter(func(p: Player) -> bool: return not p.is_bot())


# --- Oyuncular ---

## Sunucuda ve istemcilerde çalışır (MultiplayerSpawner): data = oyuncunun peer id'si,
## botta eksi sayı. Botun yetkisi sunucuda (1) kalır.
func _spawn_player(data: Variant) -> Node:
	var peer_id: int = int(data)
	var p := (load(PLAYER_SCENE_PATH) as PackedScene).instantiate() as Player
	if peer_id < 0:
		p.bot_id = peer_id
		p.name = "Bot%d" % -peer_id
	else:
		p.name = str(peer_id)
		p.set_multiplayer_authority(peer_id)
	var index: int = _players_container.get_child_count() + 1
	p.position = _host_player.position + Vector3(cos(index * 2.1) * 2.5, 0.0, sin(index * 2.1) * 2.5)
	return p


## Sunucuda çalışır: bot olarak bir kahraman doğurur ve istemcilere açar. Kararlarını AllyBot verir.
func spawn_bot() -> Player:
	_last_bot_id -= 1
	var bot := _player_spawner.spawn(_last_bot_id) as Player
	bot.died.connect(_on_player_died.bind(bot))
	_on_player_joined(bot)
	for peer_id: int in _ready_peers:
		bot.set_net_visible_for(peer_id, true)
	return bot


func _notify_ready() -> void:
	_client_map_ready.rpc_id(1)


## Sunucuda çalışır: istemci haritayı yükledi. Kahramanını doğurur ve durumları ona açar.
@rpc("any_peer", "call_remote", "reliable")
func _client_map_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id: int = multiplayer.get_remote_sender_id()
	if peer_id in _ready_peers:
		return
	_ready_peers.append(peer_id)
	var new_player := _player_spawner.spawn(peer_id) as Player
	new_player.died.connect(_on_player_died.bind(new_player))
	_on_player_joined(new_player)
	for p: Player in get_all_players():
		p.set_net_visible_for(peer_id, true)
	for other: int in _ready_peers:
		new_player.set_net_visible_for(other, true)
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Enemy and is_ancestor_of(node):
			(node as Enemy).set_net_visible_for(peer_id, true)


## İstemcide: kendi kahramanı doğdu.
func _on_player_spawned(node: Node) -> void:
	if multiplayer.is_server() or node.name != str(multiplayer.get_unique_id()):
		return
	local_player = node as Player
	_on_local_player_ready(local_player)


func _on_peer_disconnected(peer_id: int) -> void:
	_ready_peers.erase(peer_id)
	var p: Node = _players_container.get_node_or_null(str(peer_id))
	if p != null:
		p.queue_free()


# --- Düşmanlar ve efektler ---

## Sunucuda: yeni düşman hazır olunca haritayı yüklemiş oyunculara açılır (doğar).
func _on_enemy_entered(node: Node) -> void:
	var e := node as Enemy
	if e == null:
		return
	e.ready.connect(func() -> void:
		for peer_id: int in _ready_peers:
			e.set_net_visible_for(peer_id, true), CONNECT_ONE_SHOT)


## Sunucuda: VfxHelper efektini istemcilere iletir.
func relay_effect(method: StringName, args: Array) -> void:
	for peer_id: int in get_ready_peers():
		_show_effect.rpc_id(peer_id, method, args)


## Sunucuda: mermi / alan görüntüsünü istemcilere iletir (kind: projectile, aoe, puddle).
func relay_node_spawn(kind: StringName, props: Dictionary) -> void:
	for peer_id: int in get_ready_peers():
		_show_node_spawn.rpc_id(peer_id, kind, props)


## Sunucuda: haritayı yüklemiş ve hâlâ bağlı oyuncular.
func get_ready_peers() -> Array[int]:
	var connected: PackedInt32Array = multiplayer.get_peers()
	return _ready_peers.filter(func(peer_id: int) -> bool: return peer_id in connected)


## İstemcide çalışır, sadece sunucu çağırabilir: efekti oluşturur.
@rpc("authority", "call_remote", "unreliable")
func _show_effect(method: StringName, args: Array) -> void:
	VfxHelper.play_relayed(self, method, args)


## İstemcide çalışır, sadece sunucu çağırabilir: merminin / alanın görüntü kopyasını oluşturur.
## Kopya hasar vermez (SpellProjectile / AoeZone hasarı sadece sunucuda hesaplar).
@rpc("authority", "call_remote", "reliable")
func _show_node_spawn(kind: StringName, props: Dictionary) -> void:
	var node: Node3D = null
	match kind:
		&"projectile":
			node = SpellProjectile.new()
		&"aoe":
			node = AoeZone.new()
		&"puddle":
			node = PoisonPuddle.new()
		_:
			return
	for key: Variant in props:
		var key_text: String = str(key)
		if key_text.begins_with("@path:"):
			node.set(key_text.trim_prefix("@path:"), get_node_or_null(props[key] as NodePath))
		elif not key_text.begins_with("@"):
			node.set(key_text, props[key])
	add_child(node)
	if props.has("@transform"):
		node.global_transform = props["@transform"]
