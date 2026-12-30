class_name PartySignals
extends RefCounted
## Zehirci, Alan büyücüsü ve Hücumcu'nun yer işaretleri partiye üst üste binmesin diye ortak kayıt (issue #160).
## Aralıkların kendisi her tipin ayar dosyasındadır (PoisonerTuning, ChargerTuning).
##
## Ağ notu: sadece sunucuda kullanılır.

## Son işaretin ve son hücumun başladığı fizik karesi.
static var _last_signal: int = -1000000
static var _last_charge: int = -1000000
## Son hücumun hedefi. Oyundan çıkmış olabilir.
static var _last_charge_target: Variant = null


static func get_seconds_since_signal() -> float:
	return _get_seconds_since(_last_signal)


static func get_seconds_since_charge() -> float:
	return _get_seconds_since(_last_charge)


static func was_last_charged(player: Player) -> bool:
	return is_instance_valid(_last_charge_target) and _last_charge_target == player


static func report_signal() -> void:
	_last_signal = Engine.get_physics_frames()


static func report_charge(target: Player) -> void:
	report_signal()
	_last_charge = _last_signal
	_last_charge_target = target


static func _get_seconds_since(frame: int) -> float:
	return float(Engine.get_physics_frames() - frame) / float(Engine.physics_ticks_per_second)
