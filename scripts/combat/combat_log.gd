class_name CombatLog
extends RefCounted
## Savaş olaylarını ölçüme bildiren ince köprü (issue #86). Hasarı ve zarı değiştirmez, sadece haber verir.
##
## Health hasarın kimden geldiğini bilmez. Bu yüzden vuran, vuruştan önce kendini "source" yapar, sonra
## eskisini geri koyar (swap_source). Mermi, alan ve yanma, oluştuğu andaki source'u saklar ve vururken
## geri koyar. Kahraman vurmuyorsa source null'dır (düşmanlar kendini yazmaz).
##
## Dinleyen yoksa (TestMetrics sadece savaş testi haritasında var) hiçbir şey olmaz.
##
## Ağ notu: sadece sunucuda dolar, çünkü hasar ve isabet zarı sadece orada hesaplanır.

## Şu an vuran kahraman. Kahraman değilse null.
static var source: Node = null
## (target: Node, lost_health: int). Gerçekten kaybedilen can; kalkanın emdiği ve ölümden artan sayılmaz.
static var on_damage: Callable
## (target: Node, is_hit: bool). Sadece zar atılan saldırılarda.
static var on_roll: Callable


## Yeni kaynağı yazar, eskisini döner. İş bitince dönen değerle tekrar çağır.
## Variant: saklanan kaynak bu arada silinmiş olabilir (oyundan çıkan oyuncu).
static func swap_source(new_source: Variant) -> Node:
	var previous: Node = source if is_instance_valid(source) else null
	source = new_source if is_instance_valid(new_source) else null
	return previous


static func report_damage(target: Node, lost_health: int) -> void:
	if lost_health > 0 and on_damage.is_valid():
		on_damage.call(target, lost_health)


static func report_roll(target: Node, is_hit: bool) -> void:
	if on_roll.is_valid():
		on_roll.call(target, is_hit)
