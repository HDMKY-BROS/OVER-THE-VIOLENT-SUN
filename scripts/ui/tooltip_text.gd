class_name TooltipText
extends RefCounted
## Feat, ağaç, stat, yetenek ve seviye atlama açıklamalarının tek yeri (issue #145).
## V, T ve C ekranları, alt HUD ipuçları (TipButton, TipLabel) ve LevelUpCard kullanır.
##
## Sayılar metne yazılmaz: feat ve ağaç .tres dosyalarından, kitlerin NUMBERS tablolarından ve oyunun
## kendi hesaplarından (Player.compute_stats, SkillTreeState, StatRules) gelir. "Şimdi → sonra"
## karşılaştırması StatBlock.create_copy ile alınan bir kopyada denenir, asıl yapıya dokunulmaz.
##
## Metin yazarken: {damage} gibi süslü adlar get_skill_values'tan gelir. <AC> gibi terimler TERMS'ten
## gelir ve bir açıklamada ilk geçtiği yerde açıklanır. Eksik kalıp var mı: scripts/tools/check_tooltips.gd
##
## Ağ notu: sadece gösterim, her bilgisayarda yerelde çalışır ve hiçbir şey değiştirmez.

const Effect = SkillModifier.Effect
const Behavior = FeatData.Behavior

## Bundan fazla ana satır soluk bölüme iner.
const MAX_MAIN_LINES: int = 4
const COLOR_MAIN: String = "8fe39a"
const COLOR_MORE: String = "8d8f99"
const COLOR_BAD: String = "ff806b"
const COLOR_WARNING: String = "ffb84d"
const COLOR_HEADER: String = "d9c79e"
const COLOR_TITLE: String = "ff9e2e"
const TIP_WIDTH: float = 400.0
## Seviye kartında adı yazılan düğüm sayısı. Kart alt panele kadar uzamasın.
const MAX_OPENED_NODES: int = 4

## Terim -> [görünen yazı, ilk geçtiği yerdeki açıklama].
const TERMS: Dictionary[String, Array] = {
	"AC": ["AC", "zırh, düşman seni daha çok ıskalar"],
	"BAB": ["BAB", "temel saldırı gücü, seviyeyle artar"],
	"isabet": ["isabet", "normal saldırın ıskalayabilir, isabet arttıkça daha az ıskalar"],
	"Fort": ["Fort", "bünye zarı, zehir gibi etkilere dayanma"],
	"Ref": ["Ref", "alan saldırısından kaçınma zarı"],
	"Will": ["Will", "irade zarı, akıl etkilerine dayanma"],
	"Ayaz": ["Ayaz", "her yük düşmanı yavaşlatır, 3 yükte donar"],
	"aura": ["aura", "yakınındaki müttefiklere kendiliğinden işleyen etki"],
	"Av İşareti": ["Av İşareti", "işaretli düşmana bütün parti daha çok vurur"],
}

## Ağaç etkileri. is_hero: yeteneğe değil kahramana işler. up / down: değer artınca ve azalınca kullanılan kalıp, %s yerine sayı gelir.
## Yeni Effect eklenince buraya da eklenmeli, yoksa check_tooltips.gd hata verir.
const EFFECTS: Dictionary[Effect, Dictionary] = {
	Effect.DAMAGE: {"label": "Yetenek gücü"},
	Effect.COOLDOWN: {"label": "Bekleme", "up": "%s uzar", "down": "%s kısalır"},
	Effect.MANA_COST: {"label": "Mana bedeli", "up": "%s artar", "down": "%s azalır"},
	Effect.RADIUS: {"label": "Alan"},
	Effect.RANGE: {"label": "Menzil"},
	Effect.DURATION: {"label": "Süre"},
	Effect.FREEZE_DURATION: {"label": "Donma süresi"},
	Effect.STUN_DURATION: {"label": "Sersemletme süresi"},
	Effect.BURN_DAMAGE: {"label": "Yanma hasarı"},
	Effect.FROZEN_DAMAGE: {"label": "Donmuş hedefe hasar"},
	Effect.SHIELD: {"label": "Kalkan"},
	Effect.HEAL: {"label": "İyileştirme"},
	Effect.KNOCKBACK: {"label": "Geri itme"},
	Effect.PULL: {"label": "Çekme gücü"},
	Effect.BOUNCES: {"label": "Vurduktan sonra sektiği hedef", "is_count": true},
	Effect.CHILL_STACKS: {"label": "Ayaz yükü", "is_count": true},
	Effect.PROJECTILES: {"label": "Ok sayısı", "is_count": true},
	Effect.ATTACK_DAMAGE: {"label": "Normal saldırı hasarı", "is_hero": true},
	Effect.ATTACK_SPEED: {"label": "Saldırı hızı", "is_hero": true},
	Effect.MOVE_SPEED: {"label": "Yürüme hızı", "is_hero": true},
	Effect.MANA_REGEN: {"label": "Mana yenilenmesi", "is_hero": true},
	Effect.MAX_MANA: {"label": "En yüksek mana", "is_hero": true},
	Effect.HEALTH: {"label": "Can", "is_count": true, "is_hero": true},
	Effect.ARMOR_CLASS: {"label": "<AC>", "is_count": true, "is_hero": true},
	Effect.ATTACK_BONUS: {"label": "<isabet>", "is_count": true, "is_hero": true},
	Effect.MARK: {"label": "İşaretli düşmana parti hasarı", "is_hero": true},
	Effect.EVADE_COOLDOWN: {"label": "Kaçınma taklasının beklemesi", "up": "%s uzar", "down": "%s kısalır", "is_hero": true},
	Effect.LOW_HEALTH_SHIELD: {"label": "Kalkan", "up": "azami canının %s kadarı", "down": "azami canının %s kadarı azalır", "is_hero": true},
	Effect.LOW_HEALTH_REGEN: {"label": "İyileşme", "up": "saniyede azami canının %s kadarı", "down": "saniyede azami canının %s kadarı azalır", "is_hero": true},
}

## Ağaçla değişen yetenek değerleri, kısa karşılaştırmadaki sırayla: ad -> [etiket, birim].
const VALUE_LABELS: Dictionary[StringName, Array] = {
	&"damage": ["hasar", ""],
	&"hit_total": ["toplam hasar", ""],
	&"end_damage": ["ikinci hasar", ""],
	&"zone_total": ["zemin hasarı", ""],
	&"frozen_damage": ["donmuşa hasar", ""],
	&"heal": ["iyileştirme", ""],
	&"heal_total": ["toplam iyileştirme", ""],
	&"self_heal": ["kendini iyileştirme", ""],
	&"shield": ["kalkan", ""],
	&"shield_seconds": ["kalkan süresi", " sn"],
	&"burn_total": ["yanma", ""],
	&"arrows": ["ok", ""],
	&"bounces": ["sekme", " hedef"],
	&"chill": ["Ayaz yükü", ""],
	&"stun": ["sersemletme", " sn"],
	&"freeze": ["donma", " sn"],
	&"chill_freeze": ["donma", " sn"],
	&"zone_seconds": ["süre", " sn"],
	&"radius": ["alan", " m"],
	&"width": ["en", " m"],
	&"range": ["menzil", " m"],
	&"push": ["itme", " m"],
	&"pull_part": ["çekilen yol", "%"],
	&"pull_speed": ["çekme", " m/sn"],
	&"cooldown": ["bekleme", " sn"],
	&"mana_cost": ["mana", ""],
}

## Süre / aralık bölümündeki küçük ondalık hataları için pay (ör. 2,9999 vuruş = 3).
const EPSILON: float = 0.001
const REF_LINE: String = "Düşman kaçınma zarını tutturursa yarım hasar alır (Ref)"
const COMBO_LINE: String = "Ağır darbe: donmuş düşmanı parçalar, yanan düşmanı patlatır, yanındakiler de hasar alır"
const SHATTER_LINE: String = "Donmuş düşmana değerse onu parçalar, yanındakiler de hasar alır"
const ARMOR_LINE: String = "Düşmanın zırhı bu hasarı azaltır"
const NO_ARMOR_LINE: String = "Düşmanın zırhını yok sayar"
const MARK_LINE: String = "Bundan sonraki normal saldırın <Av İşareti> bırakır"
const BURN_LINE: String = "Yanma: {burn_seconds} sn boyunca toplam {burn_total} hasar (saniyede {burn_rate})"
const ECHO_LINE: String = "Her {echo_casts}. yeteneğin daha güçlüdür: hasar +{echo_power}, alan +{echo_radius}"
const RAGE_LINE: String = "Öfken doluyken ({rage_max} yük) bu yetenek +{rage_power} güçlü olur"

## Aktif yeteneklerin metni. main: önemli satırlar, more: soluk ayrıntılar.
## fixed: kitte ağacın büyütmediği sayılar. labels: kısa karşılaştırmada VALUE_LABELS yerine geçer.
const SKILLS: Dictionary[String, Dictionary] = {
	"barok_q": {
		"summary": "Kalkanınla önündeki düşmanlara vurur, onları iter ve sersemletirsin.",
		"main": ["Hasar: {damage}", "Sersemletme: {stun} sn", "Erişim: önündeki {radius} m"],
		"more": ["Geri itme: yaklaşık {push} m", COMBO_LINE, ARMOR_LINE],
		"labels": {&"radius": "erişim"},
	},
	"barok_w": {
		"summary": "Kendine hasar emen bir kalkan açar, yakındaki düşmanları yavaşlatır ve üstüne çekersin.",
		"main": ["Kalkan: {shield} hasar emer, {shield_seconds} sn sürer", "Hasar: {radius} m içindeki düşmanlara {damage}",
			"Meydan okuma: vurduğun düşmanlar {taunt} sn sana saldırır"],
		"more": ["Yavaşlatma: {slow}, {slow_seconds} sn", "Meydan okuma boss'lara ve bazı özel düşmanlara işlemez", ARMOR_LINE],
	},
	"barok_e": {
		"summary": "Hedefe doğru atılır, yolundakilere vurur ve vardığın yerde şok dalgası patlatırsın.",
		"main": ["Yoldaki hasar: {damage}", "Varıştaki hasar: {radius} m içinde {end_damage}", "Varışta sersemletme: {stun} sn", "Hücum mesafesi: {range} m"],
		"more": ["Yolda vurulan düşman varış hasarını almaz, ama sersemler", "Yoldakileri yavaşlatma: {slow}, {slow_seconds} sn",
			"Varıştaki şok dalgası donmuş düşmanı parçalar, yanan düşmanı patlatır, yanındakiler de hasar alır", ARMOR_LINE],
		"labels": {&"damage": "yoldaki hasar", &"end_damage": "varıştaki hasar", &"radius": "şok alanı", &"range": "mesafe"},
	},
	"barok_r": {
		"summary": "Kalkanını yere çakarsın: çevren sersemler, sen kalkan alırsın ve içinde durdukça iyileştiğin bir alan kalır.",
		"main": ["Hasar: {radius} m içinde {damage}", "Sersemletme: {stun} sn", "Kalkan: {shield} hasar emer, {shield_seconds} sn sürer",
			"İyileşme: {zone_seconds} sn boyunca toplam {heal_total} can (saniyede {heal_rate})"],
		"more": ["Alan sadece seni iyileştirir, müttefikleri değil", COMBO_LINE, NO_ARMOR_LINE],
		"fixed": [&"shield_seconds"],
		"labels": {&"zone_seconds": "alanın süresi"},
	},
	"veyra_q": {
		"summary": "Önündeki bütün düşmanları delip geçen bir buz mızrağı atarsın.",
		"main": ["Hasar: {damage}", "<Ayaz>: {chill} yük", "Sekme: {bounces} hedef", "Donmuş düşmana hasar: {frozen_damage}"],
		"more": ["Menzil: {range} m", "Yükler dolunca donma: {chill_freeze} sn", SHATTER_LINE, NO_ARMOR_LINE],
		"fixed": [&"width"],
	},
	"veyra_w": {
		"summary": "Seçtiğin yere buz oku yağdırırsın. İçinde kalan düşmanlar yavaşlar ve donar.",
		"main": ["Hasar: {zone_seconds} sn boyunca en fazla {hits} vuruş, toplam {hit_total} (vuruş başına {damage})",
			"<Ayaz>: vuruş başına {chill} yük", "Alan: {radius} m", REF_LINE],
		"more": ["Donmuş düşmana vuruş: {frozen_damage}", "Yükler dolunca donma: {chill_freeze} sn", "Menzil: {range} m", SHATTER_LINE, NO_ARMOR_LINE],
	},
	"veyra_e": {
		"summary": "Hedefe doğru sıçrar, kalktığın yere düşmanları iten ve donduran bir buz kapanı bırakırsın.",
		"main": ["Hasar: {damage}", "Donma: {freeze} sn", "Kapan alanı: {radius} m", "Sıçrama mesafesi: {range} m"],
		"more": ["Geri itme: yaklaşık {push} m", "Zaten donmuş düşmanı parçalamaz", NO_ARMOR_LINE],
		"labels": {&"range": "mesafe"},
	},
	"veyra_r": {
		"summary": "Yelpaze gibi açılan kara buz okları atarsın. Oklar düşmanları delip geçer.",
		"main": ["{arrows} ok, her biri {damage} hasar", "Donmuş düşmana ok başına hasar: {frozen_damage}", "<Ayaz>: ok başına {chill} yük", "Menzil: {range} m"],
		"more": ["Yakındaki düşmana birden çok ok değebilir", "Yükler dolunca donma: {chill_freeze} sn", SHATTER_LINE, NO_ARMOR_LINE],
		"fixed": [&"width"],
	},
	"solarion_q": {
		"summary": "İlk çarptığı yerde patlayan ve düşmanları yakan bir ateş topu atarsın.",
		"main": ["Patlama hasarı: {damage}", BURN_LINE, "Patlama alanı: {radius} m", "Menzil: {range} m"],
		"more": [ECHO_LINE, NO_ARMOR_LINE],
		"fixed": [&"width"],
	},
	"solarion_w": {
		"summary": "Seçtiğin yere kısa bir gecikmeyle güneş sütunu indirirsin. Düşmanlar sersemler ve yanar.",
		"main": ["Hasar: {damage}", "Sersemletme: {stun} sn", BURN_LINE, REF_LINE],
		"more": ["Alan: {radius} m, menzil: {range} m", "Sütun yaklaşık yarım saniye sonra iner", ECHO_LINE, NO_ARMOR_LINE],
	},
	"solarion_e": {
		"summary": "Seçtiğin yere ışınlanırsın. Hem kalktığın hem vardığın yerde bir ateş halkası patlar.",
		"main": ["Halka başına hasar: {damage}", BURN_LINE, "Halka alanı: {radius} m", "Işınlanma mesafesi: {range} m"],
		"more": ["İki halkanın da içinde kalan düşman iki kez hasar alır", ECHO_LINE, NO_ARMOR_LINE],
		"labels": {&"range": "mesafe"},
	},
	"solarion_r": {
		"summary": "Düşmanları merkeze çeken dev bir güneş çağırırsın. Süre bitince patlar.",
		"main": ["Hasar: {zone_seconds} sn boyunca en fazla {hits} vuruş, toplam {hit_total} (vuruş başına {damage})",
			"Son patlama: {end_damage} hasar ve {stun} sn sersemletme", BURN_LINE, REF_LINE],
		"more": ["Alan: {radius} m, menzil: {range} m", "Çekme: saniyede {pull_speed} m", ECHO_LINE, NO_ARMOR_LINE],
		"labels": {&"end_damage": "son patlama"},
	},
	"korgath_q": {
		"summary": "Önündeki düşmanları kendine çekip yere çarparsın.",
		"main": ["Hasar: {damage}", "Sersemletme: {stun} sn", "Erişim: önündeki {radius} m"],
		"more": ["Çekme: düşman önüne gelen yolun {pull_part} kadarını alır", COMBO_LINE, RAGE_LINE, ARMOR_LINE],
		"labels": {&"radius": "erişim"},
	},
	"korgath_w": {
		"summary": "Bağırarak çevrendeki düşmanlara hasar verir ve onları yavaşlatır, kendine kalkan açarsın.",
		"main": ["Kalkan: {shield} hasar emer, {shield_seconds} sn sürer", "Hasar: {radius} m içindeki düşmanlara {damage}", "Yavaşlatma: {slow}, {slow_seconds} sn"],
		"more": [RAGE_LINE, ARMOR_LINE],
	},
	"korgath_e": {
		"summary": "Seçtiğin yere atlayıp yere çakılırsın. Çevredeki düşmanlar sana doğru çekilir ve sersemler.",
		"main": ["Hasar: {damage}", "Sersemletme: {stun} sn", "Alan: {radius} m", "Atlama mesafesi: {range} m"],
		"more": ["Çekme: düşman sana gelen yolun {pull_part} kadarını alır", COMBO_LINE, RAGE_LINE, ARMOR_LINE],
		"labels": {&"range": "mesafe"},
	},
	"korgath_r": {
		"summary": "Seçtiğin yere dev bir darbe indirirsin. Yer çatlar ve üstünde duranlara hasar vermeye devam eder.",
		"main": ["Çakış hasarı: {damage}", "Sersemletme: {stun} sn",
			"Çatlak zemin: {zone_seconds} sn boyunca en fazla {hits} vuruş, toplam {zone_total} hasar (vuruş başına {zone_damage})", "Alan: {radius} m"],
		"more": ["Çatlak zeminde: düşman kaçınma zarını tutturursa yarım hasar alır (Ref)", "Menzil: {range} m", COMBO_LINE, RAGE_LINE, ARMOR_LINE],
		"labels": {&"damage": "çakış hasarı", &"zone_seconds": "zemin süresi"},
	},
	"aelira_q": {
		"summary": "Bir ışık hattı çizersin: üstündeki müttefikler iyileşir, düşmanlar hasar alır ve yavaşlar.",
		"main": ["Müttefiği iyileştirme: {heal}", "Hasar: {damage}", "Işın hiçbir müttefike değmezse kendini iyileştirme: {self_heal}",
			"Yavaşlatma: {slow}, {slow_seconds} sn"],
		"more": ["Menzil: {range} m, ışının eni: her yana {width} m", MARK_LINE, NO_ARMOR_LINE],
	},
	"aelira_w": {
		"summary": "Seçtiğin yerdeki müttefiklere kalkan verir, düşmanları dışarı itersin.",
		"main": ["Kalkan: {shield} hasar emer, {shield_seconds} sn sürer", "Hasar: {damage}", "Alan: {radius} m"],
		"more": ["Geri itme: yaklaşık {push} m", "Menzil: {range} m", "Alanın içindeysen sen de kalkan alırsın", MARK_LINE, NO_ARMOR_LINE],
	},
	"aelira_e": {
		"summary": "Seçtiğin yerde sarmaşık büyütürsün: içindeki düşmanlar yavaşlar ve işaretlenir, müttefikler mana kazanır.",
		"main": ["Hasar: {zone_seconds} sn boyunca en fazla {hits} vuruş, toplam {hit_total} (vuruş başına {damage})", "Yavaşlatma: {slow}",
			"<Av İşareti>: parti hasarı +{mark}", "Müttefiklere vuruş başına {mana} mana"],
		"more": [REF_LINE, "Alan: {radius} m, menzil: {range} m", NO_ARMOR_LINE],
	},
	"aelira_r": {
		"summary": "Bir sunak çağırırsın: müttefikler kalkan alır, düşmanlar itilir ve sersemler, içinde duran müttefikler iyileşir.",
		"main": ["İyileştirme: {zone_seconds} sn boyunca toplam {heal_total} can (saniyede {heal_rate})", "Kalkan: {shield} hasar emer, {shield_seconds} sn sürer",
			"Hasar: {damage}", "Sersemletme: {stun} sn"],
		"more": ["Alan: {radius} m, menzil: {range} m", "Geri itme: yaklaşık {push} m", MARK_LINE, NO_ARMOR_LINE],
		"fixed": [&"shield_seconds"],
		"labels": {&"zone_seconds": "sunağın süresi"},
	},
}


## Pasif yeteneklerin (P) metni. Sayılar _get_passive_values'tan gelir.
const PASSIVES: Dictionary[String, Dictionary] = {
	"barok_p": {
		"summary": "Arada bir normal saldırın yere yarık açar ve çevredeki düşmanlara da vurur.",
		"main": ["Her {hits}. vuruşta: {radius} m içindeki düşmanlara {damage} hasar"],
		"more": ["Bu hasar seviyeyle ve yetenek gücüyle büyümez", COMBO_LINE, ARMOR_LINE],
	},
	"veyra_p": {
		"summary": "Normal saldırıların düşmanı üşütür.",
		"main": ["<Ayaz>: vuruş başına {chill} yük", "Yükler dolunca donma: {freeze} sn"],
		"more": [],
	},
	"solarion_p": {
		"summary": "Yetenek kullandıkça güç toplar, arada bir çok daha güçlüsünü atarsın.",
		"main": ["Her {echo_casts}. yeteneğin: hasar +{echo_power}, alan +{echo_radius}"],
		"more": [],
	},
	"korgath_p": {
		"summary": "Savaştıkça öfken dolar. Öfke dolunca sıradaki yeteneğin güçlenir ve seni iyileştirir.",
		"main": ["Her vuruşun ve her yeteneğin 1 Öfke verir, en fazla {rage_max}", "Öfke doluyken yeteneğin +{rage_power} güçlü olur",
			"Aynı anda eksik canının {rage_heal} kadarı geri gelir"],
		"more": ["Güçlenen yetenek bütün Öfkeyi harcar"],
	},
	"aelira_p": {
		"summary": "Birini iyileştirince ya da kalkan verince sıradaki normal saldırın düşmanı işaretler.",
		"main": ["<Av İşareti>: parti hasarı +{mark}, {mark_seconds} sn sürer"],
		"more": [],
	},
}

## Karakter ekranındaki statlar, StatRules.Stat sırasıyla.
const STAT_SUMMARIES: PackedStringArray = [
	"Kas gücü. Yakın dövüşte daha sert vurur, daha az ıskalarsın.",
	"Çeviklik. Daha hızlı saldırır, daha zor vurulursun. Menzilli kahraman daha sert ve isabetli atar.",
	"Dayanıklılık. Daha çok canın olur.",
	"Zeka. Beceri puanı verir.",
	"Sezgi. Manan daha hızlı dolar.",
	"Karizma. Auran güçlenir, müttefikini daha hızlı kaldırırsın.",
]


# --- Feat'ler ---

## Feat'in açıklaması. Anahtarlar: summary, main, more, warning, requirements, unlocks (to_bbcode okur).
static func describe_feat(player: Player, feat: FeatData) -> Dictionary:
	var now: StatBlock = player.stat_block.create_copy()
	var next: StatBlock = now.create_copy()
	# Alınmış feat zaten sayıların içinde: karşılaştırma yapılmaz.
	if not now.has_feat(feat.id) or feat.is_repeatable:
		next.feats.append(feat.id)
	var main: PackedStringArray = []
	var more: PackedStringArray = []
	var warning: String = ""

	if feat.attack_damage != 0.0:
		main.append("Normal saldırı hasarı %s" % _signed_percent(feat.attack_damage) + _stat_change(player, &"damage", now, next))
	if feat.attack_speed != 0.0:
		main.append("Saldırı hızı %s" % _signed_percent(feat.attack_speed) + _stat_change(player, &"attack_speed", now, next))
	if feat.health != 0:
		main.append("Can %s" % _signed_number(feat.health) + _stat_change(player, &"max_health", now, next))
	if feat.armor_class != 0:
		main.append("<AC> %s" % _signed_number(feat.armor_class) + _change(str(now.get_armor_class()), str(next.get_armor_class())))
	if feat.attack_bonus != 0:
		main.append("<isabet> %s" % _signed_number(feat.attack_bonus) + _change(
			_signed_number(now.get_attack_bonus(now.is_ranged)), _signed_number(next.get_attack_bonus(next.is_ranged))))
		main.append(_hit_chance_text(feat.attack_bonus))
	main.append_array(_describe_behavior(feat, now, next))
	if feat.fort != 0:
		more.append("<Fort> %+d" % feat.fort + _change(str(now.get_fort()), str(next.get_fort())))
	if feat.will != 0:
		main.append("<Will> %+d" % feat.will + _change(str(now.get_will()), str(next.get_will())))
	if feat.poison_fort != 0:
		main.append("Zehre karşı <Fort> %+d" % feat.poison_fort)
	if feat.poison_resist != 0.0:
		main.append("Zehir hasarı %s" % _signed_percent(-feat.poison_resist))
	if feat.aura_radius != 0.0:
		if player.arpg_hero_data.aura_type == ArpgHeroData.AuraType.NONE:
			warning = "Bu kahramanın aurası yok, sadece kaldırma etkisi çalışır."
			more.append("<aura> alanı %s" % _signed_percent(feat.aura_radius))
		else:
			var aura: PartyAura = PartyAura.find(player)
			main.append("<aura> alanı %s" % _signed_percent(feat.aura_radius)
				+ (" (şu an %s m)" % _number(aura.radius) if aura != null and aura.radius > 0.0 else ""))
	if feat.bonus_skill_amount != 0:
		main.append("%s becerisi %+d" % [SkillDefs.NAMES[feat.bonus_skill], feat.bonus_skill_amount]
			+ _change(str(now.get_skill_total(feat.bonus_skill)), str(next.get_skill_total(feat.bonus_skill))))
	if not feat.pending_text.is_empty():
		warning = "Henüz tamamlanmadı: %s." % feat.pending_text

	var unlocks: PackedStringArray = []
	for other: FeatData in FeatData.get_all():
		if other.required_feats.has(feat.id):
			unlocks.append(other.display_name)
	return _finish({
		"summary": feat.description, "main": main, "more": more, "warning": warning,
		"requirements": feat.get_requirements(now), "unlocks": unlocks,
	})


## Duruma bağlı etkiler: sayı uydurulmaz, hangi koşulda çalıştığı yazılır.
static func _describe_behavior(feat: FeatData, now: StatBlock, next: StatBlock) -> PackedStringArray:
	var rules := StatRules.get_rules()
	var radius: String = _number(feat.behavior_radius)
	var percent: String = _percent(feat.behavior_value)
	var is_taken: bool = now.has_feat(feat.id)
	match feat.behavior:
		Behavior.NONE:
			return []
		Behavior.CLEAVE:
			return ["Öldürdüğün düşmanın %s m yakınındaki bir düşmana, normal saldırın kadar hasar" % radius, "Bedava vuruş da ıskalayabilir"]
		Behavior.GREAT_CLEAVE:
			return ["Her öldüren bedava vuruş bir yenisini verir, sınırı yok", "Vuruş ıskalayınca ya da öldüremeyince zincir biter"]
		Behavior.MOBILITY:
			return ["Hareket ederken <AC> %+d, durunca etkisi biter" % int(feat.behavior_value)]
		Behavior.SPRING_ATTACK:
			return ["Yürürken menziline giren en yakın düşmana normal saldırı yaparsın", "Saldırı hızın ve hasarın değişmez"]
		Behavior.POINT_BLANK:
			return ["%s m içindeki hedefe normal saldırı hasarı +%s" % [radius, percent]]
		Behavior.MANYSHOT:
			var steps: PackedStringArray = []
			for arrows: int in range(2, feat.behavior_count + 1):
				steps.append("%d'%s %d" % [feat.required_bab + (arrows - 2) * FeatEffects.BAB_PER_EXTRA_ARROW,
					_locative(feat.required_bab + (arrows - 2) * FeatEffects.BAB_PER_EXTRA_ARROW), arrows])
			return ["<BAB> arttıkça ok sayın artar: %s" % ", ".join(steps), "Ek okların hasarı: normal saldırının %s kadarı" % percent, "Her ok ayrı ayrı ıskalayabilir"]
		Behavior.PRECISE_SHOT:
			return ["Hedefin %s m yakınında başka bir düşman varken <isabet> %+d" % [radius, int(feat.behavior_value)],
				_hit_chance_text(int(feat.behavior_value))]
		Behavior.CROWD_FIGHTER:
			return ["%s m içinde en az %d düşman varken <AC> %+d" % [radius, feat.behavior_count, int(feat.behavior_value)]]
		Behavior.ENDURANCE:
			return ["Can çekişirken her %s sn'de kendi kendine toparlanma ihtimalin %s" % [_number(rules.downed_turn_seconds),
				percent if is_taken else _arrow(_percent(rules.stabilize_chance), percent)], "Toparlanınca can kaybın durur, ama yine de kaldırılman gerekir"]
		Behavior.DIEHARD:
			var step: int = rules.health_per_downed_point
			return ["Canın eksideyken %s hızla yürür, saldırır ve yetenek kullanırsın" % _percent(rules.disabled_speed),
				"Her saldırın ve yeteneğin %d can götürür" % step, "Canın −%d olunca yine ölürsün" % (rules.death_points * step)]
		Behavior.FIELD_MEDIC:
			var medic_health: float = rules.revive_health + float(feat.behavior_count) / 100.0
			return ["Müttefik kaldırma süren: %s sn" % _arrow(_number(_revive_time(now)), _number(_revive_time(next))),
				"Kaldırdığın müttefik canının %s kadarıyla kalkar" % _arrow(_percent(rules.revive_health if not is_taken else medic_health), _percent(medic_health))]
		Behavior.RALLY:
			return ["Kaldırdığın müttefik %d sn boyunca %s hızlı yürür" % [feat.behavior_count, percent]]
		Behavior.PROTECTOR:
			return ["%s m yakınındaki bir müttefike saldıran düşman %d sn boyunca %s yavaşlar" % [radius, feat.behavior_count, percent]]
	push_error("TooltipText: %s feat etkisinin metni yok." % Behavior.find_key(feat.behavior))
	return []


static func _revive_time(block: StatBlock) -> float:
	var medic: FeatData = block.get_feat_with(Behavior.FIELD_MEDIC)
	return StatRules.revive_time(block.get_skill_ranks(SkillDefs.Skill.HEALING), block.get_mod(StatRules.Stat.CHA),
		medic.behavior_value if medic != null else 0.0)


static func _hit_chance_text(bonus: int) -> String:
	# Ortalama bir hedef: %5 ve %95 sınırlarına takılmadan bir puanın kaç ettiği görünsün.
	var ac: int = StatRules.get_rules().base_armor_class
	var difference: float = StatRules.hit_chance(bonus, ac) - StatRules.hit_chance(0, ac)
	return "Vurma ihtimalin yaklaşık %s %s" % [_percent(absf(difference)), "artar" if difference > 0.0 else "azalır"]


# --- Yetenek ağacı ---

## Düğümün açıklaması: şimdiki → bir sonraki puan. cost: ek puanın bedeli.
static func describe_node(player: Player, node: SkillTreeNode) -> Dictionary:
	var now: StatBlock = player.stat_block.create_copy()
	var rank: int = now.tree.get_rank(node)
	if node.is_active():
		# Alınmamış yetenek ilk puandaki değerleriyle gösterilir.
		now.tree.tree_ranks[node.id] = maxi(rank, 1)
	var next: StatBlock = now.create_copy()
	if rank < node.max_rank:
		next.tree.tree_ranks[node.id] = rank + 1
	return _finish(_describe_active(player, node, now, next) if node.is_active() else _describe_passive(player, node, now, next, rank))


## now ve next aynı nesneyse karşılaştırma yapılmaz, sadece bugünkü değerler yazılır (HUD ipucu).
static func _describe_active(player: Player, node: SkillTreeNode, now: StatBlock, next: StatBlock) -> Dictionary:
	var texts: Dictionary = SKILLS.get(node.skill_id, {})
	if texts.is_empty():
		push_error("TooltipText: %s yeteneğinin metni yok." % node.skill_id)
		return {}
	var a: Dictionary[StringName, float] = get_skill_values(player, now, node)
	var b: Dictionary[StringName, float] = get_skill_values(player, next, node)
	var more: PackedStringArray = _fill_lines(texts["more"], a, b)
	var info: Dictionary = {"summary": texts["summary"], "main": _fill_lines(texts["main"], a, b)}
	var cleanses: Array[HeroStatusEffects.Kind] = now.tree.get_cleanses()
	if a.has(&"cleanse_seconds"):
		if cleanses.is_empty():
			more.append("Arınma: yetenek ağacından seçersen bir müttefikin etkisini de temizler")
		else:
			var lines: PackedStringArray = info["main"]
			lines.insert(1, _describe_cleanse(cleanses, a[&"cleanse_seconds"]))
			info["main"] = lines
	var aura: float = _get_damage_aura(player)
	if aura > 0.0:
		# İstemci başkasından aldığı aurayı bilmez, bu yüzden hangi auranın sayıldığı yazılır.
		var scope: String = "" if player.multiplayer.is_server() else " (sadece kendi auran)"
		more.append("Hasar aurası bu sayılara ayrıca +%s ekler%s" % [_percent(aura), scope])
	var cooldown: String = _arrow_value(&"cooldown", a, b)
	if a[&"cooldown"] < b[&"cooldown"]:
		info["cost"] = "Ek puanın bedeli: bekleme %s sn" % cooldown
	else:
		more.insert(0, "Bekleme: %s sn" % cooldown)
	more.insert(0, "Mana: %s" % _arrow_value(&"mana_cost", a, b))
	# Diziler sözlüğe kopyalanır: eklemeler bitince konur.
	info["more"] = more
	if now == next:
		info["synergy"] = _describe_tree_bonus(now.tree, node)
		return info
	var branch: SkillTreeBranch = now.tree.data.find_branch_of(node)
	if branch.get_capstone() == node:
		info["synergy"] = "Sinerji: %s dalındaki diğer aktiflere bastığın her puan bunu %s güçlendirir. Şu an +%s." % [
			branch.display_name, _percent(SkillTreeRules.get_rules().synergy_per_rank), _percent(now.tree.get_synergy(node))]
	elif branch.get_capstone() != null:
		info["synergy"] = "Sinerji: buraya bastığın her puan %s yeteneğini %s güçlendirir." % [
			branch.get_capstone().display_name, _percent(SkillTreeRules.get_rules().synergy_per_rank)]
	return info


## Kahramanın hasarına eklenen aura. Alınan auralar sadece sunucuda bilinir, istemci kendi aurasını hesaplar.
static func _get_damage_aura(player: Player) -> float:
	var aura: PartyAura = PartyAura.find(player)
	if aura == null:
		return 0.0
	var own: float = aura.get_power() if player.arpg_hero_data.aura_type == ArpgHeroData.AuraType.DAMAGE else 0.0
	return maxf(aura.get_received(ArpgHeroData.AuraType.DAMAGE), own)


static func _describe_passive(player: Player, node: SkillTreeNode, now: StatBlock, next: StatBlock, rank: int) -> Dictionary:
	var main: PackedStringArray = []
	var more: PackedStringArray = []
	for modifier: SkillModifier in node.modifiers:
		main.append("Puan başına: %s" % describe_effect(modifier.effect, modifier.value))
		if rank > 0:
			main.append("Senin toplamın: %s" % _effect_amount(
				modifier.effect, modifier.value * rank, modifier.value * next.tree.get_rank(node)))
		if EFFECTS.get(modifier.effect, {}).get("is_hero", false):
			var change: String = _hero_change(player, modifier.effect, now, next)
			if not change.is_empty():
				main.append(change)
			var condition: String = _get_condition(modifier.effect)
			if not condition.is_empty():
				main.append(condition)
		else:
			more.append_array(_skill_changes(player, node, now, next))
	if not node.cleanses.is_empty():
		main.append(_describe_cleanse(node.cleanses, float(AeliraKit.NUMBERS["aelira_q"]["cleanse_seconds"])))
		main.append("İyileştirme bu beklemeden etkilenmez. Temizlenecek etki yoksa bekleme başlamaz")
	# Yeteneklere etkisi en önemli bilgi: sığdığı kadarı üstte dursun.
	while not more.is_empty() and main.size() < MAX_MAIN_LINES:
		main.append(more[0])
		more.remove_at(0)
	return {"summary": node.description, "main": main, "more": more}


## "Temizler: sersemletme, korku (tek müttefik, bekleme 10 sn)".
static func _describe_cleanse(kinds: Array[HeroStatusEffects.Kind], seconds: float) -> String:
	var names: PackedStringArray = []
	for kind: HeroStatusEffects.Kind in kinds:
		names.append(HeroStatusEffects.NAMES[kind].to_lower())
	return "Temizler: %s (tek müttefik, bekleme %s sn)" % [", ".join(names), _number(seconds)]


## Pasifin, puan basılmış yeteneklere etkisi: "Demir Kalkan: kalkan 300 → 324".
static func _skill_changes(player: Player, node: SkillTreeNode, now: StatBlock, next: StatBlock) -> PackedStringArray:
	var lines: PackedStringArray = []
	var has_skill: bool = false
	for branch: SkillTreeBranch in now.tree.data.get_all_branches():
		if branch != now.tree.data.find_branch_of(node) and now.tree.data.class_root != now.tree.data.find_branch_of(node):
			continue
		for other: SkillTreeNode in branch.nodes:
			if not other.is_active() or now.tree.get_rank(other) <= 0:
				continue
			has_skill = true
			var changes: PackedStringArray = _list_changes(other.skill_id, get_skill_values(player, now, other), get_skill_values(player, next, other), 3)
			if not changes.is_empty():
				lines.append("%s: %s" % [other.display_name, ", ".join(changes)])
	if lines.is_empty() and next.tree.get_rank(node) > now.tree.get_rank(node):
		lines.append("Şu an açık olan yeteneklerini etkilemez" if has_skill else "Etkilediği yeteneklerden hiçbiri henüz açık değil")
	return lines


## Kademe seçeneği: etkisi ve yeteneğin bugünkü sayılarında ne değiştireceği.
static func describe_upgrade(player: Player, node: SkillTreeNode, tier: int, choice: int) -> String:
	var upgrade: SkillUpgrade = node.get_upgrades(tier)[choice]
	var lines: PackedStringArray = []
	for modifier: SkillModifier in upgrade.modifiers:
		lines.append(describe_effect(modifier.effect, modifier.value, upgrade.description))
	if player.stat_block.tree.get_upgrade_choice(node, tier) == SkillTreeState.NO_CHOICE:
		var now: StatBlock = player.stat_block.create_copy()
		now.tree.tree_ranks[node.id] = maxi(now.tree.get_rank(node), 1)
		var next: StatBlock = now.create_copy()
		var choices: PackedInt32Array = []
		for i: int in SkillTreeState.TIER_COUNT:
			choices.append(choice if i == tier else now.tree.get_upgrade_choice(node, i))
		next.tree.tree_upgrades[node.id] = choices
		lines.append_array(_list_changes(node.skill_id, get_skill_values(player, now, node), get_skill_values(player, next, node), 2))
	return _explain("\n".join(lines), {})


## "Bekleme %25 kısalır", "Kalkan +%8", "AC +1". label: etkinin genel adı yerine kullanılacak ad, ör. "Şok dalgası alanı".
static func describe_effect(effect: Effect, value: float, label: String = "") -> String:
	if not EFFECTS.has(effect):
		push_error("TooltipText: %s etkisinin metni yok." % Effect.find_key(effect))
		return "?"
	return "%s %s" % [label if not label.is_empty() else EFFECTS[effect]["label"], _effect_amount(effect, value, value)]


## Etkinin sayı kısmı, iki değer farklıysa oklu: "+%8 → +%16", "%3 → %6 kısalır".
static func _effect_amount(effect: Effect, now: float, next: float) -> String:
	var text: Dictionary = EFFECTS[effect]
	if text.get("is_count", false):
		return _arrow(_signed_number(now), _signed_number(next))
	if text.has("up"):
		return (text["up"] if next > 0.0 else text["down"]) % _arrow(_percent(absf(now)), _percent(absf(next)))
	return _arrow(_signed_percent(now), _signed_percent(next))


## Kahramana işleyen pasifin sonucu. Sayı güvenilir değilse boş döner.
static func _hero_change(player: Player, effect: Effect, now: StatBlock, next: StatBlock) -> String:
	match effect:
		Effect.ATTACK_DAMAGE:
			return _labeled("Normal saldırı hasarın", _stat_change(player, &"damage", now, next))
		Effect.ATTACK_SPEED:
			return _labeled("Saniyedeki saldırın", _stat_change(player, &"attack_speed", now, next))
		Effect.MOVE_SPEED:
			return _labeled("Yürüme hızın (m/sn)", _stat_change(player, &"move_speed", now, next))
		Effect.MAX_MANA:
			return _labeled("En yüksek manan", _stat_change(player, &"max_mana", now, next))
		Effect.HEALTH:
			return _labeled("Azami canın", _stat_change(player, &"max_health", now, next))
		Effect.MANA_REGEN:
			var a: Dictionary[StringName, float] = player.compute_stats(now)
			var b: Dictionary[StringName, float] = player.compute_stats(next)
			return "Saniyede yenilenen manan: %s" % _arrow(_number(a[&"mana_regen"] * a[&"mana_regen_multiplier"]),
				_number(b[&"mana_regen"] * b[&"mana_regen_multiplier"]))
		Effect.ARMOR_CLASS:
			return "AC'n: %s" % _arrow(str(now.get_armor_class()), str(next.get_armor_class()))
		Effect.ATTACK_BONUS:
			return "Saldırı bonusun: %s" % _arrow(_signed_number(now.get_attack_bonus(now.is_ranged)), _signed_number(next.get_attack_bonus(next.is_ranged)))
		Effect.EVADE_COOLDOWN:
			return "Kaçınma taklan: %s sn" % _arrow(_number(player.get_evade_cooldown(now)), _number(player.get_evade_cooldown(next)))
		Effect.LOW_HEALTH_SHIELD:
			return "Azami canına göre kalkan: %s" % _arrow(_health_part(player, now, effect, 0), _health_part(player, next, effect, 0))
		Effect.LOW_HEALTH_REGEN:
			return "Azami canına göre saniyede: %s can" % _arrow(_health_part(player, now, effect, 1), _health_part(player, next, effect, 1))
		Effect.MARK:
			return ""
	push_error("TooltipText: %s etkisinin sonucu gösterilmiyor." % Effect.find_key(effect))
	return ""


## Etkinin ne zaman çalıştığı. Hep çalışıyorsa boş.
static func _get_condition(effect: Effect) -> String:
	match effect:
		Effect.MARK:
			return "İşaret %s sn kalır, bütün parti yararlanır" % _number(Player.MARK_SECONDS)
		Effect.LOW_HEALTH_SHIELD:
			return "Canın %s altına inince açılır, %s sn sürer, %s sn'de bir çalışır" % [
				_percent(Lifeline.SPARK_HEALTH), _number(Lifeline.SPARK_SECONDS), _number(Lifeline.SPARK_COOLDOWN)]
		Effect.LOW_HEALTH_REGEN:
			return "Canın %s altındayken çalışır, üstüne çıkınca durur" % _percent(Lifeline.RECOVERY_HEALTH)
	return ""


static func _health_part(player: Player, block: StatBlock, effect: Effect, decimals: int) -> String:
	return _number((block.get_tree_multiplier(effect) - 1.0) * float(player.health.max_health), decimals)


# --- Alt HUD ipuçları ---

## Yuvadaki yeteneğin bugünkü değerleri. slot 0: pasif, 1..4: Q / W / E / R.
## Stat sistemi kapalıysa, kahraman yeni değişiyorsa ya da yuva boşsa boş döner: HUD eski ipucunu gösterir.
static func describe_skill(player: Player, slot: int) -> Dictionary:
	if player == null or player.stat_block == null or player.stat_block.tree == null or player.abilities.hero != player.arpg_hero_data:
		return {}
	var skill: ArpgSkillData = player.abilities.get_skill(slot)
	if skill == null:
		return {}
	var info: Dictionary
	if slot == 0:
		info = _describe_passive_skill(player, skill)
	else:
		info = _describe_active(player, player.stat_block.tree.get_equipped(slot), player.stat_block, player.stat_block)
	if info.is_empty():
		return _finish(info)
	info["title"] = "%s (%s)" % [skill.display_name, skill.key_label]
	return _finish(info)


static func _describe_passive_skill(player: Player, skill: ArpgSkillData) -> Dictionary:
	var texts: Dictionary = PASSIVES.get(skill.id, {})
	if texts.is_empty():
		push_error("TooltipText: %s pasifinin metni yok." % skill.id)
		return {}
	var values: Dictionary[StringName, float] = _get_passive_values(player, skill.id)
	var main: PackedStringArray = _fill_lines(texts["main"], values, values)
	var aura: PartyAura = PartyAura.find(player)
	# Yerdeyken aura çalışmaz, menzil 0 gelir.
	var aura_radius: float = aura._get_own_radius() if aura != null else 0.0
	if aura_radius > 0.0:
		var is_damage: bool = player.arpg_hero_data.aura_type == ArpgHeroData.AuraType.DAMAGE
		main.append("<aura>: %s m içindeki müttefikler ve sen %s" % [_number(aura_radius),
			("+%s hasar verirsiniz" if is_damage else "saniyede azami canınızın %s kadarı iyileşirsiniz") % _percent(aura.get_power())])
	return {"summary": texts["summary"], "main": main, "more": _fill_lines(texts["more"], values, values)}


static func _get_passive_values(player: Player, skill_id: String) -> Dictionary[StringName, float]:
	var v: Dictionary[StringName, float] = {}
	var numbers: Dictionary = player.abilities.get_skill_numbers(skill_id)
	for key: String in numbers:
		v[StringName(key)] = float(numbers[key])
	_add_hero_constants(v)
	v[&"freeze"] = StatusEffectComponent.FREEZE_DURATION
	v[&"rage_heal"] = KorgathKit.RAGE_HEAL
	# Av Işığı pasifi normal saldırının işaretini de güçlendirir (Player._fire_auto_attack_projectile).
	var tree_mark: float = player.stat_block.get_tree_multiplier(Effect.MARK) - 1.0
	v[&"mark"] += tree_mark
	v[&"mark_seconds"] = maxf(HeroAbilityController.AELIRA_MARK_SECONDS, Player.MARK_SECONDS)
	return v


## "Ağaçtan: yetenek gücü +%29, bekleme %3 uzar. Kademeler: Parlak Şifa".
static func _describe_tree_bonus(tree: SkillTreeState, node: SkillTreeNode) -> String:
	var parts: PackedStringArray = []
	var power: float = tree.get_power_multiplier(node) - 1.0
	var cooldown: float = tree.get_cooldown_multiplier(node) - 1.0
	if absf(power) > EPSILON:
		parts.append("yetenek gücü %s" % _signed_percent(power))
	if absf(cooldown) > EPSILON:
		parts.append("bekleme %s" % _effect_amount(Effect.COOLDOWN, cooldown, cooldown))
	var text: String = "Ağaçtan (%d puan): %s" % [tree.get_rank(node), ", ".join(parts) if not parts.is_empty() else "henüz bonus yok"]
	var upgrades: PackedStringArray = []
	for tier: int in SkillTreeState.TIER_COUNT:
		var choice: int = tree.get_upgrade_choice(node, tier)
		if choice != SkillTreeState.NO_CHOICE:
			upgrades.append(node.get_upgrades(tier)[choice].display_name)
	return text if upgrades.is_empty() else "%s. Kademeler: %s" % [text, ", ".join(upgrades)]


# --- Karakter ekranı ipuçları ---

## Stat: ne işe yarar ve etkisi bir artınca neler değişir. Değişenleri oyunun hesapları bulur.
static func describe_stat(player: Player, stat: StatRules.Stat) -> Dictionary:
	var now: StatBlock = player.stat_block.create_copy()
	var next: StatBlock = now.create_copy()
	while next.get_mod(stat) == now.get_mod(stat):
		next.level_points[stat] += 1
	var main: PackedStringArray = []
	if stat == now.class_data.main_stat:
		main.append("Ana statın: yeteneklerinin gücü ve zorluğu bununla artar")
	var changes: PackedStringArray = _list_stat_changes(player, now, next)
	main.append("%s %s olunca%s" % [StatRules.STAT_NAMES[stat], _arrow(str(now.get_stat(stat)), str(next.get_stat(stat))),
		":" if not changes.is_empty() else " bu kahramanın savaşında bir şey değişmez"])
	main.append_array(changes)
	var skills: PackedStringArray = []
	for i: int in SkillDefs.NAMES.size():
		if SkillDefs.KEY_STATS[i] == stat:
			skills.append(SkillDefs.NAMES[i])
	var more: PackedStringArray = ["Etkisi (%s) her 2 puanda 1 artar" % _signed_or_zero(now.get_mod(stat))]
	if not skills.is_empty():
		more.append("Bağlı beceriler: %s" % ", ".join(skills))
	return _finish({"title": StatRules.STAT_NAMES[stat], "summary": STAT_SUMMARIES[stat], "main": main, "more": more}, main.size())


static func _list_stat_changes(player: Player, now: StatBlock, next: StatBlock) -> PackedStringArray:
	var main_stat: StatRules.Stat = now.class_data.main_stat
	var lines: PackedStringArray = [
		_labeled("Normal saldırı hasarın", _stat_change(player, &"damage", now, next)),
		_labeled("Saniyedeki saldırın", _stat_change(player, &"attack_speed", now, next)),
		_labeled("Azami canın", _stat_change(player, &"max_health", now, next)),
		_labeled("Saldırı bonusun", _change(_signed_or_zero(now.get_attack_bonus(now.is_ranged)), _signed_or_zero(next.get_attack_bonus(next.is_ranged)))),
		_labeled("Yetenek gücün", _change(_signed_percent(StatRules.skill_damage_multiplier(now.get_mod(main_stat)) - 1.0),
			_signed_percent(StatRules.skill_damage_multiplier(next.get_mod(main_stat)) - 1.0))),
		_labeled("Büyülerinin zorluğu", _change(str(now.get_save_dc()), str(next.get_save_dc()))),
		_labeled("<AC>", _change(str(now.get_armor_class()), str(next.get_armor_class()))),
		_labeled("<Ref>", _change(_signed_or_zero(now.get_ref()), _signed_or_zero(next.get_ref()))),
		_hero_change(player, Effect.MANA_REGEN, now, next) if now.get_mod(StatRules.Stat.WIS) != next.get_mod(StatRules.Stat.WIS) else "",
		_labeled("Beceri puanın", _change(str(now.get_skill_points_total()), str(next.get_skill_points_total()))),
		_labeled("Müttefik kaldırma süren (sn)", _change(_number(_revive_time(now)), _number(_revive_time(next)))),
	]
	if player.arpg_hero_data.aura_type != ArpgHeroData.AuraType.NONE:
		lines.append(_labeled("Aura gücün", _change(_signed_percent(StatRules.aura_power_multiplier(now.get_mod(StatRules.Stat.CHA)) - 1.0),
			_signed_percent(StatRules.aura_power_multiplier(next.get_mod(StatRules.Stat.CHA)) - 1.0))))
	for save: Array in [["<Fort>", now.get_fort(), next.get_fort()], ["<Will>", now.get_will(), next.get_will()]]:
		if save[1] != save[2]:
			lines.append("%s: %s" % [save[0], _arrow(_signed_or_zero(save[1]), _signed_or_zero(save[2]))])
	var result: PackedStringArray = []
	for line: String in lines:
		if not line.is_empty():
			result.append(line)
	return result


## Beceri: şimdilik sadece İlk Yardım'ın etkisi var (DownedState).
static func describe_ability(player: Player, skill: SkillDefs.Skill) -> Dictionary:
	var block: StatBlock = player.stat_block
	var info: Dictionary = {
		"title": SkillDefs.NAMES[skill], "summary": "Henüz etkisiz. Sadece bazı feat'lerin şartı olabilir.",
		"main": PackedStringArray(), "more": PackedStringArray(),
	}
	if skill == SkillDefs.Skill.HEALING:
		info["summary"] = "Düşen müttefikini daha hızlı kaldırırsın."
		info["main"] = PackedStringArray(["Kaldırma süren: %s sn" % _number(_revive_time(block))])
	if not block.is_class_skill(skill):
		info["more"] = PackedStringArray(["Sınıfının becerisi değil: her puan %s değer verir" % _number(StatRules.get_rules().cross_class_value)])
	return _finish(info)


## Karakter ekranındaki savaş satırları. row: health, damage, attack_speed, attack_bonus, armor_class, saves, save_dc.
static func describe_combat_row(player: Player, row: StringName) -> Dictionary:
	var block: StatBlock = player.stat_block
	var rules := StatRules.get_rules()
	var power_stat: String = StatRules.STAT_NAMES[StatRules.Stat.DEX if block.is_ranged else StatRules.Stat.STR]
	var info: Dictionary = {"main": PackedStringArray(), "more": PackedStringArray()}
	match row:
		&"health":
			info["title"] = "Can"
			info["summary"] = "Bitince yere düşersin. Seviye, CON, feat ve ağaçla artar."
			info["main"] = PackedStringArray(["Her seviye: yaklaşık +%d can" % _level_health(block, block.level, block.level + 1)])
		&"damage":
			info["title"] = "Normal saldırı hasarı"
			info["summary"] = "Bir vuruşunun hasarı. Seviye, %s, feat ve ağaçla artar." % power_stat
			info["main"] = PackedStringArray(["Saniyede yaklaşık %s hasar, hiç ıskalamazsan" % _number(player._attack.damage * player._attack.attack_speed, 0)])
			info["more"] = PackedStringArray([ARMOR_LINE])
		&"attack_speed":
			info["title"] = "Saldırı hızı"
			info["summary"] = "Saniyede kaç kez saldırdığın. DEX, feat ve ağaçla artar."
		&"attack_bonus":
			var bonus: int = block.get_attack_bonus(block.is_ranged)
			info["title"] = "Saldırı bonusu"
			info["summary"] = "Normal saldırının ıskalamama gücü. Yeteneklerin ıskalamaz."
			info["main"] = PackedStringArray(["<BAB> ve %s etkinin toplamı, feat ve ağaç da ekler" % power_stat,
				"AC %d düşmana vurma ihtimalin: %s" % [rules.base_armor_class + 5, _percent(StatRules.hit_chance(bonus, rules.base_armor_class + 5))],
				"AC %d düşmana vurma ihtimalin: %s" % [rules.base_armor_class + 15, _percent(StatRules.hit_chance(bonus, rules.base_armor_class + 15))]])
		&"armor_class":
			info["title"] = "AC"
			info["summary"] = "Zırhın ve çevikliğin. Ne kadar yüksekse düşman seni o kadar çok ıskalar."
			info["main"] = PackedStringArray(["Saldırı bonusu +5 olan düşman seni %s ihtimalle vurur" % _percent(StatRules.hit_chance(5, block.get_armor_class())),
				"Saldırı bonusu +15 olan düşman seni %s ihtimalle vurur" % _percent(StatRules.hit_chance(15, block.get_armor_class()))])
		&"saves":
			info["title"] = "Kurtarma"
			info["summary"] = "Kötü bir etkiden sıyrılmak için attığın zarın bonusu."
			info["main"] = PackedStringArray(["<Ref>: tutturursan alan saldırısı %s hasar verir" % _percent(rules.saved_damage_multiplier),
				"Zorluğu %d olan alandan sıyrılma ihtimalin: %s" % [rules.base_save_dc + 5, _percent(StatRules.save_chance(block.get_ref(), rules.base_save_dc + 5))]])
			info["more"] = PackedStringArray(["<Fort>: zehir, sersemletme ve yavaşlatmaya karşı", "<Will>: korkuya karşı"])
		&"save_dc":
			info["title"] = "Büyülerinin zorluğu"
			info["summary"] = "Düşman kaçınma zarında (Ref) bu sayıya ulaşırsa alan büyünden %s hasar alır." % _percent(rules.saved_damage_multiplier)
			info["main"] = PackedStringArray(["Seviyen ve ana statın (%s) artırır" % StatRules.STAT_NAMES[block.class_data.main_stat]])
		_:
			push_error("TooltipText: %s satırının metni yok." % row)
	return _finish(info)


# --- Seviye atlama kartı ---

## Seviye atlamanın kazandırdıkları. Birden çok seviye atlandıysa hepsinin toplamı.
static func describe_level_up(player: Player, from_level: int) -> Dictionary:
	var now: StatBlock = player.stat_block
	var old: StatBlock = now.create_copy()
	old.level = from_level
	var main: PackedStringArray = ["Can %s" % _signed_number(_scaled_health(player, _level_health(now, from_level, now.level)))]
	if now.get_bab() != old.get_bab():
		main.append("<BAB> %s" % _signed_number(now.get_bab() - old.get_bab()))
	if now.get_ref() != old.get_ref():
		main.append("<Ref> %s" % _signed_number(now.get_ref() - old.get_ref()))
	var rights: PackedStringArray = _list_rights(
		now.get_level_points_total() - old.get_level_points_total(),
		now.get_feats_total() - old.get_feats_total(),
		now.get_tree_points_total() - old.get_tree_points_total())
	var opened: PackedStringArray = []
	if now.tree != null:
		for branch: SkillTreeBranch in now.tree.data.get_all_branches():
			for node: SkillTreeNode in branch.nodes:
				if node.get_required_level() > from_level and node.get_required_level() <= now.level:
					opened.append(node.display_name)
	var info: Dictionary = {
		"title": "Seviye %s!" % _arrow(str(from_level) if now.level - from_level > 1 else str(now.level), str(now.level)),
		"summary": "Kazandığın: %s" % ", ".join(rights), "main": main, "more": PackedStringArray(),
	}
	if not opened.is_empty():
		var names: String = ", ".join(opened.slice(0, MAX_OPENED_NODES))
		if opened.size() > MAX_OPENED_NODES:
			names += " ve %d tane daha" % (opened.size() - MAX_OPENED_NODES)
		info["synergy"] = "Ağaçta seviyesi açılanlar (T): %s" % names
	var more: PackedStringArray = []
	var saves: PackedStringArray = []
	if now.get_fort() != old.get_fort():
		saves.append("Fort %s" % _signed_number(now.get_fort() - old.get_fort()))
	if now.get_will() != old.get_will():
		saves.append("Will %s" % _signed_number(now.get_will() - old.get_will()))
	if not saves.is_empty():
		more.append(", ".join(saves))
	var skill_points: int = now.get_skill_points_total() - old.get_skill_points_total()
	if skill_points > 0:
		more.append("%s beceri puanı (C)" % _signed_number(skill_points))
	info["more"] = more
	return _finish(info)


## Harcanmamış haklar: "Harcanmamış: 1 feat hakkı (V), 3 ağaç puanı (T)". Yoksa boş.
static func describe_unspent(block: StatBlock) -> String:
	var rights: PackedStringArray = _list_rights(
		block.get_points_left() + block.get_level_points_left(), block.get_feats_left(), block.get_tree_points_left())
	return "Harcanmamış: %s" % ", ".join(rights) if not rights.is_empty() else ""


static func _list_rights(stat_points: int, feats: int, tree_points: int) -> PackedStringArray:
	var parts: PackedStringArray = []
	if feats > 0:
		parts.append("%d feat hakkı (V)" % feats)
	if tree_points > 0:
		parts.append("%d ağaç puanı (T)" % tree_points)
	if stat_points > 0:
		parts.append("%d stat puanı (C)" % stat_points)
	return parts


## İki seviye arasında can zarı ve CON'dan gelen can.
static func _level_health(block: StatBlock, from_level: int, to_level: int) -> int:
	var con: int = block.get_mod(StatRules.Stat.CON)
	return (StatRules.level_health(block.class_data.hit_die, to_level) + StatRules.bonus_health(con, to_level)
		- StatRules.level_health(block.class_data.hit_die, from_level) - StatRules.bonus_health(con, from_level))


## Yaralar ve hayatta kalma bonusu azami canı çarpar.
static func _scaled_health(player: Player, amount: int) -> int:
	if player.downed == null:
		return amount
	return roundi(float(amount) * player.downed.get_max_health_multiplier() * player.downed.get_survival_multiplier())


static func _signed_or_zero(value: int) -> String:
	return ("+" if value >= 0 else "") + _number(value)


# --- Yetenek değerleri ---

## Yeteneğin bu yapıdaki gerçek sayıları. Formül burada değil: güç SkillTreeState ve
## Player.get_skill_scale'den, yuvarlama HeroAbilityKit.scale_amount'tan gelir.
static func get_skill_values(player: Player, block: StatBlock, node: SkillTreeNode) -> Dictionary[StringName, float]:
	var tree: SkillTreeState = block.tree
	var numbers: Dictionary = player.abilities.get_skill_numbers(node.skill_id)
	var fixed: Array = SKILLS.get(node.skill_id, {}).get("fixed", [])
	var power: float = player.get_skill_scale() * tree.get_power_multiplier(node)
	var v: Dictionary[StringName, float] = {}
	for key: String in numbers:
		var base: float = float(numbers[key])
		if fixed.has(StringName(key)):
			v[StringName(key)] = base
			continue
		match key:
			"damage", "end_damage", "zone_damage":
				base = HeroAbilityKit.scale_amount(base, power)
			"shield":
				base = HeroAbilityKit.scale_amount(base, power, tree.get_skill_multiplier(node, Effect.SHIELD))
			"heal", "self_heal":
				base = HeroAbilityKit.scale_amount(base, power, tree.get_skill_multiplier(node, Effect.HEAL))
			"radius", "width":
				base *= tree.get_skill_multiplier(node, Effect.RADIUS)
			"range":
				base *= tree.get_skill_multiplier(node, Effect.RANGE)
			"stun":
				base *= tree.get_skill_multiplier(node, Effect.STUN_DURATION)
			"freeze":
				base *= tree.get_skill_multiplier(node, Effect.FREEZE_DURATION)
			"burn":
				base *= tree.get_skill_multiplier(node, Effect.BURN_DAMAGE)
			"shield_seconds", "zone_seconds":
				base *= tree.get_skill_multiplier(node, Effect.DURATION)
			"chill":
				base += roundf(tree.sum_skill(node, Effect.CHILL_STACKS))
			"arrows":
				base += roundf(tree.sum_skill(node, Effect.PROJECTILES))
		v[StringName(key)] = base
	_add_derived_values(v, player, tree, node)
	return v


## Kitin tablosunda doğrudan olmayan değerler: toplamlar, bekleme, mana, pasiflerin sayıları.
static func _add_derived_values(v: Dictionary[StringName, float], player: Player, tree: SkillTreeState, node: SkillTreeNode) -> void:
	for skill: ArpgSkillData in player.arpg_hero_data.skills:
		if skill.id == node.skill_id:
			var tuned: ArpgSkillData = tree.create_tuned_skill(node, skill, node.default_key)
			v[&"cooldown"] = tuned.cooldown
			v[&"mana_cost"] = tuned.mana_cost
	v[&"bounces"] = roundf(tree.sum_skill(node, Effect.BOUNCES))
	if v.has(&"chill"):
		v[&"chill_freeze"] = StatusEffectComponent.FREEZE_DURATION * tree.get_skill_multiplier(node, Effect.FREEZE_DURATION)
		var frozen: float = v.get(&"frozen_mult", 1.0) * tree.get_skill_multiplier(node, Effect.FROZEN_DAMAGE)
		v[&"frozen_damage"] = roundf(v[&"damage"] * frozen)
	if v.has(&"knockback"):
		v[&"push"] = v[&"knockback"] * tree.get_skill_multiplier(node, Effect.KNOCKBACK) / KorgathKit.KNOCKBACK_DECAY
	if v.has(&"pull"):
		var pull: float = v[&"pull"] * tree.get_skill_multiplier(node, Effect.PULL)
		if node.skill_id == "solarion_r":
			v[&"pull_speed"] = pull
		else:
			v[&"pull_part"] = minf(pull, 1.0)
	if v.has(&"burn"):
		var burn_tick: float = maxf(roundf(v[&"burn"] * StatusEffectComponent.BURN_TICK_INTERVAL), 1.0)
		v[&"burn_total"] = burn_tick * floorf(v[&"burn_seconds"] / StatusEffectComponent.BURN_TICK_INTERVAL + EPSILON)
		v[&"burn_rate"] = v[&"burn_total"] / v[&"burn_seconds"]
	if v.has(&"interval"):
		# AoeZone: hasar veren alan ilk vuruşunu beklemeden yapar.
		v[&"hits"] = 1.0 + floorf(v[&"zone_seconds"] / v[&"interval"] + EPSILON)
		if v.has(&"zone_damage"):
			v[&"zone_total"] = v[&"hits"] * v[&"zone_damage"]
		else:
			v[&"hit_total"] = v[&"hits"] * v[&"damage"]
	if v.has(&"heal_interval"):
		# İyileştiren alan ilk aralığın sonunda başlar.
		v[&"heal_total"] = floorf(v[&"zone_seconds"] / v[&"heal_interval"] + EPSILON) * v[&"heal"]
		v[&"heal_rate"] = v[&"heal_total"] / v[&"zone_seconds"]
	_add_hero_constants(v)


## Kahramana özel sabitler.
static func _add_hero_constants(v: Dictionary[StringName, float]) -> void:
	v[&"taunt"] = BarokKit.TAUNT_SECONDS
	v[&"mark"] = HeroAbilityController.AELIRA_MARK_BONUS
	v[&"rage_max"] = KorgathKit.MAX_RAGE
	v[&"rage_power"] = KorgathKit.RAGE_POWER - 1.0
	var echo: Dictionary = SolarionKit.NUMBERS["solarion_p"]
	v[&"echo_casts"] = echo["casts"]
	v[&"echo_power"] = float(echo["power"]) - 1.0
	v[&"echo_radius"] = float(echo["radius"]) - 1.0


## Donmuş düşman da normal hasarı alıyorsa ayrıca yazmaya gerek yok.
static func _has_no_frozen_bonus(a: Dictionary[StringName, float], b: Dictionary[StringName, float]) -> bool:
	return a[&"frozen_damage"] == a[&"damage"] and b[&"frozen_damage"] == b[&"damage"]


## Satırlardaki {ad}'ları doldurur. Değeri 0 olan satır (ör. sekme yok) atlanır.
static func _fill_lines(templates: Array, a: Dictionary[StringName, float], b: Dictionary[StringName, float]) -> PackedStringArray:
	var regex := RegEx.create_from_string("\\{(\\w+)\\}")
	var lines: PackedStringArray = []
	for template: String in templates:
		var line: String = template
		var is_empty: bool = false
		for found: RegExMatch in regex.search_all(template):
			var key := StringName(found.get_string(1))
			if not a.has(key):
				push_error("TooltipText: {%s} değeri yok: %s" % [key, template])
				continue
			is_empty = is_empty or (a[key] == 0.0 and b[key] == 0.0) or (key == &"frozen_damage" and _has_no_frozen_bonus(a, b))
			line = line.replace(found.get_string(), _arrow_value(key, a, b))
		if not is_empty:
			lines.append(line)
	return lines


## İki durum arasında değişen değerler: "hasar 128 → 138". En fazla limit tane.
static func _list_changes(skill_id: String, a: Dictionary[StringName, float], b: Dictionary[StringName, float], limit: int) -> PackedStringArray:
	var labels: Dictionary = SKILLS.get(skill_id, {}).get("labels", {})
	var changes: PackedStringArray = []
	for key: StringName in VALUE_LABELS:
		if not a.has(key) or is_equal_approx(a[key], b[key]) or changes.size() >= limit:
			continue
		# Toplamı gösterilen vuruşun tek vuruşluk hali tekrar olur.
		if (key == &"damage" and a.has(&"hit_total")) or (key == &"heal" and a.has(&"heal_total")):
			continue
		if key == &"frozen_damage" and _has_no_frozen_bonus(a, b):
			continue
		var unit: String = VALUE_LABELS[key][1]
		var value: String = _arrow_value(key, a, b) + ("" if unit == "%" else unit)
		if not value.contains("→"):
			value += " (0,1'den az %s)" % ("artar" if b[key] > a[key] else "azalır")
		changes.append("%s %s" % [labels.get(key, VALUE_LABELS[key][0]), value])
	return changes


static func _arrow_value(key: StringName, a: Dictionary[StringName, float], b: Dictionary[StringName, float]) -> String:
	return _arrow(_format_value(key, a[key]), _format_value(key, b[key]))


static func _format_value(key: StringName, value: float) -> String:
	if key in [&"slow", &"mark", &"pull_part", &"rage_power", &"rage_heal", &"echo_power", &"echo_radius"]:
		return _percent(value)
	return _number(value)


# --- Ekran çıktısı ---

## Açıklamanın yazıldığı, kendi boyuna uzayan yazı alanı (V ve T ekranları).
static func create_body() -> RichTextLabel:
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_theme_font_size_override(&"normal_font_size", 13)
	body.add_theme_constant_override(&"line_separation", 2)
	return body


## Açıklamayı RichTextLabel yazısına çevirir. Soluk ayrıntılar ayrı yere konacaksa with_details kapatılır.
static func to_bbcode(info: Dictionary, with_details: bool = true) -> String:
	var blocks: PackedStringArray = []
	if info.has("title"):
		blocks.append("[font_size=15]%s[/font_size]" % _colored(info["title"], COLOR_TITLE))
	blocks.append(String(info["summary"]))
	if not (info["main"] as PackedStringArray).is_empty():
		blocks.append(_colored("\n".join(info["main"]), COLOR_MAIN))
	if info.has("cost"):
		blocks.append(_colored(info["cost"], COLOR_BAD))
	if not String(info.get("warning", "")).is_empty():
		blocks.append(_colored(info["warning"], COLOR_WARNING))
	if info.has("synergy"):
		blocks.append(_colored(info["synergy"], COLOR_HEADER))
	var requirements: PackedStringArray = []
	for requirement: Dictionary in info.get("requirements", []):
		var have: String = "" if requirement["have"] == "" else ", %s" % requirement["have"]
		requirements.append(_colored("%s %s%s" % ["✓" if requirement["met"] else "✗", requirement["text"], have],
			COLOR_MAIN if requirement["met"] else COLOR_BAD))
	if not requirements.is_empty():
		blocks.append(_colored("Şartlar", COLOR_HEADER) + "\n" + "\n".join(requirements))
	if not (info.get("unlocks", PackedStringArray()) as PackedStringArray).is_empty():
		blocks.append(_colored("Yolunu açtığı feat: %s" % ", ".join(info["unlocks"]), COLOR_HEADER))
	if with_details and not (info["more"] as PackedStringArray).is_empty():
		blocks.append(details_to_bbcode(info))
	return "\n".join(blocks)


## Sadece soluk ayrıntılar.
static func details_to_bbcode(info: Dictionary) -> String:
	return _colored("\n".join(info["more"]), COLOR_MORE)


## İpucu kutusunun içi. Yazı boşsa null: Godot kendi düz ipucunu (tooltip_text) gösterir.
static func create_tip(info: Dictionary) -> Control:
	if info.is_empty():
		return null
	var body: RichTextLabel = create_body()
	body.custom_minimum_size.x = TIP_WIDTH
	body.text = to_bbcode(info)
	# Godot'un ipucu kutusu yarı saydamdır, arkadaki yazılar karışmasın.
	var box := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.07, 0.09)
	style.border_color = Color(0.55, 0.42, 0.26)
	style.set_border_width_all(1)
	style.set_content_margin_all(9.0)
	box.add_theme_stylebox_override(&"panel", style)
	box.add_child(body)
	return box


## Üstüne gelince tip'in döndürdüğü açıklamayı gösteren düğme. Metin o anda üretilir, eskimez.
## tip boşsa ya da {} dönerse düz tooltip_text görünür.
class TipButton extends Button:
	var tip: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		return TooltipText.create_tip(tip.call()) if tip.is_valid() else null


## TipButton'ın yazı hali.
class TipLabel extends Label:
	var tip: Callable

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		# Boş olmayan bir ipucu yazısı olmadan kutu hiç açılmaz.
		tooltip_text = "?"

	func _make_custom_tooltip(_for_text: String) -> Object:
		return TooltipText.create_tip(tip.call()) if tip.is_valid() else null


static func _colored(text: String, color: String) -> String:
	return "[color=#%s]%s[/color]" % [color, text]


## Fazla ana satırı soluk bölüme indirir, terimleri okunma sırasıyla açıklar.
static func _finish(info: Dictionary, max_main: int = MAX_MAIN_LINES) -> Dictionary:
	if info.is_empty():
		return {"summary": "?", "main": PackedStringArray(), "more": PackedStringArray()}
	var main: PackedStringArray = info["main"]
	var more: PackedStringArray = info["more"]
	if main.size() > max_main:
		more = main.slice(max_main) + more
		main = main.slice(0, max_main)
	var seen: Dictionary[String, bool] = {}
	info["summary"] = _explain(info["summary"], seen)
	info["main"] = _explain_all(main, seen)
	for requirement: Dictionary in info.get("requirements", []):
		requirement["text"] = _explain(String(requirement["text"]).replace("BAB", "<BAB>"), seen)
	info["more"] = _explain_all(more, seen)
	return info


static func _explain_all(lines: PackedStringArray, seen: Dictionary[String, bool]) -> PackedStringArray:
	var result: PackedStringArray = []
	for line: String in lines:
		result.append(_explain(line, seen))
	return result


## <AC> -> ilk seferde "AC (zırh, ...)", sonra "AC". Satır başındaki terim büyük harfle başlar.
## Açıklama terimin sayısından sonra gelir: "AC +2 (zırh, ...)".
static func _explain(text: String, seen: Dictionary[String, bool]) -> String:
	for term: String in TERMS:
		var tag: String = "<%s>" % term
		var at: int = text.find(tag)
		while at >= 0:
			var shown: String = TERMS[term][0]
			if at == 0 or text[at - 1] == "\n":
				shown = shown.replace("isabet", "İsabet").replace("aura", "Aura")
			var rest: String = text.substr(at + tag.length())
			if not seen.has(term):
				seen[term] = true
				var number: RegExMatch = RegEx.create_from_string("^ [+\\-−]?\\d+").search(rest)
				var amount: String = number.get_string() if number != null else ""
				shown += "%s (%s)" % [amount, TERMS[term][1]]
				rest = rest.substr(amount.length())
			text = text.substr(0, at) + shown + rest
			at = text.find(tag)
	return text


# --- Sayı yazımı ---

## Karşılaştırmanın ": 42 → 50" kısmı. İki durum aynıysa boş.
static func _change(now: String, next: String) -> String:
	return ": %s → %s" % [now, next] if now != next else ""


static func _labeled(label: String, change: String) -> String:
	return label + change if not change.is_empty() else ""


static func _arrow(now: String, next: String) -> String:
	return "%s → %s" % [now, next] if now != next else now


## Player.compute_stats'tan bir değer. Hesaplanan "şimdi" kahramanın gerçek değerini tutmuyorsa
## (ör. istemcide bilinmeyen bir sunak etkisi) sayı uydurulmaz, boş döner.
static func _stat_change(player: Player, key: StringName, now: StatBlock, next: StatBlock) -> String:
	var a: float = player.compute_stats(now)[key]
	var b: float = player.compute_stats(next)[key]
	var real: float = a
	match key:
		&"damage":
			real = player._attack.damage
		&"attack_speed":
			real = player._attack.attack_speed
		&"max_health":
			real = player.health.max_health
		&"max_mana":
			real = player.abilities.max_mana
	if absf(real - a) > 0.01:
		return ""
	var decimals: int = 2 if key == &"attack_speed" or key == &"move_speed" else 0
	return _change(_number(a, decimals), _number(b, decimals))


## En fazla verilen kadar ondalık, virgülle: 5.15 -> "5,2", 4.0 -> "4".
static func _number(value: float, decimals: int = 1) -> String:
	var text: String = String.num(snappedf(value + signf(value) * 0.00001, pow(10.0, -decimals)), decimals)
	return text.trim_suffix(".0").replace(".", ",").replace("-", "−")


static func _signed_number(value: float) -> String:
	return ("+" if value > 0.0 else "") + _number(value)


static func _percent(value: float) -> String:
	return "%" + _number(value * 100.0)


static func _signed_percent(value: float) -> String:
	return ("+" if value >= 0.0 else "−") + _percent(absf(value))


## Sayının okunuşuna göre bulunma eki: 6'da, 11'de, 16'da.
static func _locative(number: int) -> String:
	if number % 10 == 0:
		return "de" if (number / 10) in [2, 5, 7, 8] else "da"
	return ["", "de", "de", "te", "te", "te", "da", "de", "de", "da"][number % 10]
