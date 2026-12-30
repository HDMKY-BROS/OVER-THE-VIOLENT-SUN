class_name BotTuning
extends Resource
## Test botlarının bütün ayarları (issue #148). Sayılar scripts/ai/data/bot_tuning.tres dosyasındadır,
## Inspector'dan değişir. Boss işaretini geç fark etme ve kaçırma ayarı boss dosyasındadır (BossProfile),
## Şef'in dairesi için olanı buradadır.
##
## Ağ notu: botlar sadece sunucuda düşünür, bu ayarları da sadece sunucu okur.

const PATH: String = "res://scripts/ai/data/bot_tuning.tres"

@export_group("Genel")
## Bot bu aralıkla karar verir. Botlar sırayla düşünür, hepsi aynı karede değil.
@export_range(0.05, 1.0, 0.05, "suffix:s") var think_interval: float = 0.2
## İki yetenek arası en az süre, hepsini aynı anda basmasın.
@export_range(0.0, 5.0, 0.1, "suffix:s") var cast_gap: float = 0.7
## Liderden bundan uzaktaki düşmanla ilgilenmez, yoksa haritaya dağılırlar.
@export_range(5.0, 60.0, 0.5, "suffix:m") var leash: float = 20.0
## Kalabalık sayılan yarıçap.
@export_range(1.0, 10.0, 0.5, "suffix:m") var cluster_radius: float = 4.0
## Düşünürken bakılan en fazla düşman (performans).
@export_range(1, 100) var max_enemies: int = 40

@export_group("Yer tutma")
## Uzak menzilli bot, düşman bundan yakınsa geri çekilir.
@export_range(0.0, 10.0, 0.1, "suffix:m") var kite_distance: float = 4.5
## Düşman bundan yakınsa kaçınma atar.
@export_range(0.0, 10.0, 0.1, "suffix:m") var evade_trigger: float = 2.2
## Yürürken bu kadar ileriye bakar, orada işaret varsa durur.
@export_range(0.5, 5.0, 0.1, "suffix:m") var danger_look_ahead: float = 1.5
## Destek, partinin ortasından en fazla bu kadar uzaklaşır.
@export_range(1.0, 20.0, 0.5, "suffix:m") var support_leash: float = 5.0

@export_group("Şef'in dairesi")
## Bot, boss olmayan düşmanın yerdeki işaretini bu kadar geç fark eder (issue #147).
@export_range(0.0, 2.0, 0.05, "suffix:s") var telegraph_reaction_seconds: float = 0.35
## İşareti hiç fark etmeme ihtimali.
@export_range(0.0, 1.0, 0.05) var telegraph_mistake_chance: float = 0.15

@export_group("Zehir")
## İyileştirici bot, arındırabileceği müttefikin canını bu kadar az sayar (0.2 = %20): önce ona gider. Arınması
## yoksa ya da hazır değilse işlemez (issue #160, #189).
@export_range(0.0, 1.0, 0.05) var poison_priority: float = 0.2
## Hedefi birikintinin içindeyse yakın dövüşçü dışarıda bu kadar bekler, sonra girer (issue #189).
@export_range(0.0, 10.0, 0.1, "suffix:s") var puddle_wait_seconds: float = 1.0
## Girince bu kadar süre birikintiye aldırmaz.
@export_range(0.0, 10.0, 0.1, "suffix:s") var puddle_enter_seconds: float = 2.0
## Birikintiyi gözden kaçıran bot bu kadar daha geç fark eder.
@export_range(0.0, 10.0, 0.1, "suffix:s") var puddle_late_seconds: float = 1.5

## Uyarı veren düşman (Zehirci, İyileştirici, Hücumcu, Alan büyücüsü) bu kadar metre daha yakınmış gibi sayılır, önce o ölsün.
@export_range(0.0, 20.0, 0.5, "suffix:m") var effect_giver_bonus: float = 5.0

@export_group("Kalkanlı ve İyileştirici (issue #160)")
## Işın atan İyileştirici'ye, uyarı veren düşman payının üstüne bu kadar daha.
@export_range(0.0, 20.0, 0.5, "suffix:m") var healer_cast_bonus: float = 4.0
## Daire dolduran Alan büyücüsü'ne, uyarı veren düşman payının üstüne bu kadar daha.
@export_range(0.0, 20.0, 0.5, "suffix:m") var mage_cast_bonus: float = 2.0
## Kalkanın önünde kalan bot, yanına geçmeyi en fazla bu kadar dener. Sonra önden vurur.
@export_range(0.0, 10.0, 0.5, "suffix:s") var flank_seconds: float = 3.0
## Vazgeçince yeniden denemeden önce.
@export_range(0.0, 30.0, 0.5, "suffix:s") var flank_rest: float = 4.0

@export_group("Diziliş")
## Uzak menzillilerin tankın ne kadar arkasında durduğu.
@export_range(1.0, 12.0, 0.5, "suffix:m") var ranged_depth: float = 6.5
## İyileştiricinin tankın ne kadar arkasında durduğu.
@export_range(1.0, 12.0, 0.5, "suffix:m") var support_depth: float = 3.5
## Aynı sıradaki iki kahramanın arası.
@export_range(1.0, 8.0, 0.1, "suffix:m") var formation_spacing: float = 2.8
## Yerinden bu kadar uzaklaşan bot yerine döner. Küçük olursa sürekli kıpırdanır.
@export_range(0.5, 8.0, 0.1, "suffix:m") var formation_slack: float = 2.0
## Dizilişin her kararda yeni yöne dönme oranı. 1: hemen döner.
@export_range(0.05, 1.0, 0.05) var formation_turn: float = 0.25

@export_group("Ortak hedef")
## Ortak hedef en az bu kadar süre değişmez (ölürse hemen değişir).
@export_range(0.0, 10.0, 0.1, "suffix:s") var target_hold: float = 1.5
## Yakın dövüş botu ortak hedefi bu kadar metre daha yakınmış gibi görür.
@export_range(0.0, 20.0, 0.5, "suffix:m") var shared_bonus: float = 6.0
## Yol düşmana en az bu kadar yaklaşmıyorsa ona ulaşılamaz sayılır.
@export_range(0.5, 10.0, 0.5, "suffix:m") var reach_tolerance: float = 2.0
## Boss dövüşünde bu kadar yakına gelen normal düşman önce temizlenir.
@export_range(0.0, 15.0, 0.5, "suffix:m") var add_radius: float = 5.0

@export_group("Arka sırayı koruma")
## Uzak menzilli müttefikin bu kadar dibine gelen düşmanı bir yakın dövüşçü üstüne alır.
@export_range(0.5, 10.0, 0.5, "suffix:m") var guard_radius: float = 3.0
## Yakın dövüşçü en fazla bu kadar uzaktan yardıma gider.
@export_range(1.0, 30.0, 0.5, "suffix:m") var guard_reach: float = 15.0

@export_group("Kâğıtlı goblinler")
## Tank, meydan okumayı arka sırayı kovalayan en az bu kadar goblin menzildeyken kullanır (issue #147).
## Başkasına giden Şef tek başına yeter.
@export_range(1, 20) var taunt_min_chasers: int = 2
## Kovalanan uzak menzilli bot, öndeki kahramanın bu kadar arkasına kaçar. Goblin en yakına gittiği için kısa
## olursa onu bırakmaz.
@export_range(1.0, 12.0, 0.5, "suffix:m") var cover_depth: float = 4.0

@export_group("Uzakta takılan düşman")
## Bu kadar ya da daha az düşman kaldıysa ve hiçbiri yakında değilse, far_wait sonra parti gidip bulur.
@export_range(1, 20) var far_count: int = 3
@export_range(0.0, 30.0, 0.5, "suffix:s") var far_wait: float = 4.0

@export_group("Kaldırma")
## Düşenin çevresinde bu kadar düşman varsa önce orası temizlenir, sadece destek içeri girer. Boss sayılmaz.
@export_range(1, 20) var crowd_count: int = 3
@export_range(1.0, 15.0, 0.5, "suffix:m") var crowd_radius: float = 5.0
## Destek düşene bu kadar yakınsa, daha yakında başka bot olsa da o gider.
@export_range(0.0, 40.0, 0.5, "suffix:m") var support_rescue_distance: float = 12.0

@export_group("Geri çekilme")
## Canı bu oranın altına inen bot çekilir ve kaldırmada "güvenli" sayılmaz.
@export_range(0.0, 1.0, 0.05) var retreat_health: float = 0.3
## Canı bu oranı geçince savaşa döner.
@export_range(0.0, 1.0, 0.05) var return_health: float = 0.5
## Canı dolmasa da en fazla bu kadar çekilir.
@export_range(0.0, 60.0, 0.5, "suffix:s") var retreat_seconds: float = 6.0
## Çekilme bittikten sonra yeniden çekilmeden önce en az bu kadar savaşır.
@export_range(0.0, 60.0, 0.5, "suffix:s") var retreat_cooldown: float = 12.0
## Partinin ortasından düşmanın tersine bu kadar geri.
@export_range(1.0, 15.0, 0.5, "suffix:m") var retreat_distance: float = 6.0

@export_group("Destek yetenekleri")
## Tek hedefli iyileştirme, canı bu oranın altındakine atılır.
@export_range(0.0, 1.0, 0.05) var heal_health: float = 0.8
## Kalkan, canı bu oranın altındakine ya da baskı altındakine atılır.
@export_range(0.0, 1.0, 0.05) var shield_health: float = 0.6
## Dibinde bu kadar düşman olan müttefik baskı altındadır.
@export_range(1, 20) var pressure_count: int = 3
@export_range(0.5, 10.0, 0.5, "suffix:m") var pressure_radius: float = 3.0
## İyileştirme alanı: canı bu oranın altında en az zone_count müttefik ya da düşmek üzere olan biri varken.
@export_range(0.0, 1.0, 0.05) var zone_health: float = 0.5
@export_range(1, 5) var zone_count: int = 2
@export_range(0.0, 1.0, 0.05) var critical_health: float = 0.25

static var _tuning: BotTuning


static func get_tuning() -> BotTuning:
	if _tuning == null:
		_tuning = load(PATH) as BotTuning
	return _tuning
