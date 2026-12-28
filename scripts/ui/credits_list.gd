class_name CreditsList
extends RefCounted
## Jenerik ekranında görünen yazıların listesi (scenes/ui/credits.tscn bunu okur).
##
## Yeni bir varlık (model, animasyon, ses, doku, font) eklenince sadece bu liste
## güncellenir. Sahneye veya başka koda dokunmak gerekmez.
##   - Yeni bölüm: SECTIONS listesine {"title": ..., "entries": [...]} ekle.
##   - Yeni satır: ilgili bölümün "entries" listesine ["Ana yazı", "Açıklama"] ekle.
##     Açıklama gerekmiyorsa "" bırak.
## Lisansı kaynak belirtmeyi zorunlu kılan varlıklar (ör. CC BY 4.0) mutlaka buraya yazılmalı.
## Ayrıntılı kaynak bilgisi varlığın yanındaki CREDITS.md dosyasındadır
## (ör. assets/heroes/veyra/model/CREDITS.md, assets/CREDITS_CC0.md).
##
## En alttaki Godot lisans metnini CreditsScreen kendisi ekler.

const SECTIONS: Array = [
	{
		"title": "Geliştirme ekibi: HDMKY-BROS",
		"entries": [
			["SedatAyass", ""],
			["ztrkkgn", ""],
			["TuncaG", ""],
		],
	},
	{
		"title": "Kahraman 3D modelleri (CC BY 4.0)",
		"entries": [
			["Veyra 3D model: Meshy (meshy.ai), CC BY 4.0", "Ekibin hazırladığı görselden üretildi. Adobe Mixamo ile iskelet ve animasyon eklendi."],
			["Barok 3D model: Meshy (meshy.ai), CC BY 4.0", "Ekibin hazırladığı görselden üretildi. Adobe Mixamo ile iskelet ve animasyon eklendi."],
			["Solarion 3D model: Meshy (meshy.ai), CC BY 4.0", "Ekibin hazırladığı görselden üretildi. Adobe Mixamo ile iskelet ve animasyon eklendi."],
			["Aelira 3D model: Meshy (meshy.ai), CC BY 4.0", "Ekibin hazırladığı görselden üretildi. Adobe Mixamo ile iskelet ve animasyon eklendi."],
			["Korgath 3D model: Meshy (meshy.ai), CC BY 4.0", "Ekibin hazırladığı görselden üretildi. Adobe Mixamo ile iskelet ve animasyon eklendi."],
			["Lisans metni: creativecommons.org/licenses/by/4.0", ""],
		],
	},
	{
		"title": "Animasyonlar",
		"entries": [
			["Adobe Mixamo (mixamo.com)", "Pro Longbow Pack (Veyra), Pro Sword and Shield Pack (Barok), Pro Magic Pack (Solarion), silahsız dövüş ve Mutant hareketleri (Korgath), büyü ve destek hareketleri (Aelira)"],
		],
	},
	{
		"title": "Ücretsiz varlıklar (CC0, kamu malı)",
		"entries": [
			["Quaternius (quaternius.com)", "Karakter, hayvan, canavar, köy, zindan ve orman modelleri"],
			["KayKit / Kay Lousberg (kaylousberg.itch.io)", "İskelet düşman modelleri"],
			["Poly Haven (polyhaven.com)", "Taş zemin ve taş duvar dokuları"],
			["Cairnfall Public CC0 Audio/Texture Pack", "Yosun dokuları, müzikler ve savaş ses efektleri"],
			["qubodup, Independent.nu, StarNinjas, rubberduck, Vehicle (opengameart.org)", "Silah, vuruş, ıska ve goblin sesleri"],
		],
	},
]
