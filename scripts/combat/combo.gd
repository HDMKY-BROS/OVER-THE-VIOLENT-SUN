class_name Combo
extends RefCounted
## Durum etkisi kombolari (issue #87): biri dondurur, yakar ya da işaretler, ağır darbe patlatır.
## Kimin kurduğu fark etmez. Patlamaların kendisi StatusEffectComponent ve Enemy'dedir.
##
## Yeni bir ağır darbe (ör. #88'deki Fighter): vuruştan önce detonate() çağır.
##
## Ağ notu: sadece sunucuda çalışır (multiplayer.is_server()). Yazılar ve halkalar VfxHelper ile,
## donma ve yanma rengi Enemy.net_status ile istemciye gider.

## Tek ağır darbe en fazla bu kadar kombo patlatır, yoksa kalabalığı bir vuruşta silerdi.
const MAX_PER_BLOW: int = 3


## Sunucuda çalışır: ağır darbe bu düşmana değdi. Donmuşsa parçalar, yanıyorsa patlatır.
## power: patlatanın yetenek gücü çarpanı. limit: darbenin kalan hakkı. Patlayan kombo sayısını döner.
static func detonate(enemy: Enemy, power: float, limit: int) -> int:
	if enemy.status == null or enemy.health.is_dead():
		return 0
	var count: int = 0
	if count < limit and enemy.status.try_trigger_shatter(roundi(StatusEffectComponent.SHATTER_DAMAGE * (power - 1.0))):
		count += 1
	if count < limit and enemy.status.try_trigger_blast(power):
		count += 1
	return count


## Vuranın bu düşmana hasar çarpanı: Av İşareti × aura × korku × boss'un yönü. Kahraman vurmuyorsa ya da stat sistemi
## kapalıysa 1. Health her hasarda sorar.
static func get_damage_multiplier(target: Node) -> float:
	var attacker := CombatLog.source as Player
	var enemy := target as Enemy
	if attacker == null or enemy == null or attacker.stat_block == null:
		return 1.0
	var multiplier: float = 1.0
	if enemy.status != null:
		multiplier += enemy.status.get_mark_bonus()
	var aura: PartyAura = PartyAura.find(attacker)
	if aura != null:
		multiplier *= 1.0 + aura.get_received(ArpgHeroData.AuraType.DAMAGE)
	# Korkan kahraman az vurur (issue #160).
	if attacker.effects != null:
		multiplier *= attacker.effects.get_damage_multiplier()
	# Boss'un önü ve sırtı (issue #159).
	if enemy.behavior != null:
		multiplier *= enemy.behavior.get_damage_taken_multiplier(attacker)
	return multiplier
