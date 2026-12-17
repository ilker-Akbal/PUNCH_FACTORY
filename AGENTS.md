# PUNCH FACTORY çalışma talimatları

## Kalıcı kullanıcı tercihleri

- İlk kullanıcı değerlendirmesi alındı; çekirdek oyun, görünüm ve genel deneyim beğenildi. RC2 kaybetme, yardımcı ekonomisi ve fabrika anlatımı geri bildirimlerini uygular. Ara oynama veya test onayı istemeden bağımsız doğrulamaları sürdür.
- Bu ilk geri bildirim bütün oyuncular, pazar veya platformlar için insan doğrulaması değildir. Otomatik testleri insan değerlendirmesi yerine sayma.
- Tek güncel teslim özeti `docs/GELISTIRME_RAPORU.md` dosyasıdır. Her teslimde bu dosyayı yeniden güncelle; uzun raporları sonuna ekleme. En fazla 500 kelime: sürüm/tarih, yedi fazın kısa durumu, tamamlanan işler, gerçek doğrulamalar, paket yolları, sınırlar ve sonraki aşama.
- Ayrı faz/platform/test teslim raporları oluşturma. `docs/FAZ1_RAPORU.md` tarihsel kayıttır. Ham log, JSON, ekran görüntüsü ve manifestler ilgili klasörlerde tutulabilir. Son yanıtta da aynı tek sayfalık özeti kullan.

## Android ortamı

- Her görevde önce üst dizindeki DEV_ANDROID_RULES.md ve yerel ANDROID_ENV.local.md kaydını diskten oku, gerçek yolları doğrula. Tek kalıcı cihaz PunchFactory_Phase1 (API 34, emulator-5570). tools/android.ps1 mevcut cihazı kullanır. Fazlara özel cihaz oluşturma. Ek API testi ayrı kullanıcı onayı gerektirir. Ortak SDK/JDK/Gradle kullan. Korunan verileri sakla, temizlik öncesi sahiplik, etkin süreç, gerçek yol, boyut ve Windows önizlemesini kontrol et.
- Pres kademeleri yalnız kabul edilmiş kesimin görünümünü değiştirir. Otomatik hedef gösterilmez. Mağaza üçer Jeton ve Elmas paketi içerir. Kalıcı Destekçi hakkı Fabrika üzerinden korunur. Yalnız doğrulanıp tekil olarak kalıcılaştırılan işlemleri bitir veya tüket. Satın alınan bakiyeleri ücretsiz ödüllerden ayrı hesapla.

## Proje ve doğrulama

- Mevcut Godot 4.7.2, GDScript, Compatibility renderer, uygulama adı ve kayıt konumunu koru. Gerçek dosyaları incele ve değişiklik öncesi testleri çalıştır.
- Oyun, çözücü, araçlar ve testler aynı FactoryRules kurallarını kullanır. 200 kimlik, sıra ve dokuz ürünün bölüm eşleşmesi korunur. Build 1 sonrası denge çalışmasında eski tarif ve çözüm sabitlemesi kaldırıldı. Tarifler değişebilir. Her değişiklikte çözümleri, tuzakları ve geri alma kanıtını FactoryRules ile yeniden üret. Parmak izi değişen aktif kampanya tahtasını açıklamayla yenile, ilerlemeyi ve hakları koru.
- Kayıt testlerini ayrı konumlarda çalıştır; oyuncunun gerçek kaydını test verisi yapma. Eski paket/kayıt örneklerini göç doğrulaması için koru.
- Aktif masaüstüne fare/klavye otomasyonu yapma. Headless ve projeye özel penceresiz AVD kullan; ADB seri numarasını açıkça belirt. Yalnız görev süreçlerini yönet; host GPU yapılandırmasını başlangıç al.
- Yapılmayan Windows görüntülü, fiziksel cihaz, işitsel kalite, iOS veya performans testlerini tamamlandı gösterme. Eksik macOS/Xcode bağımsız Windows/Android işlerini durdurmaz.
- İstenen fazın kapsamıyla sınırlı kal; ekonomi, mağaza, reklam, satın alma ve ek modları ilgili sonraki fazlara bırak.
- Jetonlar kalıcı üretim araçlarına, sergileme ve sevkiyat kademelerine, odalara ve görünümlere ayrılır. Kalıp geçişi ücretsiz ve başarılı kayıttan sonradır. RC2 kullanıcı talimatı eski ücretsiz yardımcı kuralını değiştirir: geri alma 1 Elmas, teslim edilen tam çözüm ipucu 2 Elmas, yeniden başlatma ücretsizdir. Kesim kuralları ve kampanya açılmaları harcamadan bağımsızdır. Ücret, tahta ve teslim kaydı bütün profil kaydedilmeden başarılı gösterilmez.
- Elmas başlangıcı 8; kalıcı 5/10/…/200 kimliklerinin ilk tamamlaması +2, RC2'de ilk kez ödüllenen günlük üçlü sabit UTC tarihi başına +1 verir. Sonsuz/Rush Elmas vermez. Şema 5→6 göçünde gerçek tamamlanmış ödüllü kimlikler bir kez eklenir; eski günlükler geriye dönük hak üretmez. Harcama geçmişe dahil edilmez, sıfır bakiye yeniden doldurulmaz. Aynı deneme/tahta için kaydedilmiş ipucu ücretsiz yeniden açılır.
- Faz 4'te kampanya, günlük, sonsuz ve Rush denemeleri ayrı kaydedilir. Günlük ödül `daily:YYYY-MM-DD` UTC tarihi başına bir kez 100 Jetondur; kimlikler temizlenmez. Sonsuz ve Rush Jeton kazandırmaz, kampanya/oda/koleksiyon koşullarını ilerletmez.
- Rush yalnız monotonik aktif süreyi sayar. Duraklatma tablayı tamamen örter ve kalan süreyi PAUSED kaydeder; temiz duraklatma olmadan kapanmış ACTIVE koşu eski süreden devam edemez. Saat sınırı testlerinde ayrı sağlayıcı kullan; Windows saatini değiştirme. Hızlandırılmış saat testini, gerçek 90 saniyelik AVD koşusunun yerine sayma.
- Faz 7'de mevcut 200 bölüm ve 18.000 Jetonluk katalog korunur. Temel günlük +100 reklamdan bağımsızdır; ek +50 yalnız gerçek earned olayıyla, sabit UTC seri tarihi başına bir kez kalıcılaştırılır. Tek Destekçi Paketi üç oda atmosferi, makine kaplamaları, pres efekti ve sergi stilini içerir. Bunlar yalnız görseldir. Sevkiyat ödülleri kademe ve kampanya hedefine bağlı, tekildir. Bütün profil yazılmadan ödül/hak başarısı ve mağaza ack/finish verilmez.
- Doğrulanmış yayın bilgileri henüz yoktur. Başka projelerin e-posta, URL, yaş, ürün veya imza bilgilerini aktarma. Resmî test reklamı, otomatik sağlayıcı, gerçek mağaza sandbox ve üretim yayını kanıtlarını ayrı tut. Eksikler tek rapordaki kısa “Eksik yayın bilgileri” bölümünde toplanır.
