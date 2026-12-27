class_name BridgeMap
extends Node3D
## Büyük haritanın (bridge_01) kök scripti (issue #130, karar kaydı 0007).
##
## Haritada yeni kahraman sistemi (Player + ArpgHeroData) oynanır. Bu script alt paneli kurar ve
## kahramanın öldürdüğü düşmanın ödülünü verir. Siviller, goblinler, kaya düşmesi ve
## açılış sahnesi (CaravanRaid, BarokOpening) kendi düğümlerindedir. Stat sistemi (Player.enable_stats) burada kapalıdır.
##
## Ağ notu: harita şimdilik tek oyunculudur. Ödülü sadece sunucu verir (multiplayer.is_server()),
## panel sadece görüntüdür.

const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")

@onready var _player: Player = $Player
@onready var _enemies: Node3D = $Enemies
@onready var _opening: BarokOpening = $BarokAcilisi


func _ready() -> void:
	var pause_menu: Node = PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)
	# İlk çocuk: Esc'i açık ekranlar ve yetenek hedefleme önce görsün.
	move_child(pause_menu, 0)
	# Açılış sahnesinin kahramanı (issue #170). 1-5 ile değiştirilebilir.
	_player.apply_hero(HeroCatalog.create_barok())
	var hud := ArenaHud.new()
	hud.name = "ArenaHud"
	add_child(hud)
	hud.bind(_player, null)
	hud.use_map_layout()
	hud.add_to_group(CinematicDirector.HUD_GROUP)
	$CivilianManager/CivilianCounter.add_to_group(CinematicDirector.HUD_GROUP)
	if multiplayer.is_server():
		_enemies.child_entered_tree.connect(_on_enemy_added)
	_opening.open()


## Sunucuda çalışır.
func _on_enemy_added(node: Node) -> void:
	var enemy := node as Enemy
	if enemy != null:
		enemy.killed.connect(_on_enemy_killed)


## Sunucuda çalışır: ödül sadece son vuruşu kahraman yaptıysa verilir. Bu haritada düşman
## tarafları birbirini de öldürür (issue #77), onların kavgası altın ve XP kazandırmaz.
func _on_enemy_killed(_enemy: Enemy, gold_reward: int, xp_reward: int) -> void:
	var killer := CombatLog.source as Player
	if killer != null:
		killer.add_rewards(gold_reward, xp_reward)
