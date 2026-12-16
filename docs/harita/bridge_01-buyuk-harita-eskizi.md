# bridge_01: Büyük Harita Eskizi (v5, kervan baskını)

![Kroki](bridge_01-buyuk-harita-eskizi.png)

> Kaba bir kroki. Sayılar yaklaşık, oynayınca değişecek. Bu belge **spoilersız** yazıldı,
> yani istenirse oyun deposuna (public) da konabilir.

## 1. Kısa özet

Oyuncular bir kervanla yolculuk eden askerler. Kervan, normal çetelerden büyük bir **goblin baskınına** uğruyor.
Aynı anda yanık kraterlerden **güneş yaratıkları** çıkmaya başlıyor. Yaratıklar goblinlere benziyor ama üstlerinde yanık izleri var.
Goblinler ile güneş yaratıkları yer yer **birbiriyle de savaşıyor**. Oyuncu bu kaosta neler olduğunu tam anlamıyor.

Kervandaki diğer askerler sivillerin bir kısmını toplayıp Kral Yolu'ndan ilerliyor ve dağ geçidinin (J) ağzını tutuyor.
Oyuncuların ilk görevi: **etrafa dağılmış sivilleri bulup geçidin ağzına, askerlere yollamak.** Son grup geçince goblinler sırttan
kaya yuvarlayıp yolu kapatıyor. Askerler sivillerle yola devam ediyor, oyuncular bu yakada kalıyor.
**Bu andan sonra askerlerle bağlantı tamamen kopar:** parti (ya da tek oyuncu) bölüm sonuna kadar yalnızdır.
Başka yol ararken dik bir patika buluyorlar, zirveye tırmanıyorlar. Zirveden bakınca kuzeydoğuda, aşağıda bir şey seçiliyor:
**gizemli bir mağara.**

## 2. Büyüklük ve süre

- **Öneri: yaklaşık 480 × 320 m.** Bugünkü harita 180 × 100 m. Bu, alan olarak yaklaşık **8,5 kat** büyüme.
- Hedef süre **10-15 dakika**. Sivil kurtarma ~6-7 dk, yol arama ~2 dk, tırmanış ve mağara savunması ~3 dk, mağara içi ~1-2 dk.
- Önce kahramanın gerçek yürüme hızını ölçün. Hesap saniyede ~5 m varsayımıyla yapıldı.

## 3. Bölgeler (krokideki harfler)

| | Bölge | Ne var | Hazır asset |
|---|---|---|---|
| A | Kervan | Kral Yolu'nda dizilmiş, kimi devrik kimi yanan arabalar. Baskın burada başlar, 6 sivil | araba, sandık, varil, meşale |
| B | Yanık orman | Kraterler, kül, 2 sivil | orman (koyu renk) |
| C | Terk edilmiş çiftlik | Evler, ambar, çit, 4 sivil saklanıyor | köy evleri, çit, varil |
| D | Eski savaş alanı | Kemikler, kafatasları, 2 sivil | kafatası, kemik, heykel, sütun |
| E | Değirmen | Uzaktan görünen işaret, 3 sivil | değirmen |
| F | Yol hanı + köprü başı | Kırık savaş anıtı, sivillerin buluştuğu yol | han, heykel |
| G | Balıkçı iskelesi | 3 sivil | çit, varil, sandık |
| H | Goblin baskın kampı / kurt inleri | Goblinlerin geldiği yer, iyi loot, isteğe bağlı | kurt, kemik, sandık |
| I | Geçit önü meydanı | Köprü ile J geçidi arasındaki açık alan. Siviller buradan geçide yönlendirilir, "arkayı tutun" dalgası burada | çit, sandık, meşale |
| J | Dağ geçidi | Doğudaki dağ sırasını kesen tek geçit. Kral Yolu ~20 m genişliğindeki bu geçitten doğuya, harita dışına çıkar. Kayalar burayı tamamen kapatır | kayalar |
| K | Goblin mevzisi | Geçidin hemen üstünde, kuzey dağın yamacında goblin kampı | çit, sandık, meşale |
| L | Dağ eteği | Sarp kaya yüzü, sahte girintiler, başka yol arama alanı | kayalar |
| M | Dik tırmanış patikası | Gizli başlangıç (kuzeybatı yamaç), zikzak, dar çıkıntılar, zirveye çıkar | kayalar, ip/tahta (basit kutu) |
| N | Zirve | Manzara noktası. Buradan kuzeydoğuya bakınca aşağıda mağara ağzı görünür | kayalar |
| O | Gizemli mağara | Haritanın kuzeydoğu köşesi, zirvenin altında bir çıkıntı. Kral Yolu'ndan çok uzak, yoldan görünmez. Zirveden kısa bir inişle varılır. Mağara ağzı (son savunma) ve içi (loot) | kayalar, sandık, kafatası, meşale |
| — | Doğu dağ sırası | Haritanın doğu kenarı boyunca kuzeyden güneye uzanan dağlar: kuzeyde büyük dağ (zirve, mağara), güneyde ikinci bir dağ kütlesi. Batıya bakan yüzleri sarp | kayalar |
| — | Askerlerin tarafı | Geçidin kayalardan sonraki kısmı ve dağ sırasının ötesi. Oyuncu için **erişilemez** | — |

Goblin ve güneş yaratığı modelleri sonra yapılacak. O zamana kadar renkli kapsüller yeterli
(örneğin goblin yeşil, güneş yaratığı turuncu-kırmızı).

## 4. Görevler

### Görev 1: Sivilleri kurtar (~6-7 dk)
- Haritaya dağılmış **20 sivil** var. Gruplar halinde saklanıyorlar: kervanda 6, çiftlikte 4, değirmende 3, iskelede 3, savaş alanında 2, yanık ormanda 2.
- Oyuncu bir grubun yanına gelince grup onu takip eder. Ya da oyuncu onlara yön gösterir: "şu patikadan, köprüye doğru koşun".
- Siviller geçidin ağzındaki **güvenli bölgeye** girince **kurtarılmış** sayılır ve geçidin içinden **kayaların öbür tarafındaki toplanma noktasına** yürür.

### Geçit düzeni (batıdan doğuya, önemli)
1. **Geçit önü meydanı (I):** oyuncuların savaştığı açık alan.
2. **Geçit ağzı:** birkaç asker ve küçük bir barikat. Burada **güvenli bölge** alanı ve **PlayerBlockZone** var.
   Sivil bu alana girince kurtarılır. Oyuncu geçemez, asker "Diğerlerini kurtarmalısın!" der.
3. **Kaya hattı (RockfallTrigger):** geçidin içinde, PlayerBlockZone'un hemen doğusunda. Kayalar buraya düşer.
4. **Toplanma noktası (askerlerin tarafı):** kaya hattının doğusunda, geçidin içinde ya da çıkışında.
   Kurtarılan siviller ve askerler burada toplanır. Kayalar düşünce bu taraf tamamen ayrılır.
- Yani kurtarılan siviller **hiçbir zaman** kaya hattının batısında beklemez.
- Ekranda sayaç: `Kurtarılan: 12/20   Ölen: 3/10`. **10'dan fazla sivil ölürse görev kaybedilir.**
- Hem goblinler hem güneş yaratıkları sivillere saldırır. Oyuncunun işi hem eskort hem savunma (Diablo + Dota + horde).
- Kurtarılan sivil sayısı ileride ödüle bağlanabilir (örneğin hepsi kurtulursa ekstra loot).

### Görev 2: Yol kapandı (~2 dk)
- Siviller tamamlanınca geçit ağzındaki askerler de toplanma noktasına çekilir.
  Oyunculara "arkayı tutun" denir ve geçit önü meydanında (I) kısa bir dalga gelir.
- Askerler ve siviller geçitten geçince goblinler mevziden (K) **kaya yuvarlar**, geçit tamamen kapanır.
- Oyuncu dağ eteğinde (L) başka yol arar. İpuçları: üst üste dizilmiş taşlar, kayaya çakılı eski ipler, yukarı kaçan hayvanlar.
  Sahte girintilerden biri dik patikaya (M) açılır.

### Sivil kurtarma sırasında askerlerin bölgesine girilmez (önemli kural)
- Görev 1 sürerken oyuncu geçit ağzındaki barikatı geçip geçidin içine ya da askerlerin tarafına girmeye çalışırsa bir asker önünü keser ve
  **"Diğerlerini kurtarmalısın!"** der. Oyuncu meydana geri itilir.
- Yapılışı: barikatın arkasına sadece oyuncuları durduran bir alan (`Area3D` + görünmez duvar) konur. Siviller ve askerler geçebilir, oyuncular geçemez.
  Oyuncu bu alana değince ekranda askerin sözü çıkar.
- Bu kural görev boyunca hep açıktır. Böylece kayalar düştüğünde partiden **hiç kimse** askerlerin tarafında olamaz.

### Kaya düştükten sonra bağlantı kesin kopmalı (önemli kural)
Kaya düştükten sonra oyuncu **hiçbir yoldan** askerlerin tarafına geçememeli. Haritayı yapan kişi şunlara dikkat etmeli:
- **Tek bağlantı dağ geçididir.** Haritanın doğu kenarı boyunca kesintisiz bir **dağ sırası** uzanır (kuzeyde büyük dağ, güneyde ikinci dağ kütlesi).
  Askerlerin tarafına giden tek yol, bu sırayı kesen J'deki dar geçittir. Geçidin iki yanı **sarp, tırmanılamaz** kaya yüzleri.
  Dağ sırası haritanın kuzey kenarından güney kenarına kadar boşluksuz devam etmeli.
- **Dağ yüzleri görünmez duvarla da kapatılsın** (StaticBody3D + CollisionShape). Görsel engel yetmez, fizik engel de olmalı.
- **Navmesh de kopsun.** Kayalar yerleşince navmesh yeniden hesaplanmalı, askerlerin tarafıyla oyuncuların tarafı arasında hiçbir navmesh bağlantısı kalmamalı.
  Böylece sağ tıkla oraya yol bulunamaz.
- **Dağdan aşağı inen yol olmamalı.** Zirveden ve mağara çıkıntısından geçide ya da doğuya inen hiçbir yürünebilir yamaç olmamalı.
  Kuzey dağın güney ve doğu yüzleri sarp kayalık; mağara çıkıntısı çıkmaz bir uç. Güney dağa hiç çıkılamaz.
- **Oyuncu geçitteyse ne olur?** Normalde olamaz, çünkü askerler oyuncuyu geri yolluyor (yukarıdaki kural).
  Yine de güvenlik için: kayalar düştüğü anda kayaların doğusunda bir oyuncu varsa, kayaların batısındaki en yakın güvenli noktaya ışınlanır.
  Kayalar düşünce oyuncuları durduran görünmez duvarın yerini kayalar alır.
- **Co-op:** kaya olayını host başlatır, herkes aynı anda görür. Sonradan katılan oyuncu geçidi kapalı görür.

### Görev 3: Tırman ve mağarayı bul (~4-5 dk)
- Patika zikzak çizer, dar çıkıntılardan geçer. Düşmanlar aşağıdan gelir.
- Patika **zirveye** (N) çıkar. Zirvede mağara yoktur. Oyuncu kuzeydoğuya bakınca aşağıda bir çıkıntıda **bir şey olduğunu** fark eder
  ("aşağıda bir şey var galiba" anı). Burada kamera hafifçe o yöne kayabilir ya da mağara ağzında soluk bir ışık/duman olabilir.
- Zirveden kısa, dar bir inişle **mağaraya** (O) varılır. Mağara haritanın kuzeydoğu köşesinde, Kral Yolu'ndan uzakta ve yoldan görünmüyor.
- Oyuncular mağara ağzını **güneş batana kadar** (~2-3 dk) tutar. Güneş batınca güneş yaratıkları söner.
  Mağaraya girilir, içi aranır, **loot** toplanır (önemli bir eşya da burada olabilir). Bölüm biter.

## 5. Üç taraflı savaş (fraksiyonlar)

| Taraf | Kime saldırır |
|---|---|
| Oyuncular + siviller + askerler | Goblinler, güneş yaratıkları |
| Goblinler | Oyuncular, siviller, güneş yaratıkları |
| Güneş yaratıkları | Herkes (goblinler dahil) |

- Godot'ta her birime bir `faction` (taraf) değeri verilir. Düşman, hedef seçerken "benim tarafımdan olmayan en yakın birim" kuralını kullanır.
- Goblinler ile yaratıkların çarpıştığı anlar özellikle sahnelenebilir: örneğin köprü başında bir goblin grubu ile yaratıklar kavga ediyor.

## 6. Spawn (düşman doğurma) önerisi

1. **Güneş yaratıkları kraterlerden doğar** (turuncu daireler). Sadece oyuncuya yakın (~60 m) kraterler çalışır.
   Düşman, kameranın göremeyeceği yerde (en az ~25 m uzakta) doğar.
2. **Goblinler baskın yönünden gelir** (yeşil oklar): kuzeydeki kamp (H) ve dağdaki mevzi (K). Belli aralıklarla gruplar halinde gelirler.
3. **Oyuncu başına nüfus bütçesi.** "Her oyuncunun çevresinde en fazla N düşman". Oyuncu sayısı arttıkça bütçe artar.
4. **Uzakta kalan düşman silinir.** Tüm oyunculardan ~90 m uzaktaki düşman yok olur, bütçeye geri döner.
5. **Görev olayları dalga çağırır.** Sivil grubu harekete geçince, askerler geçide yürürken ("arkayı tutun"), mağara ağzında.
6. **Gökten alev parçası düşer.** Ara sıra yere bir gölge düşer (uyarı), 2 sn sonra alev parçası iner, geçici bir krater açılır.
7. **Güneş saati.** Bölüm boyunca güneş alçalır. Güneş yüksekken yaratık spawn'u yoğun, batınca hepsi söner. Goblinler gece de kalır.
8. **Co-op:** spawn kararlarını sadece host verir, istemcilere senkronlanır.

## 7. Godot'a ne kadar uygulanabilir?

Hepsi yapılabilir. Kolaydan zora:

| Parça | Zorluk | Not |
|---|---|---|
| Kaya düşmesi olayı | Kolay | `Area3D` tetikler, kayalar düşer, collision açılır, navmesh güncellenir |
| Sayaç ve kaybetme koşulu | Kolay | Basit sayaçlar ve ekranda yazı |
| Loot noktaları | Kolay | `LootSpot` işaret noktaları (aşağıda) |
| Üç taraf (fraksiyon) | Orta | Hedef seçme kuralı değişir; bugünkü düşman koduna eklenir |
| Sivil yapay zekası | Orta | Saklan, takip et, güvenli bölgeye koş, öl ya da kurtul. `NavigationAgent3D` ile |
| Büyük harita performansı | Orta | MultiMesh zaten kullanılıyor; uzak düşmanları silmek önemli |
| Co-op senkronu | Zor | Siviller, düşmanlar, sayaç ve kayalar host'tan istemcilere gitmeli |

## 8. Loot ve inceleme noktası altyapısı

- Haritaya **`LootSpot`** adlı işaret noktaları (Marker3D) eklenir. Krokideki sarı karolar. Toplam ~40-60 tane.
- Ayarları: `tur` (`kucuk_esya`, `sandik`, `kalinti`, `incele`, `gizli`), `tablo` (ödül listesi), `olasilik` (her oyunda dolu olma ihtimali), `bolge`.
- Şimdilik dolu nokta bir kutu gösterir, yanına gelince "E: incele" yazar. Gerçek eşyalar sonra.
- Kervan arabaları da loot noktası olabilir (yanan arabadan kurtarılan eşyalar).
- `bridge_scatter.gd` ağaçları dağıtırken bu noktaların ve sivil noktalarının etrafını boş bırakmalı.

## 9. Issue'ya çevrilebilecek iş listesi

1. **Harita iskeletini büyüt** (480 × 320 m): nehri doğuya kaydır, Kral Yolu, patikalar, dağ, bölge sınırları.
   Doğu dağ sırası, tek dağ geçidi ve geçidin ötesinin erişilemez olması iskelette baştan yer almalı. Mağara kuzeydoğu köşede.
2. **bridge_scatter.gd'ye bölge desteği:** her bölge kendi yoğunluğu ve asset listesiyle.
3. **LootSpot altyapısı.**
4. **Bölge yapıları (greybox):** kervan, çiftlik, savaş alanı, değirmen, han, iskele, barikat, goblin mevzisi, mağara ağzı.
5. **Fraksiyon sistemi:** oyuncu/goblin/güneş yaratığı tarafları ve hedef seçme.
6. **Goblin düşmanı (yer tutucu):** baskın yönünden grup halinde gelme.
7. **Sivil yapay zekası:** saklanma, takip, güvenli bölgeye koşma, ölme.
8. **Görev sistemi temeli:** ekranda görev yazısı, sayaçlar, kazanma/kaybetme.
9. **Görev 1: Sivilleri kurtar** (20 sivil, 10 ölüm sınırı).
10. **Olaya bağlı harita değişikliği:** kaya düşmesi (collision + navmesh + co-op). Bağlantının kesin kopma kuralına uy (bölüm 4).
11. **Görev 2-3:** dik patika, mağara ağzı savunması, mağara içi.
12. **Spawner'ı büyük haritaya uyarla:** krater spawn, yakınlıkla açılma, bütçe, uzaktakini silme.
13. **Güneş saati** ve **gökten düşen alev parçası**.
14. **Sisli minimap.**
15. **Co-op senkronu:** siviller, düşmanlar, sayaç, kayalar, loot.

İlk hafta için öneri: **1, 5 ve 7.** Harita iskeleti, taraflar ve siviller hazır olunca bölümün kalbi oynanabilir hale gelir.
