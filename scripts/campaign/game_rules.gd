class_name GameRules
extends RefCounted
## Oyun başında seçilen kurallar (issue #85). Tek yer burasıdır: şimdi F2 paneli değiştirir,
## ileride oyun başı ekranı aynı değişkeni yazar.
##
## Ağ notu: sadece sunucudaki (host) değer geçerlidir. İstemciye sonucu MissionState bildirir.

enum DeathMode {
	NORMAL, ## Ölen XP ve altın kaybeder, görev sonunda geri döner
	HARDCORE, ## Ölüm kalıcı, görev sonunda yeni karakter seçilir
}

const DEATH_MODE_NAMES: PackedStringArray = ["Normal", "Hardcore"]

static var death_mode: DeathMode = DeathMode.NORMAL
