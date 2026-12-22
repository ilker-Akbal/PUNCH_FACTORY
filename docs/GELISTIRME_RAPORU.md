# PUNCH FACTORY 5.2 · iOS 1.0.0 (5) · 22 Aralık 2026

**Build 5 sonrası iPhone düzeltmeleri ve hızlı CI.** TestFlight’taki [Build 5](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50914046426) ve çalışan sunucular değişmedi. Temel kaynak `74ef9da`. İki yamanın dosya özetleri doğrulandı.

## Doğrulama seçimi

Normal gönderim otomatik `fast` çalıştırır. Godot, Xcode simülatör derlemesi ve paketin yaş denetimini kapsar. Tek cihaz kontrolü için `iphone-tr`, cihaz ve dil karşılaştırması için `full` seçilir. Onaylı TestFlight tesliminde aynı kaynakla iki cihazın TR/EN doğrulaması, imzasız arm64, Keychain, Apple envanteri ve imza denetimleri zorunlu. Önceden ayrı bir tam tur gerekmez.

Windows’ta 87 iOS araç testinden 86’sı geçti. macOS’a bırakılan Bash kontrolünün koşulları Git Bash ile ayrıca denendi. 15 komut bloğu ve 14 kabul veya ret senaryosu geçti. Önceki altı başarılı otomatik işin kuyruk hariç medyanı 80 dk 7,5 sn.

Faz 1–7 kapsamında çekirdek oyun, kesim ve döndürme, fabrika, modlar, erişilebilirlik, 300 bölüm ve mağaza korundu. Bölüm verisi aynı. Build 4 göçü, yaş seçimi, altı ürün, tekrar satın alma, dokuz dünya, 36 yükseltme, 41/81 öğreticileri, ses ve titreşim için önceki iPhone değerlendirmesi geçerli.

## Düzeltilen davranışlar

- **Apple ve Google.** Yerel Cloudflare `workerd` ortamında Build 5, `redirect: "error"` nedeniyle Firebase anahtarlarını istemeden 403 verdi. Yönlendirme takibi kapatıldı ve 3xx yanıtları reddediliyor. Godot HTTPRequest ile her iki yapay oturum 200 döndü. Cüzdan ve kayıt geldi. Teşhis yalnız sağlayıcı, Firebase, HTTP, D1 veya kayıt aşamasını, hata sınıfını ve durum kodunu gösteriyor.
- **Hesap silme.** Oyun içinde yeniden doğrulama ve son onay gerekiyor. Apple bağlantısı varsa yetki iptal ediliyor. Firebase silindikten sonra D1 kesilirse durum sorgusu veya zamanlanmış temizlik devam ediyor. Eksik Firebase onayında başarı gösterilmiyor. Hesap önbelleği ayrıldı. Misafir kaydı korunuyor. İşlem özetleri 180 gün, eski oturum engeli 24 saat.
- **Reklamlar.** TestFlight’ta yetişkin seçimi, UMP izni, SDK hazırlığı ve doğrulanmış sandbox ile yalnız [Google test birimleri](https://developers.google.com/admob/ios/test-ads) kullanılıyor. Üç banner alanı, yükleme süresi ve yükseklik sınırı kontrol ediliyor. 300 Jeton, 1 Elmas, 1 İpucu, iki ayrı Geri Alma ve günlük bonus toplam altı hak. Geri sayım, dört farklı ilk bitiriş ve 120 saniye aralığı korundu. Ödüller yalnız deneme kaydına yazılıyor. Üretimde imzalı SSV gerekiyor.
- **Fabrika ve mağaza.** 5.700 ve 8.400 Jetonluk yatırımlar 12 ve 16 işlemi bir kez karşıladı. “0 Jeton” yanında mahsup tutarı okunuyor. Yeni oyuncu 300 Jeton ödedi. TR/EN üretim mağazasında deneme metni yok.

## Kanıtlar ve yayın öncesi

Kaynakları eşleşen **12.267 Godot 4.7.2 kontrolü** ve **19 Worker testi** için mevcut kanıtlar kullanıldı. Swift sözdizimi denetlendi. Kimlikler, sağlayıcılar ve reklam olayları yapaydı. D1 kesintisi, tekrar açılış ve çift ödül sınandı. Bir ara çalışmada Godot başsız görüntü sürücüsü doku hatası bildirdi. Son iki sürüm kontrolünde tekrarlanmadı. Kanıtlar `build/b52/local-iphone-fixes/` altında. Önceki Windows ve Android paketleri `build/b52/final52/release-pack/packages/` altında.

Onay sonrasında önce Sandbox D1 şeması ve Worker güncellenmeli. Ardından Xcode derlemesi, iPhone’da sağlayıcı dönüşleri, UMP, resmî test reklamları ve yalnız silinmek üzere ayrılmış hesapla kurtarma doğrulanmalı. İki ortam aynı Firebase projesini kullanıyor. Bölge ve izleme beyanı incelemesi açık. Worker dağıtımı, yeni yükleme, canlı reklam, ödeme ve yayın yapılmadı.
