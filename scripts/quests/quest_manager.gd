class_name QuestManager
extends Node
## Bölüm I ("Güneşin Külleri") 6 bölgeli, genişletilmiş hikâye görev akışı,
## NPC diyalogları (Kaelen & Lyra), 4 Kadim Kitabe ve ara boss / son boss takibi.
##
## Aşamalar:
##   0 -> TALK_TO_KAELEN:   Küllenmiş Kamp'ta Yaşlı Gözcü Kaelen ile konuş
##   1 -> CLEAR_GRAVEYARD:  Lanetli Mezarlık'taki 10 yaratığı temizle -> Kül Köprüsü açılır
##   2 -> RESCUE_LYRA:      Yıkık Köy'deki 6 yağmacıyı temizle ve Yaralı İzci Lyra'yla konuş -> Katedral Geçidi açılır
##   3 -> DEFEAT_VAELOR:    Katedral Avlusu'ndaki Ara Boss Kara Şövalye Vaelor'u yen -> Galeri Kapısı açılır
##   4 -> BREAK_BLOOD_SEALS: Kan Mühürleri Galerisi'ndeki 3 Kan Mührünü söndür -> Kül Sunağı açılır
##   5 -> DEFEAT_MALAKOR:   Kül Sunağı'ndaki Ejder Boss Kül Lordu Malakor'u yok et -> Bölüm I Tamamlanır!

signal quest_updated(title: String, objective: String, progress_text: String, zone_hint: String)
signal dialogue_requested(speaker: String, speaker_title: String, text: String, accent: Color)
signal choice_dialogue_requested(speaker: String, speaker_title: String, text: String, accent: Color, choice_a_id: String, choice_a_label: String, choice_b_id: String, choice_b_label: String)
signal announcement_requested(title: String, subtitle: String, color: Color)
signal gate_unlock_requested(gate_id: String)
signal campaign_completed(total_kills: int, legendaries_found: int, elapsed_seconds: float, lore_found: int)

enum Stage {
	TALK_TO_KAELEN,
	CLEAR_GRAVEYARD,
	RESCUE_LYRA,
	DEFEAT_VAELOR,
	BREAK_BLOOD_SEALS,
	DEFEAT_MALAKOR,
	COMPLETED,
}

const GRAVEYARD_TARGET_KILLS: int = 10
const VILLAGE_TARGET_KILLS: int = 6
const SEALS_TARGET: int = 3
const TOTAL_LORE_STONES: int = 4

const LORE_ENTRIES: Dictionary = {
	"lore_camp": {
		"title": "Kitabe I — Yanan Gökyüzünün İlk Günü",
		"text": "\"Şiddetli Güneş göğü yardığında rüzgâr bile küle döndü. Üç gün içinde nehirler kurudu, katedral çanları kendiliğinden çaldı ve mezar taşları içeriden çatladı. Yaşayanlar güneye kaçtı; geriye yalnızca Gözcü Kaelen ve nöbet ateşi kaldı.\"",
	},
	"lore_bridge": {
		"title": "Kitabe II — Gözcülerin Son Savunması",
		"text": "\"Kül Köprüsü'nü iki gece boyunca tuttuk. Oklarımız tükendiğinde meşalelerle savaştık. Ama ölüler yorulmadı; her düşen kardeşimiz bir sonraki gece karşımıza kılıçla dikildi. Eğer bu yazıyı bulursan, İzci Lyra'yı köyde arama — köprüden öteye geç!\"",
	},
	"lore_vaelor": {
		"title": "Kitabe III — Vaelor'un İhaneti",
		"text": "\"Gümüş Muhafızların komutanı Şövalye Vaelor, katedral kapılarını kilitlemek yerine alevlerin fısıltısına kulak verdi. 'Eski güneş öldü' diyerek sancağı yaktı ve sürgüyü içeriden açtı. Kül Lordu ona ölümsüz bir zırh değil, sonsuz bir lanet bahşetti.\"",
	},
	"lore_malakor": {
		"title": "Kitabe IV — Malakor'un Uyanışı",
		"text": "\"Üç Kan Mührü, Kül Sunağı'ndaki eski ejderhayı uyutmak için değil, öfkesini beslemek için dikildi. Malakor yalnızca bir canavar değil; kuzeydeki Kül Dağı'nda uyanan kadim güneş tanrısının habercisidir. Onu deviren, daha büyük bir karanlığın kapısını aralar.\"",
	},
}

var stage: Stage = Stage.TALK_TO_KAELEN
var graveyard_kills: int = 0
var village_kills: int = 0
var lyra_rescued: bool = false
var vaelor_defeated: bool = false
var seals_broken: int = 0
var lore_found: int = 0
var total_kills: int = 0
var legendaries_found: int = 0
var elapsed_seconds: float = 0.0
var is_active: bool = false

var _discovered_lore: Dictionary = {}


func _process(delta: float) -> void:
	if is_active and stage != Stage.COMPLETED:
		elapsed_seconds += delta


func start_campaign() -> void:
	is_active = true
	stage = Stage.TALK_TO_KAELEN
	graveyard_kills = 0
	village_kills = 0
	lyra_rescued = false
	vaelor_defeated = false
	seals_broken = 0
	lore_found = 0
	total_kills = 0
	legendaries_found = 0
	elapsed_seconds = 0.0
	_discovered_lore.clear()
	_emit_current_quest()


## Hikâye girişi bitip oyuncu görevi kabul edince Bölüm I başlangıç görevini doğrudan başlatır.
func accept_opening_quest(player: Player) -> void:
	if stage != Stage.TALK_TO_KAELEN:
		return
	stage = Stage.CLEAR_GRAVEYARD
	if player != null and multiplayer.is_server():
		player.add_potion(1)
		VfxHelper.spawn_floating_text(player.get_parent(), player.global_position + Vector3.UP * 0.5, "+1 Kan İksiri — Görev Başladı!", Color(1.0, 0.82, 0.30), true)
	_emit_current_quest()
	announcement_requested.emit("GÖREV I: LANETLİ MEZARLIK", "Kuzeye ilerle ve 10 yaratığı temizle (Kaelen: +1 İksir)", Color(1.0, 0.72, 0.26))


func on_talked_to_kaelen(player: Player) -> void:
	match stage:
		Stage.TALK_TO_KAELEN:
			stage = Stage.CLEAR_GRAVEYARD
			if player != null and multiplayer.is_server():
				player.add_potion(1)
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Üç gün önce Şiddetli Güneş göğü yardı ve ölüler topraktan kalktı. Kuzeydeki Yıkık Köy'e gönderdiğimiz İzci Lyra'dan hâlâ haber yok! Önce Lanetli Mezarlık'ı temizleyip Kül Köprüsü Geçidi'ni aç. Yanına bir kan iksiri koydum — F tuşunu unutma.\"",
				Color(1.0, 0.78, 0.30)
			)
			_emit_current_quest()
		Stage.CLEAR_GRAVEYARD:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Lanetli Mezarlık hâlâ ölülerle kaynıyor (%d/%d). Kül Köprüsü açılana dek kılıcını indirme — yol üstündeki kadim kitabeleri de oku.\"" % [graveyard_kills, GRAVEYARD_TARGET_KILLS],
				Color(1.0, 0.78, 0.30)
			)
		Stage.RESCUE_LYRA:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Kül Köprüsü açıldı! Çabuk Yıkık Köy'e geç, etrafındaki yağmacıları dağıt ve İzci Lyra'yı kurtar.\"",
				Color(0.52, 0.94, 0.72)
			)
		Stage.DEFEAT_VAELOR:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Demek Vaelor gerçekten ihanet etti... Eski dostumuzu o karanlık zırhın içinden kurtarmanın tek yolu onu alt etmek.\"",
				Color(0.95, 0.34, 0.42)
			)
		Stage.BREAK_BLOOD_SEALS:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Kan Mühürleri Galerisi'ndeki 3 sunağı söndür (%d/%d). Mühürler kırıldığında Kül Lordu Malakor'un tapınağı açılacak.\"" % [seals_broken, SEALS_TARGET],
				Color(1.0, 0.55, 0.25)
			)
		Stage.DEFEAT_MALAKOR:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Kül Sunağı'nın kapısı aralandı! Ejderha Malakor'u devir ve bu lanete son ver.\"",
				Color(1.0, 0.32, 0.18)
			)
		Stage.COMPLETED:
			dialogue_requested.emit(
				"Yaşlı Gözcü Kaelen",
				"Son Nöbetçi",
				"\"Malakor düştü, Lyra sağ döndü! Şiddetli Güneş'in gölgesi ilk kez geri çekildi... Ama kuzeydeki Kül Dağı hâlâ için için yanıyor.\"",
				Color(0.45, 0.92, 0.65)
			)


func on_talked_to_lyra(player: Player) -> void:
	match stage:
		Stage.TALK_TO_KAELEN, Stage.CLEAR_GRAVEYARD:
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Kayıp Gözcü",
				"\"Buraya kadar nasıl ulaştın?! Çevredeki yağmacılar hâlâ saldırıyor, dikkat et!\"",
				Color(0.52, 0.94, 0.72)
			)
		Stage.RESCUE_LYRA:
			if village_kills < VILLAGE_TARGET_KILLS:
				dialogue_requested.emit(
					"Yaralı İzci Lyra",
					"Kayıp Gözcü",
					"\"Geldiğine şükürler olsun! Ama Yıkık Köy'deki yağmacılar hâlâ etrafımızı sarıyor (%d/%d). Onları temizle, sana katedraldeki ihaneti anlatıp geçit anahtarını vereceğim!\"" % [village_kills, VILLAGE_TARGET_KILLS],
					Color(0.52, 0.94, 0.72)
				)
			else:
				lyra_rescued = true
				stage = Stage.DEFEAT_VAELOR
				if player != null and multiplayer.is_server():
					player.add_rewards(100, 120)
					player.add_potion(2)
				gate_unlock_requested.emit("cathedral_gate")
				_emit_current_quest()
				announcement_requested.emit("KATEDRAL GEÇİDİ AÇILDI!", "Yeni Görev: Hain Şövalye Vaelor (+100 Altın, +2 İksir)", Color(0.95, 0.38, 0.44))
				dialogue_requested.emit(
					"Yaralı İzci Lyra",
					"Kayıp Gözcü",
					"\"Hayatımı kurtardın! Katedral düşerken komutanımız Şövalye Vaelor, Malakor'un vaadine kanıp kapıları içeriden açtı. Şimdi Kara Şövalye olarak Katedral Avlusu'nu tutuyor. İşte katedral anahtarı ve iki iksir — Vaelor'u devir!\"",
					Color(0.52, 0.94, 0.72)
				)
		Stage.DEFEAT_VAELOR:
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Kayıp Gözcü",
				"\"Katedral Avlusu'nda Kara Şövalye Vaelor seni bekliyor. Ağır karanlık darbelerinden kaçınmayı unutma!\"",
				Color(0.95, 0.42, 0.48)
			)
		Stage.BREAK_BLOOD_SEALS:
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Kayıp Gözcü",
				"\"Vaelor düştü! Şimdi Kan Mühürleri Galerisi'ndeki 3 sunağı söndür (%d/%d). Ben yaralarımı sarıp Kaelen'e haber götüreceğim.\"" % [seals_broken, SEALS_TARGET],
				Color(1.0, 0.62, 0.28)
			)
		Stage.DEFEAT_MALAKOR:
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Kayıp Gözcü",
				"\"Kül Sunağı açıldı! Malakor'un alevi tüm vadiyi yakmadan onu durdur!\"",
				Color(1.0, 0.34, 0.18)
			)
		Stage.COMPLETED:
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Kayıp Gözcü",
				"\"Kül Lordu'nu devirdin! Kaelen haklıymış — Şiddetli Güneş'e karşı hâlâ bir umut var.\"",
				Color(0.45, 0.92, 0.65)
			)


func on_lore_read(lore_id: String, player: Player) -> void:
	if not LORE_ENTRIES.has(lore_id):
		return
	var entry: Dictionary = LORE_ENTRIES[lore_id] as Dictionary
	var is_new: bool = not _discovered_lore.has(lore_id)
	if is_new:
		_discovered_lore[lore_id] = true
		lore_found = _discovered_lore.size()
		if player != null and multiplayer.is_server():
			player.add_rewards(20, 25)
		announcement_requested.emit("KADİM KİTABE KEŞFEDİLDİ (%d/%d)" % [lore_found, TOTAL_LORE_STONES], String(entry["title"]), Color(1.0, 0.86, 0.42))
		_emit_current_quest()

	dialogue_requested.emit(
		String(entry["title"]),
		"Kadim Kitabe (%d/%d)" % [lore_found, TOTAL_LORE_STONES],
		String(entry["text"]),
		Color(1.0, 0.86, 0.46)
	)


## Oyuncu Kaelen ile konuşmadan doğrudan kuzeye (Mezarlığa) yürürse görev otomatik başlar.
func on_entered_graveyard() -> void:
	if stage == Stage.TALK_TO_KAELEN:
		stage = Stage.CLEAR_GRAVEYARD
		_emit_current_quest()
		announcement_requested.emit("LANETLİ MEZARLIK", "Görev I: Kül Köprüsü Geçidi'ni Aç", Color(1.0, 0.62, 0.24))


func on_enemy_killed(zone_tag: String, is_boss: bool, player: Player, is_miniboss: bool = false) -> void:
	total_kills += 1

	# Son Boss: Kül Lordu Malakor
	if is_boss and stage != Stage.COMPLETED:
		stage = Stage.COMPLETED
		if player != null and multiplayer.is_server():
			player.add_rewards(350, 400)
		_emit_current_quest()
		announcement_requested.emit("KÜL LORDU MALAKOR YENİLDİ!", "Bölüm I Tamamlandı", Color(1.0, 0.80, 0.26))
		campaign_completed.emit(total_kills, legendaries_found, elapsed_seconds, lore_found)
		return

	# Ara Boss: Kara Şövalye Vaelor
	if is_miniboss and not vaelor_defeated:
		vaelor_defeated = true
		if stage != Stage.COMPLETED:
			stage = Stage.BREAK_BLOOD_SEALS
		if player != null and multiplayer.is_server():
			player.add_rewards(150, 180)
		gate_unlock_requested.emit("nave_gate")
		_emit_current_quest()
		announcement_requested.emit("KARA ŞÖVALYE VAELOR YENİLDİ!", "Kan Mühürleri Galerisi Açıldı (+150 Altın)", Color(1.0, 0.66, 0.26))
		choice_dialogue_requested.emit(
			"Kara Şövalye Vaelor",
			"Kırılan Zırhın Ardındaki Sır",
			"\"Dur... Kaelen sana gerçeği söylemedi! Katedral kapılarını ben açmadım — Şiddetli Güneş bir tanrı değil, Kaelen'in tarikatının yüzyıl önce ışık çalmak için canlı canlı zincirlediği bir mahkûm! Şimdi zinciri koptu... Son alevimle ne yapacaksın?\"",
			Color(0.96, 0.36, 0.44),
			"vaelor_spare",
			"Ruhunu Arındır (+Gümüş Tılsım & Kalkan)",
			"vaelor_absorb",
			"Karanlık Alevini Çek (+12 Kalıcı Hasar)"
		)
		return

	# Bölge 2: Lanetli Mezarlık
	if zone_tag == "graveyard" and (stage == Stage.TALK_TO_KAELEN or stage == Stage.CLEAR_GRAVEYARD):
		stage = Stage.CLEAR_GRAVEYARD
		graveyard_kills = mini(graveyard_kills + 1, GRAVEYARD_TARGET_KILLS)
		_emit_current_quest()
		if graveyard_kills >= GRAVEYARD_TARGET_KILLS:
			stage = Stage.RESCUE_LYRA
			if player != null and multiplayer.is_server():
				player.add_rewards(75, 110)
			gate_unlock_requested.emit("bridge_gate")
			_emit_current_quest()
			announcement_requested.emit("KÜL KÖPRÜSÜ AÇILDI!", "Yeni Görev: Kayıp İzci Lyra (+75 Altın)", Color(1.0, 0.74, 0.28))
			dialogue_requested.emit(
				"Yaralı İzci Lyra",
				"Uzak Çığlık — Yıkık Köy",
				"\"Yardım edin! Kül Köprüsü'nün ötesindeki Yıkık Köy'de kıstırıldım! Yaratıklar etrafımı sardı — lütfen çabuk gel!\"",
				Color(0.52, 0.94, 0.72)
			)
		return

	# Bölge 3: Yıkık Köy (Lyra'yı kurtarma)
	if zone_tag == "village":
		var was_cleared: bool = village_kills >= VILLAGE_TARGET_KILLS
		village_kills = mini(village_kills + 1, VILLAGE_TARGET_KILLS)
		if stage == Stage.RESCUE_LYRA:
			_emit_current_quest()
			if not was_cleared and village_kills >= VILLAGE_TARGET_KILLS:
				announcement_requested.emit("YIKIK KÖY TEMİZLENDİ!", "Yaralı İzci Lyra ile Konuş [!]", Color(0.50, 0.95, 0.70))
				dialogue_requested.emit(
					"Yaralı İzci Lyra",
					"Yıkık Köy Ateşi",
					"\"Köydeki yağmacıları dağıttın! Çabuk ateşin yanına gel — katedraldeki ihaneti anlatıp geçit anahtarını vereceğim!\"",
					Color(0.52, 0.94, 0.72)
				)


func on_blood_seal_broken(player: Player) -> void:
	if stage == Stage.COMPLETED:
		return
	seals_broken = mini(seals_broken + 1, SEALS_TARGET)
	if player != null and multiplayer.is_server():
		player.add_rewards(50, 75)
	_emit_current_quest()

	if seals_broken >= SEALS_TARGET and stage != Stage.DEFEAT_MALAKOR:
		stage = Stage.DEFEAT_MALAKOR
		gate_unlock_requested.emit("sanctum_gate")
		_emit_current_quest()
		announcement_requested.emit("KÜL SUNAĞI MÜHRÜ KIRILDI!", "Kül Lordu Malakor Seni Bekliyor", Color(1.0, 0.30, 0.16))
		dialogue_requested.emit(
			"Kül Lordu Malakor",
			"Güneşin Kıyameti",
			"\"Önce hain şövalyemi, şimdi kan sunaklarımı yıktın ölümlü... Gel öyleyse! Kül Sunağı'nda Güneş'in ateşinde eriyip git!\"",
			Color(1.0, 0.32, 0.14)
		)


func on_legendary_found() -> void:
	legendaries_found += 1


func _emit_current_quest() -> void:
	var lore_suffix: String = " | Kitabe %d/%d" % [lore_found, TOTAL_LORE_STONES]
	match stage:
		Stage.TALK_TO_KAELEN:
			quest_updated.emit(
				"GÖREV I: LANETLİ MEZARLIK",
				"Küllenmiş Kamp'ta Yaşlı Gözcü Kaelen ile konuş veya kuzeye ilerle.",
				"Kaelen'e tıkla [!]",
				"Küllenmiş Kamp" + lore_suffix
			)
		Stage.CLEAR_GRAVEYARD:
			quest_updated.emit(
				"GÖREV I: LANETLİ MEZARLIK",
				"Mezarlıktaki ölüleri temizle ve Kül Köprüsü Geçidi'ni aç.",
				"Temizlenen: %d / %d" % [graveyard_kills, GRAVEYARD_TARGET_KILLS],
				"Lanetli Mezarlık ↑" + lore_suffix
			)
		Stage.RESCUE_LYRA:
			if village_kills < VILLAGE_TARGET_KILLS:
				quest_updated.emit(
					"GÖREV II: KAYIP İZCİ LYRA",
					"Yıkık Köy'deki yağmacıları temizle ve İzci Lyra'yı kurtar.",
					"Yağmacı: %d / %d" % [village_kills, VILLAGE_TARGET_KILLS],
					"Yıkık Köy ↑" + lore_suffix
				)
			else:
				quest_updated.emit(
					"GÖREV II: KAYIP İZCİ LYRA",
					"Köy güvenli! Yaralı İzci Lyra ile konuş ve katedral anahtarını al.",
					"Lyra ile konuş [!]",
					"Yıkık Köy" + lore_suffix
				)
		Stage.DEFEAT_VAELOR:
			quest_updated.emit(
				"GÖREV III: HAİN ŞÖVALYE",
				"Katedral Avlusu'nda Ara Boss Kara Şövalye Vaelor'u yen.",
				"Ara Boss: Kara Şövalye Vaelor",
				"Katedral Avlusu ↑" + lore_suffix
			)
		Stage.BREAK_BLOOD_SEALS:
			quest_updated.emit(
				"GÖREV IV: ÜÇ KAN MÜHRÜ",
				"Kan Mühürleri Galerisi'ndeki 3 sunağa tıkla ve tapınağı aç.",
				"Mühür: %d / %d" % [seals_broken, SEALS_TARGET],
				"Kan Mühürleri Galerisi ↑" + lore_suffix
			)
		Stage.DEFEAT_MALAKOR:
			quest_updated.emit(
				"GÖREV V: KÜL LORDU MALAKOR",
				"Kül Sunağı'na gir ve Ejderha Boss Malakor'u yok et!",
				"Boss: Kül Lordu Malakor",
				"Kül Sunağı ↑" + lore_suffix
			)
		Stage.COMPLETED:
			quest_updated.emit(
				"BÖLÜM I TAMAMLANDI",
				"Kül Lordu Malakor yenildi ve Kül Sunağı kurtarıldı!",
				"Öldürme: %d | Efsanevi: %d" % [total_kills, legendaries_found],
				"Zafer!" + lore_suffix
			)
