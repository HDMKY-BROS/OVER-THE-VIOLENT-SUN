class_name CinematicShot
extends Node
## Sinematik sahnenin tek planı: kamera nerede durur, nereye bakar, ne kadar sürer (issue #169).
##
## Bir sahne, altındaki planların sırayla oynamasıdır (CinematicDirector.play). Yerler sahnedeki
## Marker3D'lerden, süreler Inspector'dan gelir. Kodda koordinat yoktur.
## Kahramanın gözünden bakan plan: CinematicLook.

## Kameranın yeri.
@export var camera_point: Marker3D
## Kameranın baktığı nokta.
@export var look_at_point: Marker3D
## Doluysa kamera burada başlar, move_time içinde camera_point'e kayar. Boşsa önceki planın yerinden gelir.
@export var start_point: Marker3D
## Doluysa kamera bu düğümle birlikte gider (yürüyen araba). İşaretler onun çocuğu olmalı.
@export var carrier: Node3D
## Doluysa bu noktayla kamera arasına kaya, ağaç ya da duvar girince kamera bu noktaya yaklaşır
## (ör. kahramanın başı). Boşsa kamera tam işaretin yerindedir.
@export var clear_from: Marker3D
## Planın toplam süresi (kameranın buraya gelişi dahil).
@export_range(0.1, 30.0, 0.05, "suffix:s") var duration: float = 3.0
## Kameranın önceki yerinden buraya gelme süresi. 0: hemen geçer (kesme).
@export_range(0.0, 10.0, 0.1, "suffix:s") var move_time: float = 1.5
## Plan başlarken sahnenin kendi kodu bu adla haber alır (CinematicDirector.shot_started).
@export var event: StringName = &""
## CinematicDirector.wait_condition hazır değilse plan en fazla bu kadar uzar.
@export_range(0.0, 10.0, 0.1, "suffix:s") var max_wait: float = 0.0

@export_group("Görüş açısı")
## 0: oyun kamerasının açısı.
@export_range(0.0, 120.0, 1.0, "suffix:°") var fov: float = 0.0
## Açı plan başladıktan bu kadar sonra değişmeye başlar ve bu kadar sürede değişir.
@export_range(0.0, 10.0, 0.05, "suffix:s") var fov_delay: float = 0.0
@export_range(0.0, 10.0, 0.05, "suffix:s") var fov_time: float = 1.0
