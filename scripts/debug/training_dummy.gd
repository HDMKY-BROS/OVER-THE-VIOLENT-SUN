class_name TrainingDummy
extends Enemy
## Eğitim kuklası (issue #75): hareket etmez, saldırmaz, ölmez.
## Aldığı son hasarı ve son DPS_WINDOW saniyedeki saniye başı hasarı (DPS)
## başının üstündeki Label3D'de gösterir.
##
## Enemy'den türer, çünkü kahramanın otomatik saldırısı, yetenekleri ve
## CombatQuery hedef olarak Enemy sınıfını / "enemies" grubunu arar.
## enemy.gd'ye dokunulmaz, sadece burada üzerine yazılır.
##
## Ağ notu: hasar ve can sadece sunucuda değişir (Health). Bu yüzden yazı
## host'ta güncellenir. Tek oyunculu modda her şey yerelde çalışır.

## Kuklanın canı. Çok yüksek tutulur, sıfıra inerse yine de dolar.
@export_range(1000, 10000000, 1000) var dummy_max_health: int = 1000000

## DPS hesabındaki zaman penceresi.
const DPS_WINDOW: float = 5.0

## Son vuruşlar: [zaman, hasar] çiftleri (sadece sunucuda dolar).
var _hits: Array[Vector2] = []
var _last_hit: int = 0
## Oyun zamanı (oyun hızından etkilenir, Engine.time_scale).
var _clock: float = 0.0

@onready var _info_label: Label3D = $InfoLabel


func _ready() -> void:
	super()
	# Enemy kendi modelini (EnemyRig) ve can barını kurar, kuklada gerekmez.
	var rig: Node3D = get_node_or_null("EnemyRig") as Node3D
	if rig != null:
		rig.visible = false
	_mesh.visible = false
	if _health_bar != null:
		_health_bar.visible = false
	# Sunucuda çalışır: zırhsız, çok canlı. Böylece hasar sayıları ham görünür.
	if multiplayer.is_server():
		health.configure(dummy_max_health, 0.0, false)
	_update_label()


## Kukla hareket etmez ve saldırmaz. Enemy'nin _physics_process'i bilerek çağrılmaz.
func _physics_process(_delta: float) -> void:
	velocity = Vector3.ZERO


## Her bilgisayarda yerelde çalışır: eski vuruşları atar ve yazıyı günceller.
func _process(delta: float) -> void:
	_clock += delta
	while not _hits.is_empty() and _clock - _hits[0].x > DPS_WINDOW:
		_hits.pop_front()
	_update_label()


## Sunucuda çalışır (Health.damaged sadece sunucuda yayılır): vuruşu kaydeder.
## Enemy'nin yüzen hasar yazısı ve vurulma sesi korunur (super).
func _on_damaged(amount: int, is_critical: bool) -> void:
	super(amount, is_critical)
	_last_hit = amount
	_hits.append(Vector2(_clock, float(amount)))
	# Can yarının altına inerse sessizce doldur, kukla hiç ölmesin.
	if health.current_health < health.max_health / 2:
		_refill()


## Sunucuda çalışır: kukla ölmez. Enemy'nin _on_died'ı (silinme) bilerek çağrılmaz.
func _on_died() -> void:
	_refill()


func get_dps() -> float:
	var total: float = 0.0
	for hit: Vector2 in _hits:
		total += hit.y
	return total / DPS_WINDOW


func _refill() -> void:
	if not multiplayer.is_server():
		return
	health.current_health = health.max_health
	health.health_changed.emit(health.current_health, health.max_health)


func _update_label() -> void:
	if _info_label == null:
		return
	_info_label.text = "Son vuruş: %d\nDPS (%ds): %.1f" % [_last_hit, int(DPS_WINDOW), get_dps()]
