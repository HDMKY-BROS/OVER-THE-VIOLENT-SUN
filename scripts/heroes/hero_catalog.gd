class_name HeroCatalog
extends RefCounted
## Test ve prototip için oynanabilir kahramanları üretir.


static func get_all_heroes() -> Array[ArpgHeroData]:
	return [
		create_barok(),
		create_veyra(),
		create_solarion(),
		create_korgath(),
		create_aelira(),
	]


static func get_by_id(hero_id: String) -> ArpgHeroData:
	for hero: ArpgHeroData in get_all_heroes():
		if hero.id == hero_id:
			return hero
	return create_veyra()


## Paralı asker: şimdilik Barok'un geçici adla kopyası (issue #85).
static func create_mercenary() -> ArpgHeroData:
	var hero: ArpgHeroData = create_barok()
	hero.display_name = "Paralı Asker"
	hero.title = "Kiralık Kılıç"
	hero.is_mercenary = true
	return hero


## ArpgHeroData.get_net_id'nin tersi.
static func get_by_net_id(net_id: String) -> ArpgHeroData:
	return create_mercenary() if net_id.ends_with("*") else get_by_id(net_id)


## 1. TANK — Barok "Demir Siper"
static func create_barok() -> ArpgHeroData:
	var h := ArpgHeroData.new()
	h.id = "barok"
	h.stat_class = load("res://scripts/stats/data/classes/defender.tres") as ClassData
	h.default_background = load("res://scripts/stats/data/backgrounds/kervan_muhafizi.tres") as BackgroundData
	h.skill_tree = load("res://scripts/skill_tree/data/barok_tree.tres") as SkillTreeData
	h.display_name = "Barok"
	h.title = "Demir Siper"
	h.hero_class = ArpgHeroData.HeroClass.TANK
	h.main_role = ArpgHeroData.Role.FRONTLINE
	h.side_role = ArpgHeroData.Role.CONTROL
	h.summary = "Yüksek can, zırh, kalkan ve alan sersemletmeleriyle sürüyü omuzlayan ön cephe tankı."
	h.portrait_path = "res://assets/heroes/barok_portrait.jpg"
	h.primary_color = Color(0.28, 0.42, 0.58)
	h.secondary_color = Color(0.72, 0.55, 0.3)
	h.accent_color = Color(1.0, 0.78, 0.32)
	h.max_health = 780
	h.health_regen = 4.5
	h.max_mana = 240.0
	h.mana_regen = 6.5
	h.move_speed = 4.9
	h.attack_damage = 34
	h.attack_speed = 1.15
	h.attack_range = 2.2
	h.armor = 18.0
	h.is_ranged = false
	h.projectile_color = Color(1.0, 0.82, 0.35)
	h.skills = [
		ArpgSkillData.create(
			"barok_p", "Çelik Zırh", "P",
			"Pasif: Yüksek zırh ile hasar azaltır. Her 4. vuruş çevredeki düşmanlara 35 alan hasarı vurur.",
			0.0, 0.0, 0.0, 2.8, ArpgSkillData.TargetType.PASSIVE, Color(0.85, 0.72, 0.4)
		),
		ArpgSkillData.create(
			"barok_q", "Kalkan Darbesi", "Q",
			"Önündeki koniye kalkanla vurur: 70 hasar, geri itme ve 1.5 sn Sersemletme.",
			5.0, 40.0, 5.5, 4.8, ArpgSkillData.TargetType.DIRECTION, Color(1.0, 0.76, 0.25)
		),
		ArpgSkillData.create(
			"barok_w", "Demir Kalkan", "W",
			"4 sn boyunca 240 hasar emen kalkan açar ve yakındaki düşmanları sarsıp yavaşlatır.",
			10.0, 55.0, 0.0, 5.5, ArpgSkillData.TargetType.SELF_INSTANT, Color(0.45, 0.85, 1.0)
		),
		ArpgSkillData.create(
			"barok_e", "Hücum Kırıcı", "E",
			"Hedef yöne atılır, yolundaki düşmanlara 60 hasar verir ve varışta şok dalgası patlatır.",
			7.5, 50.0, 8.5, 3.0, ArpgSkillData.TargetType.DASH, Color(1.0, 0.58, 0.2)
		),
		ArpgSkillData.create(
			"barok_r", "Güneş Kalesi", "R",
			"Yere kalkan çakar: 6.5m alanda 145 hasar + 2.2 sn Sersemletme ve 5 sn can yenileyen altın kale alanı.",
			24.0, 105.0, 0.0, 6.5, ArpgSkillData.TargetType.SELF_INSTANT, Color(1.0, 0.82, 0.22)
		),
	]
	return h


## 2. SAVAŞÇI — Veyra "Kara Ayaz" (#17 & #19)
static func create_veyra() -> ArpgHeroData:
	var h := ArpgHeroData.new()
	h.id = "veyra"
	h.stat_class = load("res://scripts/stats/data/classes/ranger.tres") as ClassData
	h.default_background = load("res://scripts/stats/data/backgrounds/kiralik_kilic.tres") as BackgroundData
	h.skill_tree = load("res://scripts/skill_tree/data/veyra_tree.tres") as SkillTreeData
	h.display_name = "Veyra"
	h.title = "Kara Ayaz"
	h.hero_class = ArpgHeroData.HeroClass.WARRIOR
	h.main_role = ArpgHeroData.Role.CONTROL
	h.side_role = ArpgHeroData.Role.DAMAGE
	h.summary = "Buz ve gölge oklarıyla düşmanları Ayazlayıp donduran, Parçalanma zincirleriyle sürüyü eriten menzilli okçu."
	h.portrait_path = "res://assets/heroes/veyra_portrait.jpg"
	h.primary_color = Color(0.16, 0.2, 0.34)
	h.secondary_color = Color(0.35, 0.78, 0.96)
	h.accent_color = Color(0.42, 0.88, 1.0)
	h.max_health = 500
	h.health_regen = 2.5
	h.max_mana = 300.0
	h.mana_regen = 8.0
	h.move_speed = 5.6
	h.attack_damage = 36
	h.attack_speed = 1.45
	h.attack_range = 9.5
	h.armor = 10.0
	h.is_ranged = true
	h.projectile_color = Color(0.48, 0.9, 1.0)
	h.skills = [
		ArpgSkillData.create(
			"veyra_p", "Kara Kırağı", "P",
			"Pasif: Oklar ve yetenekler Ayaz (%15 yavaşlatma) biriktirir. 3 yük = 1.5 sn Donma. Donmuş hedef yetenekle vurulunca/ölünce Parçalanır (65 AoE).",
			0.0, 0.0, 0.0, 3.5, ArpgSkillData.TargetType.PASSIVE, Color(0.48, 0.9, 1.0)
		),
		ArpgSkillData.create(
			"veyra_q", "Delici Kırağı", "Q",
			"Önündeki tüm düşmanları delip geçen buz mızrağı: 80 hasar + 2 Ayaz yükü.",
			4.5, 45.0, 14.0, 1.2, ArpgSkillData.TargetType.DIRECTION, Color(0.45, 0.92, 1.0)
		),
		ArpgSkillData.create(
			"veyra_w", "Karanlık Tipi", "W",
			"Hedef 4.5m alana 3 sn buz oku yağmuru: her 0.5 sn'de 26 hasar ve Ayaz yükü.",
			9.0, 75.0, 13.0, 4.5, ArpgSkillData.TargetType.POINT_AOE, Color(0.32, 0.72, 1.0)
		),
		ArpgSkillData.create(
			"veyra_e", "Ayaz Sıçraması", "E",
			"Hedef yöne sıçrar; çıkış noktasında düşmanları iten ve donduran buz kapanı bırakır (55 hasar).",
			7.0, 55.0, 8.0, 3.6, ArpgSkillData.TargetType.DASH, Color(0.62, 0.95, 1.0)
		),
		ArpgSkillData.create(
			"veyra_r", "Güneş Söndüren", "R",
			"Koni şeklinde 7 kara-buz oku: 90 hasar + 2 Ayaz. Donmuş düşmanlara %50 ekstra infaz hasarı ve Parçalanma!",
			22.0, 115.0, 14.0, 5.5, ArpgSkillData.TargetType.DIRECTION, Color(0.55, 0.62, 1.0)
		),
	]
	return h


## 3. BÜYÜCÜ — Solarion "Kızıl Güneş"
static func create_solarion() -> ArpgHeroData:
	var h := ArpgHeroData.new()
	h.id = "solarion"
	h.stat_class = load("res://scripts/stats/data/classes/sorcerer.tres") as ClassData
	h.default_background = load("res://scripts/stats/data/backgrounds/kacak_cirak.tres") as BackgroundData
	h.skill_tree = load("res://scripts/skill_tree/data/solarion_tree.tres") as SkillTreeData
	h.display_name = "Solarion"
	h.title = "Kızıl Güneş"
	h.hero_class = ArpgHeroData.HeroClass.MAGE
	h.main_role = ArpgHeroData.Role.DAMAGE
	h.side_role = ArpgHeroData.Role.SUPPORT
	# Güneş Aurası (issue #87): yakındaki müttefikler ve kendisi daha çok vurur.
	h.aura_type = ArpgHeroData.AuraType.DAMAGE
	h.aura_power = 0.1
	h.aura_radius = 8.0
	h.summary = "Kavurucu güneş büyüleri, ışınlanma ve düşmanları merkeze çeken Kıyamet Güneşi ile yüksek alan hasarı."
	h.portrait_path = "res://assets/heroes/solarion_portrait.jpg"
	h.primary_color = Color(0.58, 0.14, 0.12)
	h.secondary_color = Color(1.0, 0.62, 0.16)
	h.accent_color = Color(1.0, 0.45, 0.12)
	h.max_health = 440
	h.health_regen = 2.0
	h.max_mana = 360.0
	h.mana_regen = 11.0
	h.move_speed = 5.2
	h.attack_damage = 30
	h.attack_speed = 1.25
	h.attack_range = 10.5
	h.armor = 6.0
	h.is_ranged = true
	h.projectile_color = Color(1.0, 0.55, 0.15)
	h.skills = [
		ArpgSkillData.create(
			"solarion_p", "Kavurucu Yankı", "P",
			"Pasif: Yetenekler 4 sn Yanma (14/sn) uygular. Her 3. yetenek %35 ekstra hasar ve daha geniş patlama kazanır!",
			0.0, 0.0, 0.0, 0.0, ArpgSkillData.TargetType.PASSIVE, Color(1.0, 0.6, 0.15)
		),
		ArpgSkillData.create(
			"solarion_q", "Alev Küresi", "Q",
			"İlk çarptığı yerde patlayan ateş topu: 2.8m alanda 85 hasar + Yanma.",
			3.8, 45.0, 15.0, 2.8, ArpgSkillData.TargetType.DIRECTION, Color(1.0, 0.42, 0.12)
		),
		ArpgSkillData.create(
			"solarion_w", "Güneş Patlaması", "W",
			"0.45 sn sonra hedef 4.2m alana güneş sütunu indirir: 120 hasar + 0.9 sn Sersemletme + Yanma.",
			7.5, 70.0, 14.0, 4.2, ArpgSkillData.TargetType.POINT_AOE, Color(1.0, 0.72, 0.18)
		),
		ArpgSkillData.create(
			"solarion_e", "Kor Sıçraması", "E",
			"Hedef noktaya anında ışınlanır; hem çıkış hem varış noktasında 3m ateş halkası patlatır (60 hasar).",
			8.5, 60.0, 9.5, 3.0, ArpgSkillData.TargetType.DASH, Color(1.0, 0.35, 0.25)
		),
		ArpgSkillData.create(
			"solarion_r", "Kıyamet Güneşi", "R",
			"4 sn boyunca hedef 6m alanda düşmanları merkeze çeken dev bir güneş çağırır (48/tık) ve 140 hasarlık süpernovayla biter!",
			26.0, 130.0, 13.0, 6.0, ArpgSkillData.TargetType.POINT_AOE, Color(1.0, 0.3, 0.08)
		),
	]
	return h


## 4. DÖVÜŞÇÜ — Korgath "Kül Kıran" (issue #110)
static func create_korgath() -> ArpgHeroData:
	var h := ArpgHeroData.new()
	h.id = "korgath"
	h.stat_class = load("res://scripts/stats/data/classes/fighter.tres") as ClassData
	h.default_background = load("res://scripts/stats/data/backgrounds/kiralik_kilic.tres") as BackgroundData
	h.skill_tree = load("res://scripts/skill_tree/data/korgath_tree.tres") as SkillTreeData
	h.display_name = "Korgath"
	h.title = "Kül Kıran"
	h.hero_class = ArpgHeroData.HeroClass.FIGHTER
	h.main_role = ArpgHeroData.Role.DAMAGE
	h.side_role = ArpgHeroData.Role.FRONTLINE
	h.summary = "Ağır güreş tutuşları, yere çakışları ve kombo patlatan ağır darbeleriyle düşman saflarını dağıtan Kara Ork dövüşçü."
	h.portrait_path = "res://assets/heroes/korgath_portrait.jpg"
	h.primary_color = Color(0.16, 0.16, 0.17)
	h.secondary_color = Color(0.42, 0.32, 0.22)
	h.accent_color = Color(0.92, 0.36, 0.16)
	h.max_health = 660
	h.health_regen = 3.8
	h.max_mana = 220.0
	h.mana_regen = 7.0
	h.move_speed = 5.3
	h.attack_damage = 44
	h.attack_speed = 1.30
	h.attack_range = 2.3
	h.armor = 13.0
	h.is_ranged = false
	h.projectile_color = Color(0.95, 0.48, 0.20)
	h.skills = [
		ArpgSkillData.create(
			"korgath_p", "Çukur Öfkesi", "P",
			"Pasif: Vuruşlar ve yetenekler Öfke biriktirir (en fazla 5). 5 yükte sonraki yetenek yükleri harcar: +%25 güç ve eksik canın %8'i kadar iyileşme.",
			0.0, 0.0, 0.0, 0.0, ArpgSkillData.TargetType.PASSIVE, Color(0.92, 0.36, 0.16)
		),
		ArpgSkillData.create(
			"korgath_q", "Kemik Çatlatan Kapan", "Q",
			"Önündeki konideki düşmanları önüne çeker ve yere çarpar: 85 hasar + 0.8 sn Sersemletme. Ağır darbe: kombo patlatır.",
			4.5, 35.0, 4.5, 3.5, ArpgSkillData.TargetType.DIRECTION, Color(0.95, 0.48, 0.20)
		),
		ArpgSkillData.create(
			"korgath_w", "Kül Narası", "W",
			"Çevresindeki düşmanlara 55 hasar ve 2.5 sn %30 yavaşlatma; kendine 4 sn 160 kalkan.",
			9.0, 45.0, 0.0, 4.5, ArpgSkillData.TargetType.SELF_INSTANT, Color(0.72, 0.62, 0.55)
		),
		ArpgSkillData.create(
			"korgath_e", "Güreşçi Atlayışı", "E",
			"Hedef noktaya atlayıp yere çakılır: 75 hasar, 1 sn Sersemletme ve merkeze kısa çekme. Ağır darbe: kombo patlatır.",
			7.0, 50.0, 8.0, 3.4, ArpgSkillData.TargetType.DASH, Color(0.92, 0.36, 0.16)
		),
		ArpgSkillData.create(
			"korgath_r", "Kül Kıran Çakışı", "R",
			"Hedef 5.5m alana dev çakış: 175 hasar + 1.8 sn Sersemletme ve 4 sn çatlak zemin (0.5 sn'de 28 hasar). Ağır darbe: kombo patlatır.",
			24.0, 100.0, 7.5, 5.5, ArpgSkillData.TargetType.POINT_AOE, Color(1.0, 0.42, 0.14)
		),
	]
	return h


## 5. DESTEK — Aelira "Zümrüt Şafak" (issue #111)
static func create_aelira() -> ArpgHeroData:
	var h := ArpgHeroData.new()
	h.id = "aelira"
	h.stat_class = load("res://scripts/stats/data/classes/support.tres") as ClassData
	h.default_background = load("res://scripts/stats/data/backgrounds/saha_hekimi.tres") as BackgroundData
	h.skill_tree = load("res://scripts/skill_tree/data/aelira_tree.tres") as SkillTreeData
	h.display_name = "Aelira"
	h.title = "Zümrüt Şafak"
	h.hero_class = ArpgHeroData.HeroClass.SUPPORT
	h.main_role = ArpgHeroData.Role.SUPPORT
	h.side_role = ArpgHeroData.Role.CONTROL
	# Yakındaki müttefikler ve kendisi saniyede canlarının %1,5'i kadar iyileşir.
	h.aura_type = ArpgHeroData.AuraType.REGEN
	h.aura_power = 0.015
	h.aura_radius = 8.5
	h.summary = "Şafak ışığıyla takım arkadaşlarını iyileştiren ve kalkanlayan, düşmanları işaretleyip yavaşlatan menzilli Elf destek."
	h.portrait_path = "res://assets/heroes/aelira_portrait.jpg"
	h.primary_color = Color(0.11, 0.20, 0.20)
	h.secondary_color = Color(0.76, 0.60, 0.34)
	h.accent_color = Color(0.32, 0.90, 0.64)
	h.max_health = 470
	h.health_regen = 3.0
	h.max_mana = 340.0
	h.mana_regen = 11.5
	h.move_speed = 5.3
	h.attack_damage = 28
	h.attack_speed = 1.30
	h.attack_range = 10.0
	h.armor = 8.0
	h.is_ranged = true
	h.projectile_color = Color(0.45, 0.96, 0.70)
	h.skills = [
		ArpgSkillData.create(
			"aelira_p", "Zümrüt Şafak Bağlantısı", "P",
			"Pasif: 8.5m içindeki müttefiklerin canı yenilenir. İyileştirme ya da kalkan verdikten sonraki normal saldırı 4 sn Av İşareti bırakır (+%15 parti hasarı).",
			0.0, 0.0, 0.0, 8.5, ArpgSkillData.TargetType.PASSIVE, Color(0.32, 0.90, 0.64)
		),
		ArpgSkillData.create(
			"aelira_q", "Şafak Işını", "Q",
			"Delici ışık hattı: müttefikleri 95 iyileştirir, düşmanlara 65 hasar ve 2.5 sn %30 yavaşlatma. Başka müttefike değmezse kendini 48 iyileştirir.",
			4.5, 40.0, 14.0, 1.6, ArpgSkillData.TargetType.DIRECTION, Color(0.45, 0.96, 0.70)
		),
		ArpgSkillData.create(
			"aelira_w", "Zümrüt Kalkan Çemberi", "W",
			"Hedef 4.5m alandaki müttefiklere 4 sn 180 kalkan; düşmanlara 35 hasar ve dışarı itme.",
			9.5, 60.0, 12.0, 4.5, ArpgSkillData.TargetType.POINT_AOE, Color(0.32, 0.90, 0.64)
		),
		ArpgSkillData.create(
			"aelira_e", "Işık Sarmaşığı", "E",
			"3.5 sn süren 4m alan: düşmanlara 0.5 sn'de 22 hasar, %40 yavaşlatma ve Av İşareti; müttefiklere her vuruşta 10 mana.",
			8.5, 55.0, 13.0, 4.0, ArpgSkillData.TargetType.POINT_AOE, Color(0.32, 0.90, 0.64)
		),
		ArpgSkillData.create(
			"aelira_r", "Hayat Sunağı", "R",
			"Hedef 6.5m alan: müttefiklere 150 kalkan, düşmanlara 85 hasar + 1.2 sn Sersemletme ve itme. Sonra 5 sn boyunca müttefikleri 0.5 sn'de 36 iyileştirir.",
			26.0, 120.0, 12.0, 6.5, ArpgSkillData.TargetType.POINT_AOE, Color(0.35, 0.95, 0.68)
		),
	]
	return h
