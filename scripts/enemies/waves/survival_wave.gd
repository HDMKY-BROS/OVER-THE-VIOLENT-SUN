class_name SurvivalWave
extends Resource
## Hayatta kalma modunun tek dalgası (issue #146): tablonun bir satırı. SurvivalCurve listesinde durur.
## Can ve hasar çarpanı burada değil, SurvivalCurve'dedir ki dalgadan dalgaya düzgün artsın.
## Sayılar tek oyuncu içindir, parti büyüdükçe SurvivalCurve artırır.

## Hangi hazır dalga (scripts/enemies/waves/data/).
@export var wave: HordeWave
@export_range(1, 100) var enemy_count: int = 5
## Listeden rastgele bu kadar düşman elit olur. Hazır dalganın kendi elitleri buna dahil değildir.
@export_range(0, 20) var elite_count: int = 0
## Sadece zırh sınıfını, isabeti, kurtarmayı ve zorluğu etkiler. Canı ve hasarı SurvivalCurve belirler.
@export_range(1, 40) var enemy_level: int = 1
## Dalganın tamamı kaç seviye kazandırır (0.5 = yarım seviye). Düşmanlara eşit bölünür.
@export_range(0.0, 3.0, 0.05) var player_levels: float = 0.5

# --- SurvivalCurve.get_wave doldurur, dosyada durmaz ---
var number: int = 0
var health_multiplier: float = 1.0
## Mini boss'un can çarpanı. Hasarı diğerleriyle aynı çarpanı kullanır.
var boss_health_multiplier: float = 1.0
var damage_multiplier: float = 1.0
var max_alive: int = 40
var direction_count: int = 2


func is_boss_wave() -> bool:
	return wave.entries.any(func(entry: HordeWaveEntry) -> bool:
		return EnemyArchetype.create(entry.archetype_id).is_miniboss)


## Bir düşmanın seviyenin yüzde kaçını kazandırdığı.
func get_levels_per_enemy() -> float:
	return player_levels / float(enemy_count)
