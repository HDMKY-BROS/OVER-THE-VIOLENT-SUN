class_name QuestManagerAct3
extends QuestManager
## Bölüm III ("Kül Dağı'nın Zirvesi — S-Kıvrımlı Volkanik Uçurum & Final Seçimi"):
##   0 -> CROSS_EAST_BRIDGE: Güney-Batı Kampı'ndan DOĞUYA Lav Köprüsü'nü aş ve Doğu Kalesi'ndeki Alev Başkomutanı Ignis'i yen!
##   1 -> REACH_ECLIPSE_PEAK: Ignis yenilince Batı Geçidi açılır -> BATIYA geçip Tutulma Zirvesi'nde Kâhin Morwen & Tutulma Aynası Seçimini yap!
##   2 -> DEFEAT_SOLARIUS:    Seçimin gücüyle Kuzey-Doğu Krater Tahtı açılır -> Güneş Tanrısı Solarius'u devir!
##   3 -> COMPLETED:          Üçleme Finali (Seçimlerine göre dinamik son)!

enum Act3Stage {
	CROSS_EAST_BRIDGE,
	REACH_ECLIPSE_PEAK,
	DEFEAT_SOLARIUS,
	COMPLETED,
}

const ACT3_LORE_ENTRIES: Dictionary = {
	"lore3_base": {
		"title": "Kül Kitabesi I — Çalınan Işık",
		"text": "\"Vaelor doğru söylüyordu... Yüzyıl önce krallığın başrahipleri Güneş'in ilk ruhu Solarius'u bu volkanik kratere zincirleyip gücünü çaldı. Solarius delirdi ve gökyüzünü yakarak intikam almaya başladı. Şimdi onu durdurmak da affetmek de senin elinde.\"",
	},
	"lore3_chasm": {
		"title": "Kül Kitabesi II — Lav Köprülerinin Muhafızı",
		"text": "\"Kül Dağı'na düz bir yol yoktur. Obsidyen adalar kaynayan magma nehirleriyle ayrılmıştır. Doğu kalesinde Alev Başkomutanı Ignis, batıdaki Tutulma Zirvesi'ne giden köprünün kilidini tutar.\"",
	},
	"lore3_ignis": {
		"title": "Kül Kitabesi III — Tutulma Aynası",
		"text": "\"Batı zirvesindeki Tutulma Aynası, Solarius'un ölümsüz kalkanını besler. Ama ayna kırıldığında gökyüzünün alevi ya bir ölümlünün bedenine akmalı ya da sonsuza dek serbest bırakılmalıdır.\"",
	},
	"lore3_solarius": {
		"title": "Kül Kitabesi IV — Son Kehanet",
		"text": "\"Solarius devrildiğinde krallığın kaderi o gün verdiğin kararlarla yazılacak: Vaelor'un affı, Sisköy'ün gerçeği ve Tutulma Aynası'nın seçimi yeni çağın adını belirleyecek.\"",
	},
}

var act3_stage: Act3Stage = Act3Stage.CROSS_EAST_BRIDGE
var ignis_defeated: bool = false
var mirror_choice_made: bool = false


func start_campaign() -> void:
	is_active = true
	stage = Stage.TALK_TO_KAELEN
	act3_stage = Act3Stage.CROSS_EAST_BRIDGE
	ignis_defeated = false
	mirror_choice_made = false
	lore_found = 0
	total_kills = 0
	legendaries_found = 0
	elapsed_seconds = 0.0
	_discovered_lore.clear()
	_emit_current_quest()


func accept_opening_quest(player: Player) -> void:
	if player != null and multiplayer.is_server():
		player.add_potion(1)
		VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.5, "+1 Kan İksiri — Doğu Lav Köprüsü'ne!", Color(1.0, 0.68, 0.22), true)
	_emit_current_quest()
	announcement_requested.emit("GÖREV I: DOĞU LAV KÖPRÜSÜ →", "Doğuya ilerle ve Obsidyen Kale'de Ignis'i yen!", Color(1.0, 0.56, 0.16))


func on_talked_to_peak_lyra(_player: Player) -> void:
	dialogue_requested.emit(
		"İzci Lyra",
		"Zirve Öncüsü",
		"\"Önümüzde kaynayan lav nehirleri var! Önce → DOĞUYA Lav Köprüsü'nden geçip Doğu Kalesi'ndeki Başkomutan Ignis'i düşür. Sonra ← BATIDAKİ Tutulma Zirvesi'ne dönüp Morwen ile buluşacağız!\"",
		Color(1.0, 0.72, 0.30)
	)


func on_talked_to_korvus(_player: Player) -> void:
	dialogue_requested.emit(
		"Demirci Korvus",
		"Kül Ocağı Ustası",
		"\"Kül Dağı'nın ateşi çelik dövmek için eşsizdir! Altınını harca — kılıcını bileyle, zırhını pekiştir ya da gizemli ganimetten şansını dene!\"",
		Color(1.0, 0.60, 0.22)
	)


func on_eclipse_mirror_reached() -> void:
	if mirror_choice_made:
		return
	choice_dialogue_requested.emit(
		"Kâhin Morwen",
		"Tutulma Aynası — Son Karar",
		"\"Gerçeği artık biliyorsun: Solarius yüz yıl önce zincirlenen İlk Güneş'in acı çeken ruhu! Aynayı kırmak onun kalkanını düşürecek ama bir karar vermelisin: Tutulma Kıvılcımını kendi içine çekip YENİ GÜNEŞİN VARİSİ mi olacaksın, yoksa Aynayı parçalayıp gökyüzüne ÖZGÜR ŞAFAK mı getireceksin?\"",
		Color(0.86, 0.64, 1.0),
		"solar_heir",
		"Kıvılcımı Taşı (+25 Hasar — Güneşin Varisi)",
		"dawn_bringer",
		"Aynayı Parçala (+280 Can / +6 Zırh — Özgür Şafak)"
	)


func on_mirror_choice_resolved(choice_id: String, player: Player) -> void:
	if mirror_choice_made:
		return
	mirror_choice_made = true
	act3_stage = Act3Stage.DEFEAT_SOLARIUS
	if choice_id == "solar_heir":
		CampaignState.story_flags["solar_heir"] = true
		if player != null and multiplayer.is_server():
			player.weapon_upgrade_level += 4
			player._recalculate_stats(false)
			player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
			player.add_rewards(180, 220)
		announcement_requested.emit("YENİ GÜNEŞİN VARİSİ! (+24 HASAR)", "Krater Tahtı Açıldı — Solarius'la Yüzleş!", Color(1.0, 0.68, 0.14))
	else:
		CampaignState.story_flags["dawn_bringer"] = true
		if player != null and multiplayer.is_server():
			player.armor_upgrade_level += 4
			player._recalculate_stats(false)
			player.upgrades_changed.emit(player.weapon_upgrade_level, player.armor_upgrade_level)
			player.health.apply_shield(340, 45.0)
			player.add_rewards(180, 220)
		announcement_requested.emit("ÖZGÜR ŞAFAK KUTSAMASI! (+180 CAN / +340 KALKAN)", "Krater Tahtı Açıldı — Solarius'u Özgür Bırak!", Color(0.55, 0.94, 1.0))

	gate_unlock_requested.emit("throne_gate")
	_emit_current_quest()
	dialogue_requested.emit(
		"Güneş Tanrısı Solarius",
		"Krater Tahtı'ndan Kükreme",
		"\"AYNAM KIRILDI! Ölümlü... Zincirlerimin hesabını vermeye mi geldin, yoksa tahtımı almaya mı? → DOĞUDAKİ Krater Köprüsü'nden geç ve kaderini gör!\"",
		Color(1.0, 0.74, 0.18)
	)


func on_lore_read(lore_id: String, player: Player) -> void:
	if not ACT3_LORE_ENTRIES.has(lore_id):
		return
	var entry: Dictionary = ACT3_LORE_ENTRIES[lore_id] as Dictionary
	var is_new: bool = not _discovered_lore.has(lore_id)
	if is_new:
		_discovered_lore[lore_id] = true
		lore_found = _discovered_lore.size()
		if player != null and multiplayer.is_server():
			player.add_rewards(35, 45)
		announcement_requested.emit("KÜL KİTABESİ (%d/%d)" % [lore_found, TOTAL_LORE_STONES], String(entry["title"]), Color(1.0, 0.78, 0.28))
		_emit_current_quest()

	dialogue_requested.emit(
		String(entry["title"]),
		"Kül Kitabesi (%d/%d)" % [lore_found, TOTAL_LORE_STONES],
		String(entry["text"]),
		Color(1.0, 0.78, 0.30)
	)


func on_enemy_killed(_zone_tag: String, is_boss: bool, player: Player, is_miniboss: bool = false) -> void:
	total_kills += 1

	if is_boss and act3_stage != Act3Stage.COMPLETED:
		act3_stage = Act3Stage.COMPLETED
		stage = Stage.COMPLETED
		if player != null and multiplayer.is_server():
			player.add_rewards(600, 750)
		_emit_current_quest()
		announcement_requested.emit("GÜNEŞ TANRISI SOLARIUS DEVİRİLDİ!", "SEFER TAMAMLANDI — YENİ ÇAĞ BAŞLADI!", Color(1.0, 0.84, 0.24))
		campaign_completed.emit(total_kills, legendaries_found, elapsed_seconds, lore_found)
		return

	if is_miniboss and not ignis_defeated:
		ignis_defeated = true
		if act3_stage != Act3Stage.COMPLETED:
			act3_stage = Act3Stage.REACH_ECLIPSE_PEAK
		if player != null and multiplayer.is_server():
			player.add_rewards(240, 300)
		gate_unlock_requested.emit("switchback_gate")
		_emit_current_quest()
		announcement_requested.emit("IGNIS YENİLDİ — BATI GEÇİDİ AÇILDI! ←", "Üst Lav Köprüsü'nden Batı Tutulma Zirvesi'ne Geç!", Color(1.0, 0.62, 0.16))
		dialogue_requested.emit(
			"Alev Başkomutanı Ignis",
			"Son Nefesi",
			"\"Kılıcım söndü... ← Batı köprüsünden geç yabancı. Tutulma Aynası karşısında kimin gerçek canavar olduğunu kendi gözlerinle göreceksin...\"",
			Color(1.0, 0.48, 0.16)
		)


func _emit_current_quest() -> void:
	var lore_suffix: String = " | Kitabe %d/%d" % [lore_found, TOTAL_LORE_STONES]
	match act3_stage:
		Act3Stage.CROSS_EAST_BRIDGE:
			quest_updated.emit(
				"BÖLÜM III — GÖREV I: DOĞU LAV KÖPRÜSÜ",
				"→ Doğuya Lav Köprüsü'nden geç, Doğu Kalesi'nde Ara Boss Ignis'i yen!",
				"Ara Boss: Alev Başkomutanı Ignis →",
				"Doğu Kalesi →" + lore_suffix
			)
		Act3Stage.REACH_ECLIPSE_PEAK:
			quest_updated.emit(
				"GÖREV II: BATI TUTULMA ZİRVESİ ←",
				"← Üst köprüden Batı Zirvesi'ne geç, Kâhin Morwen ve Tutulma Aynası'yla yüzleş!",
				"← Batı Tutulma Aynası",
				"Batı Zirvesi ←" + lore_suffix
			)
		Act3Stage.DEFEAT_SOLARIUS:
			quest_updated.emit(
				"FİNAL: GÜNEŞ TANRISI SOLARIUS →",
				"→ Kuzey-Doğu Krater Köprüsü'nden geç ve Solarius'u devir!",
				"Son Boss: Güneş Tanrısı Solarius",
				"Volkanik Krater Tahtı →" + lore_suffix
			)
		Act3Stage.COMPLETED:
			quest_updated.emit(
				"SEFER TAMAMLANDI!",
				"Güneş Tanrısı Solarius yenildi ve yeni çağ başladı!",
				"Öldürme: %d | Efsanevi: %d" % [total_kills, legendaries_found],
				"Efsanevi Zafer!" + lore_suffix
			)
