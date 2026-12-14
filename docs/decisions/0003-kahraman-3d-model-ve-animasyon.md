# 0003: Kahramanlar iskeletli 3D model ve animasyonla gösterilir

- **Durum:** Öneri (ekip onayı bekleniyor)
- **Tarih:** 2026-12-13
- **Karar verenler:** SedatAyass (öneren), TuncaG (onay)

## Bağlam
Veyra ilk olarak tek bir 2D resimle (Sprite3D) oyuna girdi. Resim esnetilip eğilerek canlandırıldı, ama yürüme, yay germe ve ok bırakma gibi gerçek hareketler tek resimle yapılamıyor.
Hedef Dota 2 tarzı hareket: karakter gittiği yöne döner, adım atar, yayı gerer, oku bırakır, büyü yapar, ölür. Dota bunu iskeletli (rigged) 3D modellerle yapar.
Veyra'nın kendi 3D modeli henüz yok.

## Karar
1. **Kahramanlar iskeletli 3D modelle gösterilir (glTF/GLB).** Modeller ve animasyonlar `assets/heroes/` altında Git LFS ile tutulur.
2. **`HeroModel` bileşeni** (`scripts/heroes/hero_model.gd`) kahramanın alt düğümüdür. Şunları yapar:
   - modeli yükler, animasyon dosyalarını birleştirir, silahı ilgili kemiğe takar;
   - duruma göre animasyon seçer: boşta, yürüme/koşu, yay germe, ok bırakma, yetenek, ölüm.
   Hangi animasyonun hangi durumda oynayacağı Inspector'dan ad olarak girilir. Model değişince kod değişmez.
3. **2D resim yedek olarak kalır.** `HeroModel` yoksa ya da model yüklenemezse kahraman eski 2D resmi gösterir (`HeroAnimator`). Resim de yoksa kapsül görünür.
4. **Geçici model: KayKit (CC0).** Veyra'nın kendi modeli gelene kadar Kay Lousberg'in ücretsiz KayKit paketlerinden "Ranger" karakteri ve "Rig_Medium" animasyonları kullanılır.
   - Dosyalar `assets/heroes/kaykit/` altındadır; lisans dosyaları da yanındadır.
   - Lisans CC0'dır: ticari kullanım serbest, isim vermek zorunlu değil.
   - Aynı paketteki Knight ve Mage karakterleri, Tank ve Büyücü sınıfları için de aynı animasyonlarla kullanılabilir.
   - **Güncelleme (2026-12-14):** Veyra kendi modeline geçti (#36), yay ve ok koddan çiziliyor (#41). KayKit kahraman dosyaları (`assets/heroes/kaykit/`) kullanılmadığı için #39 ile depodan kaldırıldı. Düşmanların KayKit iskeletleri bundan etkilenmez.
5. **Uzaktan saldırı iki aşamalıdır (Dota'daki "attack point"):**
   - Önce yay gerilir (`RangedAttack.attack_point`, varsayılan 0.4 sn). Bu sırada yürümek saldırıyı iptal eder.
   - Sonra ok bırakılır. Hasar ok hedefe değince verilir.
   - Saldırı hızı toplam süreyi belirlemeye devam eder.
   - Hesap yine sadece sunucuda yapılır (0001).

## Sonuçlar
- Veyra artık KayKit okçusu görünümünde. Portre, ikonlar ve HUD görselleri Veyra'nın kendisi olarak kalır.
- Veyra'nın kendi modeli gelince `veyra.tscn` içindeki `HeroModel` düğümüne yeni model ve animasyon dosyaları girilir.
  - Model başka bir iskelet kullanıyorsa (ör. Mixamo'dan gelen "mixamorig" kemikleri), KayKit animasyonları ona doğrudan uymaz.
  - O durumda ya animasyonlar da aynı kaynaktan (Mixamo) alınır, ya da Godot'nun içe aktarmadaki iskelet eşleme (retarget) özelliği kullanılır. Bu, model geldiğinde ayrıca değerlendirilir.
- Saldırının iki aşamalı olması oyun dengesini değiştirir: kaçan düşmana ok yine gider, ama ok bırakılmadan yürürsen saldırı boşa gider (Dota gibi).
- Ok görüntüsü ve animasyonlar şimdilik sadece sunucuda tetikleniyor. Co-op işinde istemcilere iletilmesi gerekecek (0001).

## Değerlendirilen alternatifler
- **2D kare kare animasyon (sprite sheet):** Her yön için ayrı çizim gerekir (8 yön x ~30 kare). Üretmesi çok zor ve Dota'daki gibi yön dönüşü vermez.
- **Tek resmi esnetip eğmek (`HeroAnimator`):** Yapıldı, canlılık veriyor ama gerçek hareket değil. Yedek olarak kaldı.
- **Quaternius Universal Animation Library (CC0):** Çok animasyonu var ama ücretsiz sürümde yay animasyonu yok.
