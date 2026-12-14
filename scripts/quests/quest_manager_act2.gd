class_name QuestManagerAct2
extends QuestManager
## Bölüm II ("Gizemli Sisköy & Üç Kollu Karanlık Orman") — Düz çizgi olmayan,
## merkez köy (Sisköy) etrafında Batı / Doğu / Kuzey keşifli ve ihanet ters-köşeli hikâye!
##
## Aşamalar (act2_stage):
##   0 -> ARRIVE_VILLAGE:  Sisköy meydanında Muhtar Oren ve Kâhin Morwen ile konuş
##   1 -> EXPLORE_WINGS:   Özgür sırayla Batı (Örümcek Değirmeni -> Batı Ay Totemi) ve
##                         Doğu (Cadı Bataklığı -> Vespera İhanet Seçimi!) kollarını çöz
##   2 -> CONFRONT_OREN:   (Yalnızca Vespera'ya inandıysan!) Sisköy'e dön ve Hain Muhtar Oren'i devir!
##   3 -> DEFEAT_SYLVAROK: Kuzey Kadim Sunak Kapısı açılır -> Orman Efendisi Sylvarok'u arındır!
##   4 -> COMPLETED:       Bölüm II Tamamlandı!

enum Act2Stage {
	ARRIVE_VILLAGE,
	EXPLORE_WINGS,
	CONFRONT_OREN,
	DEFEAT_SYLVAROK,
	COMPLETED,
}

const ACT2_LORE_ENTRIES: Dictionary = {
	"lore2_border": {
		"title": "Orman Kitabesi I — Haritadan Silinen Köy",
		"text": "\"Kırk yıl önce Sisköy bir gecede tüm haritalardan silindi. Girenler ya hiç dönmedi ya da yaşlanmayan bir muhtarın fısıltılarından bahsetti. Köy meydanından üç kadim patika ayrılır: Batı'da yıkık değirmen, Doğu'da cadı bataklığı, Kuzey'de boynuzlu sunak.\"",
	},
	"lore2_woods": {
		"title": "Kayıp Defter — Oren'in Kurban Listesi!",
		"text": "\"Yıkık değirmenin altında Muhtar Oren'in mühürlü defterini buldun! Sayfalarda son kırk yılda 'sisin aldığı' genç köylülerin isimleri ve tek bir cümle yazılı: 'Her dolunayda bir can, Muhtar Oren'e bir bahar daha.' Demek köyü kurban eden Cadı Vespera değil, Muhtar Oren'miş!\"",
	},
	"lore2_village": {
		"title": "Orman Kitabesi III — Sisköy Yemini",
		"text": "\"'Batı ve Doğu Ay Totemleri yandığında Kuzey Sunağı açılır.' Oren bu yemini bozup totemleri bilerek söndürttü; böylece kimse orman ruhuyla yüzleşip onun kanlı antlaşmasını bozamayacaktı.\"",
	},
	"lore2_sylvarok": {
		"title": "Orman Kitabesi IV — Sylvarok'un Öfkesi",
		"text": "\"Büyük Geyik Sylvarok bir zamanlar bu ormanı korurdu. Ancak Malakor'un ölüm çığlığı ve Oren'in kanlı kurbanları onu deliye çevirdi. Onu arındıran, bulutların ardındaki Kül Dağı geçidini açacaktır.\"",
	},
}

var act2_stage: Act2Stage = Act2Stage.ARRIVE_VILLAGE
var talked_oren: bool = false
var talked_morwen: bool = false
var talked_torin: bool = false
var west_totem_lit: bool = false
var east_resolved: bool = false
var sided_with_vespera: bool = false
var vespera_defeated: bool = false
var oren_betrayal_triggered: bool = false
var oren_defeated: bool = false
var found_oren_ledger: bool = false


func start_campaign() -> void:
	is_active = true
	stage = Stage.TALK_TO_KAELEN
	act2_stage = Act2Stage.ARRIVE_VILLAGE
	talked_oren = false
	talked_morwen = false
	talked_torin = false
	west_totem_lit = false
	east_resolved = false
	sided_with_vespera = false
	vespera_defeated = false
	oren_betrayal_triggered = false
	oren_defeated = false
	found_oren_ledger = false
	lore_found = 0
	total_kills = 0
	legendaries_found = 0
	elapsed_seconds = 0.0
	_discovered_lore.clear()
	_emit_current_quest()


func accept_opening_quest(player: Player) -> void:
	if act2_stage != Act2Stage.ARRIVE_VILLAGE:
		return
	if player != null and multiplayer.is_server():
		player.add_potion(1)
		VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.5, "+1 Kan İksiri — Sisköy'e Gir!", Color(0.45, 0.96, 0.74), true)
	_emit_current_quest()
	announcement_requested.emit("GİZEMLİ KÖY: SİSKÖY", "Meydanda Muhtar Oren ve Kâhin Morwen ile Konuş", Color(0.45, 0.96, 0.74))


func on_talked_to_border_lyra(_player: Player) -> void:
	dialogue_requested.emit(
		"İzci Lyra",
		"Orman Rehberi",
		"\"Sisköy hemen önümüzde! Köy meydanından Batı'ya (Örümcek Değirmeni) ve Doğu'ya (Cadı Bataklığı) istediğin sırayla gidebilirsin. Ama bu köyde herkes çok tedirgin... gözünü dört aç!\"",
		Color(0.45, 0.94, 0.72)
	)


func on_talked_to_oren(player: Player) -> void:
	if oren_betrayal_triggered:
		return
	var first: bool = not talked_oren
	talked_oren = true
	if first and player != null and multiplayer.is_server():
		player.add_potion(1)
		player.add_rewards(60, 75)
	if act2_stage == Act2Stage.ARRIVE_VILLAGE:
		act2_stage = Act2Stage.EXPLORE_WINGS
		announcement_requested.emit("GÖREV: İKİ ORMAN KOLU", "← Batı Değirmeni ve → Doğu Bataklığını İstediğin Sırayla Keşfet!", Color(0.55, 0.96, 0.80))

	if act2_stage == Act2Stage.COMPLETED:
		dialogue_requested.emit(
			"Yaşlı Muhtar Oren",
			"Sisköy Muhtarı",
			"\"Sis çekildi... Ama gözlerindeki o bakış hoşuma gitmiyor yabancı. Yine de köy adına teşekkürler.\"",
			Color(0.95, 0.82, 0.45)
		)
		return

	dialogue_requested.emit(
		"Yaşlı Muhtar Oren",
		"Sisköy Muhtarı",
		"\"Hoş geldin kurtarıcı! Sisköy lanetli: Doğu bataklığındaki Sis Cadısı Vespera köylülerimizi kaçırıp totemleri söndürdü! ← Batıdaki Örümcek Değirmeni'ndeki Ay Totemini yak ve → Doğuda Vespera'yı sustur ki Kuzey Sunağı açılsın! (+1 İksir)\"",
		Color(1.0, 0.82, 0.42)
	)
	_emit_current_quest()


func on_talked_to_morwen(player: Player) -> void:
	var first: bool = not talked_morwen
	talked_morwen = true
	if first and player != null and multiplayer.is_server():
		player.add_rewards(80, 100)
		var talisman: LootItem = LootItem.roll_item(3, LootItem.Rarity.RARE)
		talisman.slot = LootItem.SlotType.RELIC
		talisman.item_name = "Morwen'in Ay Işığı Tılsımı"
		talisman.bonus_damage = maxi(talisman.bonus_damage, 14)
		talisman.bonus_health = maxi(talisman.bonus_health, 110)
		if not player.pickup_equipment(talisman):
			player.add_to_backpack(talisman)
	if act2_stage == Act2Stage.ARRIVE_VILLAGE:
		act2_stage = Act2Stage.EXPLORE_WINGS

	if act2_stage == Act2Stage.CONFRONT_OREN:
		dialogue_requested.emit(
			"Kâhin Morwen",
			"Sisköy Bilgesi",
			"\"Biliyordum! Oren kırk yıldır gençliğini masumların kanıyla satın alıyormuş! Çabuk meydandaki Hain Oren'i devir!\"",
			Color(0.84, 0.56, 1.0)
		)
	elif act2_stage == Act2Stage.COMPLETED:
		dialogue_requested.emit(
			"Kâhin Morwen",
			"Sisköy Bilgesi",
			"\"Ormanın ruhu huzur buldu. Kuzeydeki ateş geçidinden Kül Dağı'na geç — seni karakolda bekleyeceğim.\"",
			Color(0.76, 0.62, 1.0)
		)
	else:
		dialogue_requested.emit(
			"Kâhin Morwen",
			"Sisköy Bilgesi",
			"\"Dinle yabancı... Oren'in her sözüne kanma. Eski çırağım Vespera zalim biri değildi. ← Batı Değirmeni'nde bir iz ara, sonra → Doğu Bataklığı'nda Vespera'yı dinle. Sana Ay Işığı Tılsımımı verdim — gerçeği kendin seç!\"",
			Color(0.78, 0.56, 1.0)
		)
	_emit_current_quest()


func on_talked_to_torin(player: Player) -> void:
	var first: bool = not talked_torin
	talked_torin = true
	if first and player != null and multiplayer.is_server():
		player.add_rewards(70, 60)
		var blade: LootItem = LootItem.roll_item(3, LootItem.Rarity.RARE)
		blade.slot = LootItem.SlotType.WEAPON
		blade.item_name = "Torin'in Sisköy Çeliği"
		blade.bonus_damage = maxi(blade.bonus_damage, 18)
		if not player.pickup_equipment(blade):
			player.add_to_backpack(blade)
		dialogue_requested.emit(
			"Demirci Torin",
			"Sisköy Demircisi",
			"\"Sisköy çeliği sisin yaratıklarını keser! Al şu silahı — ayrıca altınını ocağımda harcayıp kılıcını bileyleyebilirsin.\"",
			Color(1.0, 0.62, 0.32)
		)
	else:
		dialogue_requested.emit(
			"Demirci Torin",
			"Sisköy Demircisi",
			"\"Batı değirmeni örümcek kaynıyor, doğu bataklığıysa tuhaf mor ışıklarla parlıyor. Kılıcını bileylemeden çıkma!\"",
			Color(1.0, 0.62, 0.32)
		)


func on_vespera_encountered() -> void:
	var ledger_note: String = " Batı Değirmeni'nde bulduğun mühürlü kurban defteri bunu doğruluyor!" if found_oren_ledger else ""
	choice_dialogue_requested.emit(
		"Sis Cadısı Vespera",
		"Sisköy'ün Gerçek Sırrı",
		"\"DUR YABANCI! Muhtar Oren seni beni öldürmen için gönderdi değil mi? Yalan söyledi! Kayıp köylüleri ben kaçırmadım — Oren ölümsüz kalmak için her dolunayda bir genci ormana kurban ediyor!%s Kime inanacaksın?\"" % ledger_note,
		Color(0.82, 0.44, 1.0),
		"side_vespera",
		"Vespera'ya İnan & Hain Oren'i İfşa Et!",
		"fight_vespera",
		"Cadıya Güvenme — Vespera'ya Saldır!"
	)


func on_vespera_choice_sided(player: Player) -> void:
	sided_with_vespera = true
	east_resolved = true
	oren_betrayal_triggered = true
	CampaignState.story_flags["sided_vespera"] = true
	if player != null and multiplayer.is_server():
		player.add_rewards(140, 180)
		var gift: LootItem = LootItem.roll_item(3, LootItem.Rarity.LEGENDARY)
		gift.slot = LootItem.SlotType.RELIC
		gift.item_name = "Vespera'nın Lanet Kırıcı Tılsımı"
		gift.bonus_damage = maxi(gift.bonus_damage, 18)
		gift.bonus_health = maxi(gift.bonus_health, 150)
		if not player.pickup_equipment(gift):
			player.add_to_backpack(gift)
	act2_stage = Act2Stage.CONFRONT_OREN
	announcement_requested.emit("HAİN MUHTAR OREN İFŞA OLDU!", "Sisköy Meydanına Dön ve Oren ile Yüzleş!", Color(1.0, 0.32, 0.36))
	dialogue_requested.emit(
		"Sis Cadısı Vespera",
		"Yeni Müttefik",
		"\"Doğru olanı seçtin! Doğu Ay Totemini yaktım ve sana Lanet Kırıcı Tılsımımı verdim. Şimdi Sisköy Meydanı'na dön — Oren sırrının açığa çıktığını anladı, gerçek yüzüyle orada bekliyor!\"",
		Color(0.76, 0.48, 1.0)
	)
	_emit_current_quest()


func on_vespera_choice_fight() -> void:
	sided_with_vespera = false
	CampaignState.story_flags["killed_vespera"] = true
	announcement_requested.emit("ARA BOSS: SİS CADISI VESPERA", "Doğu Bataklığı'nda Cadı ile Savaş!", Color(0.80, 0.34, 1.0))


func on_west_totem_lit(player: Player) -> void:
	if west_totem_lit:
		return
	west_totem_lit = true
	if player != null and multiplayer.is_server():
		player.add_rewards(85, 110)
	if act2_stage == Act2Stage.ARRIVE_VILLAGE:
		act2_stage = Act2Stage.EXPLORE_WINGS
	announcement_requested.emit("BATI AY TOTEMİ YANDI!", "Örümcek Değirmeni Arındırıldı (+85 Altın)", Color(0.42, 0.96, 1.0))
	_check_north_gate_unlock()


func on_lore_read(lore_id: String, player: Player) -> void:
	if not ACT2_LORE_ENTRIES.has(lore_id):
		return
	if lore_id == "lore2_woods":
		found_oren_ledger = true
	var entry: Dictionary = ACT2_LORE_ENTRIES[lore_id] as Dictionary
	var is_new: bool = not _discovered_lore.has(lore_id)
	if is_new:
		_discovered_lore[lore_id] = true
		lore_found = _discovered_lore.size()
		if player != null and multiplayer.is_server():
			player.add_rewards(25, 35)
		announcement_requested.emit("ORMAN KİTABESİ (%d/%d)" % [lore_found, TOTAL_LORE_STONES], String(entry["title"]), Color(0.55, 0.96, 0.78))
		_emit_current_quest()

	dialogue_requested.emit(
		String(entry["title"]),
		"Orman Kitabesi (%d/%d)" % [lore_found, TOTAL_LORE_STONES],
		String(entry["text"]),
		Color(0.55, 0.96, 0.78)
	)


func on_enemy_killed(zone_tag: String, is_boss: bool, player: Player, is_miniboss: bool = false) -> void:
	total_kills += 1

	# Son Boss: Orman Efendisi Sylvarok
	if is_boss and act2_stage != Act2Stage.COMPLETED:
		act2_stage = Act2Stage.COMPLETED
		stage = Stage.COMPLETED
		if player != null and multiplayer.is_server():
			player.add_rewards(450, 500)
		_emit_current_quest()
		announcement_requested.emit("ORMAN EFENDİSİ SYLVAROK ARINDIRILDI!", "Bölüm II Tamamlandı — Sisköy Kurtuldu!", Color(0.45, 0.98, 0.74))
		campaign_completed.emit(total_kills, legendaries_found, elapsed_seconds, lore_found)
		return

	# Hain Muhtar Oren yenildi (Vespera yolu!)
	if is_miniboss and zone_tag == "oren_boss" and not oren_defeated:
		oren_defeated = true
		if player != null and multiplayer.is_server():
			player.add_rewards(210, 260)
		announcement_requested.emit("HAİN MUHTAR OREN YENİLDİ!", "Sisköy'ün Kanlı Antlaşması Bozuldu (+210 Altın)", Color(0.48, 0.98, 0.74))
		dialogue_requested.emit(
			"Hain Muhtar Oren",
			"Son Nefesi",
			"\"Hayır... Kırk yıllık gençliğim... Sisköy bensiz yaşayamaz! Sylvarok hepinizi parçalayacak...\"",
			Color(1.0, 0.36, 0.36)
		)
		_check_north_gate_unlock()
		return

	# Sis Cadısı Vespera yenildi (Savaş yolu!)
	if is_miniboss and zone_tag == "vespera" and not vespera_defeated:
		vespera_defeated = true
		east_resolved = true
		if player != null and multiplayer.is_server():
			player.add_rewards(180, 220)
		announcement_requested.emit("SİS CADISI VESPERA YENİLDİ!", "Doğu Ay Totemi Yandı (+180 Altın)", Color(0.76, 0.48, 1.0))
		dialogue_requested.emit(
			"Sis Cadısı Vespera",
			"Son Fısıltısı",
			"\"Yanlış kişiye inandın yabancı... Oren'in defterini bulduğunda ne yaptığını anlayacaksın...\"",
			Color(0.80, 0.48, 1.0)
		)
		_check_north_gate_unlock()


func _check_north_gate_unlock() -> void:
	if act2_stage == Act2Stage.COMPLETED or act2_stage == Act2Stage.DEFEAT_SYLVAROK:
		return
	var betrayal_done: bool = (not oren_betrayal_triggered) or oren_defeated
	if west_totem_lit and east_resolved and betrayal_done:
		act2_stage = Act2Stage.DEFEAT_SYLVAROK
		gate_unlock_requested.emit("altar_gate")
		announcement_requested.emit("KUZEY SUNAK KAPISI AÇILDI!", "Sisköy'ün Kuzeyinden Boynuzlu Sunak'a Gir!", Color(0.35, 0.98, 0.78))
		dialogue_requested.emit(
			"Orman Efendisi Sylvarok",
			"Kuzey Sunağı'ndan Kükreme",
			"\"İKİ AY TOTEMİ YANDI! Sisköy'ün lanetli çocukları kuzey kapısını açtı... Gel ölümlü! Boynuzlu Sunak'ta ormanın gazabıyla yüzleş!\"",
			Color(0.35, 0.96, 0.72)
		)
	elif oren_defeated and not west_totem_lit:
		act2_stage = Act2Stage.EXPLORE_WINGS
	_emit_current_quest()


func _emit_current_quest() -> void:
	var lore_suffix: String = " | Kitabe %d/%d" % [lore_found, TOTAL_LORE_STONES]
	match act2_stage:
		Act2Stage.ARRIVE_VILLAGE:
			quest_updated.emit(
				"BÖLÜM II: GİZEMLİ SİSKÖY",
				"Sisköy meydanına gir, Muhtar Oren ve Kâhin Morwen ile konuş.",
				"Köy Meydanı ↑",
				"Sisköy Girişi" + lore_suffix
			)
		Act2Stage.EXPLORE_WINGS:
			var w_tag: String = "✓" if west_totem_lit else "○"
			var e_tag: String = "✓" if east_resolved else "○"
			quest_updated.emit(
				"GÖREV: İKİ ORMAN KOLU (SERBEST KEŞİF)",
				"← Batı Değirmeni Totemini yak (%s) ve → Doğu Bataklığı'nda Vespera'yı bul (%s)." % [w_tag, e_tag],
				"← Batı: %s  |  → Doğu: %s" % [w_tag, e_tag],
				"Gizemli Sisköy (Merkez Hub)" + lore_suffix
			)
		Act2Stage.CONFRONT_OREN:
			quest_updated.emit(
				"TERS KÖŞE: HAİN MUHTAR OREN!",
				"Sisköy Meydanı'na dön ve gerçek yüzünü gösteren Muhtar Oren'i devir!",
				"Boss: Hain Muhtar Oren (Merkez)",
				"Sisköy Meydanı" + lore_suffix
			)
		Act2Stage.DEFEAT_SYLVAROK:
			quest_updated.emit(
				"FİNAL: ORMAN EFENDİSİ SYLVAROK",
				"Sisköy'ün ↑ Kuzeyindeki Boynuzlu Sunak'a gir ve Sylvarok'u arındır!",
				"Boss: Orman Efendisi Sylvarok",
				"Kuzey Boynuzlu Sunak ↑" + lore_suffix
			)
		Act2Stage.COMPLETED:
			quest_updated.emit(
				"BÖLÜM II TAMAMLANDI",
				"Sylvarok arındırıldı ve Gizemli Sisköy kurtuldu!",
				"Öldürme: %d | Efsanevi: %d" % [total_kills, legendaries_found],
				"Zafer!" + lore_suffix
			)
