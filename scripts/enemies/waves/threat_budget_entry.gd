class_name ThreatBudgetEntry
extends Resource
## Tehdit bütçesinin tek satırı (issue #147): bir düşman tipi dalgalara ne zaman ve ne kadar girer.
## Bedeli burada değil, tipin karakter kâğıdındadır (MinionSheet.threat_points).

## Karakter kâğıdının id'si (ör. "goblin_warrior").
@export var archetype_id: String = ""
## Bu dalgadan önce gelmez. Bütçe küçükse (ThreatBudget.max_single_share) daha da geç gelir.
@export_range(1, 100) var unlock_wave: int = 1
## Aynı dalgada en fazla kaç tane. 0: sınırsız.
@export_range(0, 100) var max_count: int = 0
## Bütçeden bu tipe giden pay. En ucuz tipte: en az bu kadarı ona ayrılır, artan da ona gider.
@export_range(0.0, 1.0, 0.01) var budget_share: float = 0.25
