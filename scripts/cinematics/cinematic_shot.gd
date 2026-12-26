class_name CinematicShot
extends Node
## Sinematik sahnenin tek planı: kamera nerede durur, nereye bakar, ne kadar sürer (issue #169).
##
## Bir sahne, altındaki planların sırayla oynamasıdır (CinematicDirector.play). Yerler sahnedeki
## Marker3D'lerden, süreler Inspector'dan gelir. Kodda koordinat yoktur.

## Kameranın yeri.
@export var camera_point: Marker3D
## Kameranın baktığı nokta.
@export var look_at_point: Marker3D
## Doluysa bu noktayla kamera arasına kaya, ağaç ya da duvar girince kamera bu noktaya yaklaşır
## (ör. kahramanın başı). Boşsa kamera tam işaretin yerindedir.
@export var clear_from: Marker3D
## Planın toplam süresi (kameranın buraya gelişi dahil).
@export_range(0.1, 30.0, 0.1, "suffix:s") var duration: float = 3.0
## Kameranın önceki yerinden buraya gelme süresi. 0: hemen geçer (kesme).
@export_range(0.0, 10.0, 0.1, "suffix:s") var move_time: float = 1.5
