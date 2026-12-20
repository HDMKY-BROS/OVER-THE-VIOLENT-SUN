class_name HordeWaveEntry
extends Resource
## Hazır dalganın tek satırı (issue #86): hangi düşmandan ne kadar.

## EnemyArchetype.create'in tanıdığı tip (ör. "runner", "golem").
@export var archetype_id: String = "melee"
## Dalgadaki payı: 3 ve 1 ağırlıklı iki satırda birincisinden üç kat fazla gelir.
@export_range(0.0, 20.0, 0.5) var weight: float = 1.0
## 0'dan büyükse ağırlık yerine hep tam bu kadar gelir (ör. 1 mini boss).
@export_range(0, 50) var fixed_count: int = 0
@export var is_elite: bool = false
