# 0005: Co-op bağlantısı (Host / Katıl) ve oyuncuların eşitlenmesi

- **Durum:** Kabul edildi (SedatAyass, 2026-12-15)
- **Tarih:** 2026-12-15
- **İlgili karar:** [0001-motor-ag-ve-platform.md](0001-motor-ag-ve-platform.md) (sunucu yetkili host-client, ENet)
- **İlgili iş:** #57

## Bağlam
0001'e göre oyun sunucu yetkili host-client modeliyle çalışır ve tek oyunculu mod istemcisi olmayan bir host'tur (`OfflineMultiplayerPeer`). Kod buna göre yazıldı: can, hasar, düşman doğması ve eşya `multiplayer.is_server()` ile sadece sunucuda hesaplanıyor; `player.gd` girdileri `_request_*` RPC'leriyle sunucuya gönderiyor ve emri yalnızca oyuncunun sahibi (`get_multiplayer_authority()`) verebiliyor. #40 (PR #56) ile Veyra'nın animasyon ve ok olayları da istemcilere gidiyor.

Ama gerçek bir bağlantı yok:
- Ana menüde HOST ve KATIL butonları "YAKINDA" olarak kapalı.
- Her harita tek bir `Player` düğümüyle kurulu. Kamera, HUD, hikâye, görevler ve bölüm geçişleri bu tek oyuncuya bağlı (`arena_map.gd`, `campaign_act1..3.gd`).
- Konum, can, mana gibi değerler istemcilere eşitlenmiyor. Sonradan doğan düşmanlar (dalga yöneticisi, horde spawner) istemcide hiç görünmüyor.

## Önerilen karar
1. **İlk co-op modu: Arena.** Co-op ilk olarak `arena_map` (dalga savunması) üzerinde yapılır. Sefer (Bölüm I-III) şimdilik tek oyunculu kalır: diyaloglar, ahlaki seçimler, görevler ve bölüm geçişleri iki oyunculu düşünülmeden yazılmış; onları co-op yapmak ayrı bir karardır. Eski `Hero` sistemi (`test_map`, `bridge_01`) co-op'a alınmaz.
2. **Kahraman sistemi: Kağan'ın `Player` + `StylizedRig` sistemi.** Arena bu sistemi kullanıyor ve girdi RPC'leri hazır.
3. **Bağlantı: ENet, varsayılan port 7777, en fazla 4 oyuncu.**
   - HOST: ENet sunucusu açılır, Arena yüklenir.
   - KATIL: menüde IP adresi yazılır (boşsa `127.0.0.1`), host'a bağlanılır. Bağlanınca host hangi haritanın yüklü olduğunu RPC ile söyler, istemci aynı sahneyi yükler.
   - Bağlantı koparsa (host çıkarsa) istemci ana menüye döner ve bir uyarı görür. İstemci çıkarsa host'ta o oyuncunun kahramanı silinir.
   - İnternet üzerinden oynamak için host'un port yönlendirmesi gerekir. Steam / relay ileride ayrı karar (0001).
4. **Oyuncular: her bağlanan için bir kahraman, `MultiplayerSpawner` ile.**
   - Haritadaki mevcut `Player` düğümü host'un (peer 1) kahramanı olarak kalır, tek oyunculu mod değişmez.
   - İstemcilerin kahramanları `Players` düğümü altına, adı peer id olacak şekilde (`Player_<id>`) doğar. `MultiplayerSpawner` bunları istemcilerde de oluşturur.
   - Her kahramanın yetkisi (`set_multiplayer_authority`) sahibinin peer id'sidir. Sahibi girdiyi okur ve `_request_*` RPC'leriyle sunucuya gönderir; hesap yine sunucuda yapılır.
   - Her bilgisayarda kamera ve HUD sadece o bilgisayarın kendi kahramanına bağlanır.
5. **Eşitleme: `MultiplayerSynchronizer`.**
   - Kahraman: konum, `rotation.y`, seçili kahraman (`hero id`), can, mana, seviye, ölü mü.
   - Düşman: konum, `rotation.y`, can, ölü mü. Düşman kabı (`Enemies`) bir `MultiplayerSpawner` ile izlenir, böylece dalga ve horde düşmanları istemcide de doğar.
   - Eşitleme sunucudan istemciye tek yönlüdür. İstemci sadece girdi gönderir.
6. **Görüntü olayları (animasyon, vuruş efekti, yetenek görüntüsü): #40'taki gibi RPC.** Sunucu olayı `call_remote` RPC ile yayar, istemci sadece görüntüsünü oynatır. RPC sadece sunucudan (peer 1) gelirse kabul edilir. `StylizedRig` (Barok, Solarion) için de aynısı yapılır.
7. **İş sırası (her biri ayrı PR):**
   1. Bu karar kaydı.
   2. Bağlantı ve menü: HOST / KATIL, IP kutusu, harita yükleme, kopunca menüye dönüş.
   3. Oyuncular: kahraman doğması, yetki, konum/can eşitleme, kamera ve HUD.
   4. Düşmanlar: düşman doğması ve eşitleme (dalga yöneticisi, horde spawner).
   5. `StylizedRig` animasyon ve yetenek görüntüleri istemcide.

## Sonuçlar
- Tek oyunculu mod aynı kalır: host, istemcisi olmayan sunucudur ve haritadaki `Player` onun kahramanıdır.
- `arena_map.gd`, `wave_manager.gd`, `horde_spawner.gd`, `player.gd`, `enemy.gd`, `main_menu.gd` ve ilgili sahneler değişecek. Bu dosyalarda çalışan başka biri varsa önce konuşulmalı (çakışma kontrolü).
- Sefer co-op olmadığı için "Co-op'ta sefer" isteği gelirse yeni bir karar kaydı gerekir.
- Arena'nın "dalga bitti / kaybettin" mantığı birden çok oyuncuya göre güncellenmeli (ör. herkes ölünce kaybedilir).
- İki bilgisayarla deneme şart; ek olarak tek işlemde iki harita ile sahte co-op testi kullanılabilir (PR #56'daki yöntem).

## Değerlendirilen alternatifler
- **Önce seferi co-op yapmak:** Hikâye, diyalog seçimleri ve bölüm geçişleri iki oyuncu için yeniden tasarlanmalı. Çok daha büyük iş, ilk adım olarak riskli.
- **Elle RPC ile eşitleme (Synchronizer yerine):** Daha esnek ama çok daha fazla kod ve hata riski. Godot'nun hazır düğümleri yeni başlayanlar için daha anlaşılır.
- **Steam / relay ile bağlantı:** Port yönlendirme gerektirmez ama Steamworks kurulumu ve ek eklenti gerekir. 0001'de "ileride" denmişti, ayrı karar.
