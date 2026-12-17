class_name CombatTestMap
extends Node3D
## Savaş test haritalarının kök scripti (combat_test_01, issue #75).
##
## Harita scripts/tools/combat_test_builder.gd ile kurulur ve navmesh orada bake
## edilip sahneye kaydedilir. Navmesh boş kalmışsa (ör. biri sahneyi elle değiştirip
## bake etmeyi unuttuysa) burada, oyun açılırken bir kez bake edilir.
##
## Ağ notu: navmesh her bilgisayarda aynı geometriden çıkar, oyunun doğrusunu
## değiştirmez. Bu yüzden is_server() kontrolü yoktur. Tek oyunculu modda da aynı.

@export var navigation_region: NavigationRegion3D


func _ready() -> void:
	if navigation_region == null or navigation_region.navigation_mesh == null:
		return
	if navigation_region.navigation_mesh.get_polygon_count() > 0:
		return
	push_warning("CombatTestMap: navmesh boş, oyun açılırken bake ediliyor. Editörde 'Bake NavigationMesh' yapıp kaydedin.")
	# false: aynı karede bake et, böylece kahraman ve düşmanlar ilk karede yol bulur.
	navigation_region.bake_navigation_mesh(false)
