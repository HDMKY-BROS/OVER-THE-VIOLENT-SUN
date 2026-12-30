class_name Health
extends Node
## Can, kalkan ve zırh bileşeni. Canı olan her şeye (oyuncu, düşman) alt düğüm olarak eklenir.
##
## Canın doğrusu sadece sunucuda değişir (multiplayer.is_server()).
## Tek oyunculu modda bu bilgisayar istemcisi olmayan bir host olduğu için
## is_server() true döner ve her şey yerelde çalışır.

## Can her değiştiğinde yayılır (sunucuda).
signal health_changed(current_health: int, max_health: int)

## Kalkan miktarı değiştiğinde yayılır (sunucuda).
signal shield_changed(current_shield: int)

## Hasar alındığında yayılır (sunucuda). Yüzen hasar yazıları için kullanılır.
signal damaged(amount: int, is_critical: bool)

## İyileşme olduğunda yayılır (sunucuda).
signal healed(amount: int)

## Can ölüm sınırına (death_threshold, normalde 0) indiğinde bir kez yayılır (sunucuda).
signal died

## En yüksek can. Oyun başında can bu değerle başlar.
@export_range(1, 50000, 1) var max_health: int = 100

## Fiziksel zırh. 0 iken hasar değişmez; arttıkça gelen hasarı Dota formülüyle azaltır.
@export_range(0.0, 100.0, 0.5) var armor: float = 0.0

## Şu anki can. Sadece sunucu değiştirir, diğerleri sadece okur.
var current_health: int = 0

## Can bu sayıya inince ölür. 0: can bitince ölür (düşman, sivil, eski haritalar).
## Yere düşebilen kahramanda DownedState bunu eksi yapar (issue #85).
var death_threshold: int = 0

## Yere düşebilen kahramanda DownedState kendini buraya yazar (issue #147). Düşman, sivil ve eski haritalarda null.
var downed: DownedState

## Gelen hasarı candan önce emen geçici kalkan ve kaçınma dokunulmazlığı (i-frame).
var current_shield: int = 0
var _shield_timer: float = 0.0
var invulnerable_timer: float = 0.0
## Sinematik koruması: hasar sessizce yok sayılır, "KAÇINDI!" yazmaz (issue #169). Normalde kapalı.
var _is_protected: bool = false
var _protection_left: float = 0.0
## Son hasarın kalkana giden kısmı (tehdit hesabı, issue #87).
var last_absorbed: int = 0


func _ready() -> void:
	if current_health <= 0:
		current_health = max_health


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	if invulnerable_timer > 0.0:
		invulnerable_timer = maxf(invulnerable_timer - delta, 0.0)
	if _protection_left > 0.0:
		_protection_left -= delta
	if _shield_timer > 0.0:
		_shield_timer -= delta
		if _shield_timer <= 0.0 and current_shield > 0:
			current_shield = 0
			shield_changed.emit(0)


func set_invulnerable(duration: float) -> void:
	if not multiplayer.is_server():
		return
	invulnerable_timer = maxf(invulnerable_timer, duration)


## Sunucu çağırır: sessiz korumayı açar ya da kapatır. linger: kapandıktan sonra kaç saniye daha sürsün.
func set_protected(value: bool, linger: float = 0.0) -> void:
	_is_protected = value
	_protection_left = 0.0 if value else linger


## Sunucu çağırır: seconds boyunca hasar sessizce yok sayılır (kaldırılan kahraman).
func protect_for(seconds: float) -> void:
	if multiplayer.is_server():
		_protection_left = maxf(_protection_left, seconds)


func is_dead() -> bool:
	return current_health <= death_threshold


## Ölmemiş ve yerde değil. Yerdeki kahramana hiçbir hasar işlemez, düşmanlar da onu hedef almaz.
func can_be_hit() -> bool:
	return not is_dead() and not is_lying()


## Şu an hasar işler mi? can_be_hit'ten farkı: kaçınma ve sessiz koruma da sayılır (HeroStatusEffects).
func can_take_damage() -> bool:
	return can_be_hit() and not _is_protected and _protection_left <= 0.0 and invulnerable_timer <= 0.0


## Kahraman yerde mi? Yere düşme sistemi yoksa hep false.
func is_lying() -> bool:
	return downed != null and downed.is_lying()


## Sunucuda çalışır: kahraman veya düşman tipine göre maksimum can ve zırhı ayarlar.
func configure(new_max_health: int, new_armor: float = 0.0, keep_ratio: bool = false) -> void:
	if not multiplayer.is_server():
		return
	# Yere düşmüş kahramanın (can 0 ya da altı) canı, azami can değişince dolmasın (issue #85).
	var is_down: bool = keep_ratio and current_health <= 0 and not is_dead()
	var ratio: float = 1.0
	if keep_ratio and max_health > 0 and current_health > 0:
		ratio = clampf(float(current_health) / float(max_health), 0.05, 1.0)
	max_health = maxi(new_max_health, 1)
	armor = maxf(new_armor, 0.0)
	if not is_down:
		current_health = maxi(roundi(float(max_health) * ratio), 1)
	current_shield = 0
	_shield_timer = 0.0
	health_changed.emit(current_health, max_health)
	shield_changed.emit(0)


## Sunucuda çalışır: geçici kalkan ekler veya yeniler.
func apply_shield(amount: int, duration: float) -> void:
	if not multiplayer.is_server() or amount <= 0 or is_dead():
		return
	current_shield = maxi(current_shield, amount)
	_shield_timer = maxf(_shield_timer, duration)
	shield_changed.emit(current_shield)


## Sunucuda çalışır: canı yeniler.
func heal(amount: int) -> int:
	if not multiplayer.is_server() or amount <= 0 or is_dead():
		return 0
	var old_health: int = current_health
	current_health = mini(current_health + amount, max_health)
	var gained: int = current_health - old_health
	if gained > 0:
		health_changed.emit(current_health, max_health)
		healed.emit(gained)
	return gained


## Sunucuda çalışır: canı doğrudan ayarlar; zırh, kalkan ve dokunulmazlık sayılmaz (DownedState, F2).
func set_health(value: int) -> void:
	if not multiplayer.is_server() or is_dead():
		return
	current_health = clampi(value, death_threshold, max_health)
	health_changed.emit(current_health, max_health)
	if is_dead():
		_die()


## Sunucuda çalışır: canı azaltır (önce zırh ve kalkan uygulanır), ölüm sınırına inerse died yayar.
func take_damage(amount: int, ignore_armor: bool = false, is_critical: bool = false) -> int:
	if not multiplayer.is_server():
		return 0
	if amount <= 0 or not can_be_hit():
		return 0
	if _is_protected or _protection_left > 0.0:
		return 0
	if invulnerable_timer > 0.0:
		var owner_3d := get_parent() as Node3D
		if owner_3d != null and owner_3d.get_parent() != null:
			VfxHelper.spawn_floating_text(owner_3d.get_parent(), owner_3d.global_position + Vector3.UP * 0.5, "KAÇINDI!", Color(0.55, 0.92, 1.0), true)
		return 0

	# Av İşareti ve aura (issue #87). Stat sistemi kapalıysa 1.
	var effective: float = float(amount) * Combo.get_damage_multiplier(get_parent())
	if not ignore_armor and armor > 0.0:
		var reduction: float = (0.05 * armor) / (1.0 + 0.05 * armor)
		effective *= (1.0 - reduction)
	var final_damage: int = maxi(roundi(effective), 1)
	_lose(final_damage)

	# DownedState bu sinyalde 3 Yara'lı kahramanı öldürebilir, died ikinci kez yayılmasın.
	var is_fatal: bool = is_dead()
	damaged.emit(final_damage, is_critical)
	if is_fatal:
		_die()

	return final_damage


## Sunucuda çalışır: kahramanın üstündeki etkinin hasarı (zehir, issue #160). Zırh işlemez, kalkan emer.
## damaged yayılmaz: her seferinde ekran sarsılmasın, kaldırma yavaşlamasın.
func take_effect_damage(amount: int) -> void:
	if not multiplayer.is_server() or amount <= 0 or not can_take_damage():
		return
	_lose(amount)
	if is_dead():
		_die()
	elif downed != null:
		downed._update_state()


## Hasarı önce kalkandan, sonra candan düşer.
func _lose(final_damage: int) -> void:
	var remaining: int = final_damage
	last_absorbed = 0
	if current_shield > 0:
		var absorbed: int = mini(current_shield, remaining)
		current_shield -= absorbed
		remaining -= absorbed
		last_absorbed = absorbed
		shield_changed.emit(current_shield)

	if remaining > 0:
		var old_health: int = current_health
		var lowest: int = downed.get_lowest_health_after_hit() if downed != null else death_threshold
		current_health = maxi(current_health - remaining, lowest)
		health_changed.emit(current_health, max_health)
		CombatLog.report_damage(get_parent(), old_health - current_health)


func _die() -> void:
	current_shield = 0
	_shield_timer = 0.0
	shield_changed.emit(0)
	died.emit()
