class_name Health
extends Node
## Can bileşeni. Canı olan her şeye (oyuncu, düşman) alt düğüm olarak eklenir.
##
## Canın doğrusu sadece sunucuda değişir (multiplayer.is_server()).
## Tek oyunculu modda bu bilgisayar istemcisi olmayan bir host olduğu için
## is_server() true döner ve her şey yerelde çalışır. İstemcilere can
## eşitlemesi çok oyunculu iş gelince ayrı olarak eklenecek.

## Can her değiştiğinde yayılır (sunucuda).
signal health_changed(current_health: int, max_health: int)

## Can sıfıra indiğinde bir kez yayılır (sunucuda).
signal died

## En yüksek can. Oyun başında can bu değerle başlar.
@export_range(1, 10000, 1) var max_health: int = 100

## Şu anki can. Sadece sunucu değiştirir, diğerleri sadece okur.
var current_health: int = 0


func _ready() -> void:
	current_health = max_health


func is_dead() -> bool:
	return current_health <= 0


## Sunucuda çalışır: canı azaltır, sıfıra inerse died yayar.
func take_damage(amount: int) -> void:
	if not multiplayer.is_server():
		return
	if amount <= 0 or is_dead():
		return

	current_health = maxi(current_health - amount, 0)
	health_changed.emit(current_health, max_health)
	if current_health == 0:
		died.emit()
