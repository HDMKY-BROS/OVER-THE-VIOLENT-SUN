class_name SkillModifier
extends Resource
## Yetenek ağacındaki tek bir etki (issue #84): hangi değer, ne kadar.
## Pasif düğümde puan başına, kademe seçeneğinde bir kez uygulanır.

## Dosyalara sayı olarak yazılır: yenisini hep sona ekle, sırayı değiştirme.
enum Effect {
	DAMAGE, ## Yetenek gücü (hasar, kalkan, iyileştirme), 0.1 = +%10
	COOLDOWN, ## Bekleme süresi, -0.1 = %10 kısa
	MANA_COST, ## Mana bedeli, -0.1 = %10 ucuz
	RADIUS, ## Alan yarıçapı, oran
	RANGE, ## Menzil ya da atılma mesafesi, oran
	DURATION, ## Alanın ya da kalkanın süresi, oran
	FREEZE_DURATION, ## Donma süresi, oran
	STUN_DURATION, ## Sersemletme süresi, oran
	BURN_DAMAGE, ## Yanma hasarı, oran
	FROZEN_DAMAGE, ## Donmuş hedefe hasar, oran
	SHIELD, ## Kalkan miktarı, oran
	HEAL, ## İyileştirme miktarı, oran
	KNOCKBACK, ## Geri itme gücü, oran
	PULL, ## Merkeze çekme gücü, oran
	BOUNCES, ## Merminin sektiği ek hedef sayısı
	CHILL_STACKS, ## Ek Ayaz yükü
	PROJECTILES, ## Ek mermi sayısı
	ATTACK_DAMAGE, ## Kahraman: normal saldırı hasarı, oran
	ATTACK_SPEED, ## Kahraman: saldırı hızı, oran
	MOVE_SPEED, ## Kahraman: yürüme hızı, oran
	MANA_REGEN, ## Kahraman: mana yenilenmesi, oran
	MAX_MANA, ## Kahraman: en yüksek mana, oran
	HEALTH, ## Kahraman: can, sayı
	ARMOR_CLASS, ## Kahraman: AC, sayı
	ATTACK_BONUS, ## Kahraman: saldırı bonusu (isabet), sayı
	MARK, ## Kahraman: normal saldırının bıraktığı Av İşareti'nin parti hasarı, oran
	EVADE_COOLDOWN, ## Kahraman: kaçınma beklemesi, -0.1 = %10 kısa
	LOW_HEALTH_SHIELD, ## Kahraman: düşük canda kalkan, azami canın oranı
	LOW_HEALTH_REGEN, ## Kahraman: düşük canda saniyede iyileşme, azami canın oranı
}

@export var effect: Effect = Effect.DAMAGE
@export_range(-1000.0, 1000.0, 0.01) var value: float = 0.0
