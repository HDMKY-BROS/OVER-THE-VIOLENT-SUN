class_name TooltipText
extends RefCounted
## Feat, ağaç düğümü ve kademe açıklamalarının tek yeri (issue #145). V ve T ekranları kullanır.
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
		more.append("<Fort> %+d" % feat.fort + _change(str(now.get_fort()), str(next.get_fort())) + ". Henüz etkisiz: oyunda bu zarı attıran bir şey yok")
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


static func _describe_active(player: Player, node: SkillTreeNode, now: StatBlock, next: StatBlock) -> Dictionary:
	var texts: Dictionary = SKILLS.get(node.skill_id, {})
	if texts.is_empty():
		push_error("TooltipText: %s yeteneğinin metni yok." % node.skill_id)
		return {}
	var a: Dictionary[StringName, float] = get_skill_values(player, now, node)
	var b: Dictionary[StringName, float] = get_skill_values(player, next, node)
	var info: Dictionary = {"summary": texts["summary"], "main": _fill_lines(texts["main"], a, b), "more": _fill_lines(texts["more"], a, b)}
	var aura: float = _get_damage_aura(player)
	if aura > 0.0:
		(info["more"] as PackedStringArray).append("Hasar aurası bu sayılara ayrıca +%s ekler" % _percent(aura))
	var cooldown: String = _arrow_value(&"cooldown", a, b)
	if a[&"cooldown"] < b[&"cooldown"]:
		info["cost"] = "Ek puanın bedeli: bekleme %s sn" % cooldown
	else:
		(info["more"] as PackedStringArray).insert(0, "Bekleme: %s sn" % cooldown)
	(info["more"] as PackedStringArray).insert(0, "Mana: %s" % _arrow_value(&"mana_cost", a, b))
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
	# Yeteneklere etkisi en önemli bilgi: sığdığı kadarı üstte dursun.
	while not more.is_empty() and main.size() < MAX_MAIN_LINES:
		main.append(more[0])
		more.remove_at(0)
	return {"summary": node.description, "main": main, "more": more}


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
		lines.append_array(_list_changes(node.skill_id, get_skill_values(player, now, node), get_skill_values(player, next, node), 3))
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
	if key in [&"slow", &"mark", &"pull_part", &"rage_power", &"echo_power", &"echo_radius"]:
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
	var blocks: PackedStringArray = [String(info["summary"])]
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


static func _colored(text: String, color: String) -> String:
	return "[color=#%s]%s[/color]" % [color, text]


## Fazla ana satırı soluk bölüme indirir, terimleri okunma sırasıyla açıklar.
static func _finish(info: Dictionary) -> Dictionary:
	if info.is_empty():
		return {"summary": "?", "main": PackedStringArray(), "more": PackedStringArray()}
	var main: PackedStringArray = info["main"]
	var more: PackedStringArray = info["more"]
	if main.size() > MAX_MAIN_LINES:
		more = main.slice(MAX_MAIN_LINES) + more
		main = main.slice(0, MAX_MAIN_LINES)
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
