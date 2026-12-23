class_name SurvivalCurve
extends Resource
## Hayatta kalma modunun bütün zorluk ayarları (issue #146). Sayılar
## scripts/enemies/waves/data/survival_curve.tres dosyasındadır, Inspector'dan değişir.
## F2 > Horde kaydırıcıları bu modu etkilemez (sanal oyuncu sayısı hariç).
##
## Düşmanın canı = tipin 1. seviye canı × can çarpanı × parti çarpanı. StatRules'taki düşman seviye ve
## oyuncu sayısı artışları (enemy_health_per_level, enemy_health_per_player...) burada kullanılmaz.
##
## Ağ notu: sadece sunucu okur, istemciye sonucu SurvivalRun gönderir.

const PATH: String = "res://scripts/enemies/waves/data/survival_curve.tres"

@export_group("Düşman gücü")
## 1. dalganın can çarpanı.
@export_range(0.1, 5.0, 0.01) var health_start: float = 0.8
## Her dalgada bir öncekine göre artış (0.08 = %8), son kolay dalgaya (easy_waves) kadar.
@export_range(0.0, 0.12, 0.001) var health_growth_easy: float = 0.08
## Kolay dalgalardan sonra.
@export_range(0.0, 0.12, 0.001) var health_growth: float = 0.1
@export_range(0.1, 5.0, 0.01) var damage_start: float = 0.6
## Son kolay dalgaya (easy_waves) kadar hasar artışı.
@export_range(0.0, 0.12, 0.001) var damage_growth_easy: float = 0.075
## Kolay dalgalardan listenin sonuna kadar.
@export_range(0.0, 0.12, 0.001) var damage_growth: float = 0.12
## Liste bittikten sonra. Oyuncu en yüksek seviyede durur, düşman büyümeye devam eder.
@export_range(0.0, 0.12, 0.001) var damage_growth_endless: float = 0.12
## İlk bu kadar dalga kolaydır.
@export_range(1, 20) var easy_waves: int = 5
## Mini boss'un canı ayrıdır ki dövüş ne çok kısa ne çok uzun sürsün: 1. dalgaya göre çarpan ve artışı.
@export_range(0.1, 20.0, 0.1) var boss_health_start: float = 3.2
## Listenin sonuna kadar, sonra boss_health_growth_endless.
@export_range(0.0, 0.12, 0.001) var boss_health_growth: float = 0.08
@export_range(0.0, 0.12, 0.001) var boss_health_growth_endless: float = 0.05

@export_group("Parti")
## İlk oyuncudan sonraki her oyuncu ve bot için artış (0.35 = %35). Tek oyuncuda etkisizdir.
@export_range(0.0, 2.0, 0.01) var party_health: float = 0.35
@export_range(0.0, 2.0, 0.01) var party_damage: float = 0.5
## Düşman ve elit sayısı.
@export_range(0.0, 2.0, 0.01) var party_count: float = 0.35
@export_range(0.0, 2.0, 0.01) var party_boss_health: float = 0.7

@export_group("Dalgalar")
## Sırayla 1. dalga, 2. dalga... Ağır tipli dalgayı düşman sayısıyla dengele.
@export var waves: Array[SurvivalWave] = []
## Liste bitince bu dalgadan sonrası baştan tekrarlanır.
@export_range(1, 100) var loop_start: int = 16
## Her tekrarda düşman sayısı bu oranda artar.
@export_range(0.0, 1.0, 0.01) var loop_count_growth: float = 0.2
@export_range(0, 20) var loop_enemy_levels: int = 4
@export_range(5, 150) var max_alive: int = 40
## Düşmanlar kaç yönden gelir.
@export_range(1, 4) var direction_count: int = 2

@export_group("Mola")
## 1. dalgadan önce.
@export_range(0.0, 120.0, 1.0, "suffix:s") var first_break_seconds: float = 10.0
## Puan dağıtmaya yetecek kadar. Oyuncu "Hazırım" ile kısaltabilir.
@export_range(0.0, 120.0, 1.0, "suffix:s") var break_seconds: float = 20.0
## Mini boss dalgasından sonra.
@export_range(0.0, 120.0, 1.0, "suffix:s") var boss_break_seconds: float = 30.0
## Mola başında ayaktaki herkesin dolan can oranı. 0: kapalı.
@export_range(0.0, 1.0, 0.05) var break_heal: float = 0.3
## Ölen oyuncu ve bot mola başında bu can oranıyla döner. 0: dönmez.
@export_range(0.0, 1.0, 0.05) var return_health: float = 0.5

@export_group("Takılan düşman")
## Bu kadar süre kimse hasar almazsa kalan düşmanların yeri gösterilir.
@export_range(5.0, 300.0, 1.0, "suffix:s") var stuck_show_seconds: float = 20.0
## Bu kadar süre kimse hasar almazsa mola başlar. Kalan düşmanlar yaşamaya devam eder.
@export_range(5.0, 300.0, 1.0, "suffix:s") var stuck_skip_seconds: float = 45.0


## Verilen dalganın (1'den başlar) bütün değerleri hesaplanmış kopyası. players: botlar dahil parti.
func get_wave(number: int, players: int = 1) -> SurvivalWave:
	var index: int = number - 1
	var cycle: int = 0
	if index >= waves.size():
		var first: int = clampi(loop_start, 1, waves.size()) - 1
		var length: int = waves.size() - first
		cycle = floori(float(index - waves.size()) / float(length)) + 1
		index = first + (index - waves.size()) % length
	var result := waves[index].duplicate() as SurvivalWave
	result.number = number
	var extra: float = float(players - 1)
	var solo_count: int = roundi(float(result.enemy_count) * (1.0 + loop_count_growth * float(cycle)))
	result.enemy_count = roundi(float(solo_count) * (1.0 + party_count * extra))
	result.elite_count = roundi(float(result.elite_count) * (1.0 + party_count * extra))
	result.enemy_level = mini(result.enemy_level + loop_enemy_levels * cycle, HordeDirector.MAX_LEVEL)
	# Listedeki ve liste bittikten sonraki dalga adımları.
	var listed: int = mini(number, waves.size())
	var endless: int = number - listed
	var easy: int = mini(listed, easy_waves)
	result.health_multiplier = health_start * pow(1.0 + health_growth_easy, easy - 1) \
		* pow(1.0 + health_growth, number - easy) * (1.0 + party_health * extra)
	result.boss_health_multiplier = boss_health_start * pow(1.0 + boss_health_growth, listed - 1) \
		* pow(1.0 + boss_health_growth_endless, endless) * (1.0 + party_boss_health * extra)
	result.damage_multiplier = damage_start * pow(1.0 + damage_growth_easy, easy - 1) \
		* pow(1.0 + damage_growth, listed - easy) * pow(1.0 + damage_growth_endless, endless) * (1.0 + party_damage * extra)
	result.max_alive = max_alive
	result.direction_count = direction_count
	return result


## Mini boss dalgasından sonra mola daha uzundur. next_number: moladan sonra gelecek dalga.
func get_break_seconds(next_number: int) -> float:
	if next_number <= 1:
		return first_break_seconds
	return boss_break_seconds if get_wave(next_number - 1).is_boss_wave() else break_seconds
