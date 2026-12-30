class_name HitSound
extends RefCounted
## Bir isabetin tek vuruş sesi (issue #177). Vuran, hasarı vermeden önce türü yazar (swap), sonra eskisini
## geri koyar; CombatLog.swap_source ile aynı yöntem. Sadece sesi seçer: hasara, zara ve dengeye dokunmaz.
##
## Ağ notu: tür sunucuda yazılır. İstemciye düşmanın zaten giden "vurulma" animasyon mesajındaki
## sayıyla gider (get_code), ses için ayrı RPC yoktur.

enum Kind {
	DEFAULT,  ## Yetenek, büyü, düşman vuruşu: eski ortak ses.
	SWING,    ## Kahramanın savurması: sesini Player._play_impact_feedback çalar, burada susulur.
	SWORD,    ## Barok'un savurma dışındaki kılıç isabeti (Yarma).
	HEAVY,    ## Korgath'ınki.
	ARROW,    ## Veyra'nın normal oku.
	TICK,     ## Yanma ve alan hasarının tekrarı: vuruş sesi yok.
	BLOCKED,  ## Kalkanlı'nın kalkanına gelen (issue #160).
}

const DEFAULT_DB: float = -9.0
const PEER_MASK: int = 0xFFFFFFFF
const KIND_SHIFT: int = 32
const KIND_MASK: int = 0xFF
const FATAL_FLAG: int = 1 << 40

static var kind: Kind = Kind.DEFAULT


## Yeni türü yazar, eskisini döner. İş bitince dönen değerle tekrar çağır.
static func swap(new_kind: Kind) -> Kind:
	var previous: Kind = kind
	kind = new_kind
	return previous


## Sunucuda, hasar anında: vuran oyuncunun ağ kimliği (bot ve düşmanda 0), tür ve öldürdü mü, tek sayıda.
static func get_code(is_fatal: bool) -> int:
	var hero := CombatLog.source as Player
	var peer: int = 0 if hero == null or hero.is_bot() else hero.get_multiplayer_authority()
	return peer | (kind << KIND_SHIFT) | (FATAL_FLAG if is_fatal else 0)


static func get_kind(code: int) -> Kind:
	return ((code >> KIND_SHIFT) & KIND_MASK) as Kind


static func is_fatal(code: int) -> bool:
	return code & FATAL_FLAG != 0


## Her bilgisayarda çalışır: isabetin sesini çalar.
static func play(code: int, at: Vector3, local_peer: int) -> void:
	var is_own: bool = code & PEER_MASK == local_peer
	var volume: float = 0.0 if is_own else SfxLibrary.OTHERS_DB
	match get_kind(code):
		Kind.DEFAULT:
			AudioManager.play_combat("melee_hit", at, DEFAULT_DB, 1.0, is_own)
		Kind.SWORD:
			AudioManager.play_combat("sword_hit", at, volume, 1.0, is_own)
		Kind.HEAVY:
			AudioManager.play_combat("heavy_hit", at, volume, 1.0, is_own)
		Kind.ARROW:
			AudioManager.play_combat("arrow_hit", at, volume, 1.0, is_own)
		Kind.BLOCKED:
			AudioManager.play_combat("sword_hit", at, volume, 1.4, is_own)
