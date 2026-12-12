# 0001: Motor, ağ modeli ve platform

- **Durum:** Kabul edildi
- **Tarih:** 2026-12-12
- **Karar verenler:** TuncaG

## Bağlam
2 kişiyle başlayan, en fazla 5 kişiye çıkabilecek, deneyim seviyesi farklı bir ekip 3D top-down co-op horde oyunu yapıyor.
Başta Claude Pro dışında para harcanmayacak. Herkes yapay zeka kullanacak. Tek oyunculu ve co-op modlar olacak.

## Karar
1. **Motor: Godot 4 (Forward+ renderer), dil GDScript.** Ücretsiz ve açık kaynak, telif yok. Proje dosyaları metin tabanlı olduğu için Git ile iyi çalışır. GDScript yeni başlayanlar için kolay.
   Ekipte herkes aynı Godot 4 sürümünü kullanır. Sürüm yükseltmek ayrı bir karar kaydıyla yapılır.
2. **Ağ: sunucu yetkili host-client.** Oyunculardan biri host olur ve oyunun doğrusunu (can, hasar, düşmanlar, eşyalar) o hesaplar. Diğerleri sadece girdi gönderir. Tek oyunculu mod, istemcisi olmayan bir host olarak çalışır, böylece iki mod için ayrı kod yazılmaz. Başta Godot'nun dahili ENet bağlantısı kullanılır, Steam ileride değerlendirilir.
3. **Platform: GitHub Free, organizasyon HDMKY-BROS, private depo.** Ücretsiz. Kod GitHub Desktop ile yönetilir. Büyük dosyalar Git LFS ile saklanır.

## Sonuçlar
- Free planda private depoda dal koruması (branch protection) yok. Bu yüzden "main'e doğrudan push yok, her şey PR ile" kuralı bir ekip anlaşmasıdır ve `CONTRIBUTING.md` içinde yazılıdır.
- Git LFS ve GitHub Actions için ücretsiz kotalar sınırlıdır. Büyük ham dosyalar depoya konmaz, Actions kontrolü basit tutulur.
- Sunucu yetkili model başta biraz daha fazla iş gerektirir ama hile ve senkron sorunlarını azaltır.

## Değerlendirilen alternatifler
- Unity / Unreal: daha ağır, lisans koşulları ve büyük ikili dosyalar küçük ekip için zorluk çıkarır.
- Eşler arası (peer-to-peer, herkesin kendi doğrusu): kodlaması ilk başta kolay ama co-op'ta senkron hataları çok olur.
