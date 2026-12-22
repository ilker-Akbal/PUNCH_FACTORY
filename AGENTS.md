# PUNCH FACTORY çalışma talimatları

## Kalıcı kullanıcı tercihleri

- İlk kullanıcı değerlendirmesi alındı; çekirdek oyun, görünüm ve genel deneyim beğenildi. RC2 kaybetme, yardımcı ekonomisi ve fabrika anlatımı geri bildirimlerini uygular. Ara oynama veya test onayı istemeden bağımsız doğrulamaları sürdür.
- Bu ilk geri bildirim bütün oyuncular, pazar veya platformlar için insan doğrulaması değildir. Otomatik testleri insan değerlendirmesi yerine sayma.
- Tek güncel teslim özeti `docs/GELISTIRME_RAPORU.md` dosyasıdır. Her teslimde bu dosyayı yeniden güncelle; uzun raporları sonuna ekleme. En fazla 500 kelime: sürüm/tarih, yedi fazın kısa durumu, tamamlanan işler, gerçek doğrulamalar, paket yolları, sınırlar ve sonraki aşama.
- Ayrı faz/platform/test teslim raporları oluşturma. `docs/FAZ1_RAPORU.md` tarihsel kayıttır. Ham log, JSON, ekran görüntüsü ve manifestler ilgili klasörlerde tutulabilir. Son yanıtta da aynı tek sayfalık özeti kullan.

## GitHub doğrulama süresi

- Önce değişen alanı ve ona bağlı kontrolleri yerelde sına. Aynı kaynak, girdiler ve ortam için geçerli bir sonucu yalnız gerekçesi varsa tekrarla. Hazır düzeltmeleri mümkünse tek onaylı gönderimde topla.
- iOS için normal gönderimde otomatik `fast` sonucunu izle. Bu kontrol Godot testlerini, Xcode simülatör derlemesini ve paket denetimini kapsar. Simülatörde oynanışı veya arm64 derlemesini geçmiş sayma.
- Gerçek simülatör gerektiğinde imzasız `iphone-tr` ile başla. Cihaz ya da dil karşılaştırması gerekiyorsa `full` seç. TestFlight zaten iki cihazı, iki dili ve arm64 denetimini zorunlu çalıştırır. Aynı aday için önce ayrıca tam imzasız turu otomatik başlatma.
- İmzalı teslimi yeniden çalıştırma. Hızlı test sonucu teslim izni sağlamaz. Kanıtları çalışma numarası, deneme numarası ve kaynak sürümüyle eşleştir.

## Android ortamı

- Her görevde önce üst dizindeki DEV_ANDROID_RULES.md ve yerel ANDROID_ENV.local.md kaydını diskten oku, gerçek yolları doğrula. Tek kalıcı cihaz PunchFactory_Phase1 (API 34, emulator-5570). tools/android.ps1 mevcut cihazı kullanır. Fazlara özel cihaz oluşturma. Ek API testi ayrı kullanıcı onayı gerektirir. Ortak SDK/JDK/Gradle kullan. Korunan verileri sakla, temizlik öncesi sahiplik, etkin süreç, gerçek yol, boyut ve Windows önizlemesini kontrol et.
- Pres kademeleri yalnız kabul edilmiş kesimin görünümünü değiştirir. Otomatik hedef gösterilmez. Mağaza üçer Jeton ve Elmas paketi içerir. Kalıcı Destekçi hakkı Fabrika üzerinden korunur. Yalnız doğrulanıp tekil olarak kalıcılaştırılan işlemleri bitir veya tüket. Satın alınan bakiyeleri ücretsiz ödüllerden ayrı hesapla.

## Proje ve doğrulama

- Mevcut Godot 4.7.2, GDScript, Compatibility renderer, uygulama adı ve kayıt konumunu koru. Gerçek dosyaları incele ve değişiklik öncesi testleri çalıştır.
- Oyun, çözücü, araçlar ve testler FactoryRules kullanır. 300 kimlik, sıra ve dokuz ürünün bölüm eşleşmesi korunur. İlk 200 nesne, çözüm ve iki parmak izi Build 3 ile birebir aynı kalır. tools/author_build4.gd ile adayları ayrı dizinde denetle. Eski 150 bölümü temel alan üreticiyi kampanya üzerinde çalıştırma.
- Şema 6 ve daha eski kayıtları önce kaynak sürüm sınırlarıyla ve legacy_factory_catalog.json ile doğrula. Şema 7 için oda giderini yalnız bir kez kaldır. Ödenmemiş uygun makine bonusunu ayrı hesapla. Denemeyi, ücretli ipuçlarını, yönleri, makbuzları ve bakiyeyi birlikte koru.
- Her beş farklı ilk bitirişte sırayla Prova ve Kurtar ver. Kampanyaya özel bu hakları tek profil işleminde kaydet. Prova, aynı deneme ve değişmeyen tahtada tekrar ücretsizdir. Kurtar yalnız kanıtlanmış en yakın çözüme en az iki geri adımla ve parça korunarak döner. UNKNOWN sonucunda ücret alma.
- Kayıt testlerini ayrı konumlarda çalıştır; oyuncunun gerçek kaydını test verisi yapma. Eski paket/kayıt örneklerini göç doğrulaması için koru.
- Aktif masaüstüne fare/klavye otomasyonu yapma. Headless ve projeye özel penceresiz AVD kullan; ADB seri numarasını açıkça belirt. Yalnız görev süreçlerini yönet; host GPU yapılandırmasını başlangıç al.
- Yapılmayan Windows görüntülü, fiziksel cihaz, işitsel kalite, iOS veya performans testlerini tamamlandı gösterme. Eksik macOS/Xcode bağımsız Windows/Android işlerini durdurmaz.
- İstenen fazın kapsamıyla sınırlı kal; ekonomi, mağaza, reklam, satın alma ve ek modları ilgili sonraki fazlara bırak.
- Jetonlarla kalıcı kademeler, oda görünümleri veya güçlendiriciler alınır. Odalar ücretsizdir. İndirim üç montaj nesnesinin en düşük sahiplik düzeyidir. Harcama açık onay gerektirir. Kalıp geçişi ücretsiz ve başarılı kayıttan sonradır. RC2 kullanıcı talimatı eski ücretsiz yardımcı kuralını değiştirir: geri alma 1 Elmas, teslim edilen tam çözüm ipucu 2 Elmas, yeniden başlatma ücretsizdir. Kesim kuralları ve kampanya açılmaları harcamadan bağımsızdır. Ücret, tahta ve teslim kaydı bütün profil kaydedilmeden başarılı gösterilmez.
- Elmas başlangıcı 8; kalıcı 5/10/…/300 kimliklerinin ilk tamamlaması +2, RC2'de ilk kez ödüllenen günlük üçlü sabit UTC tarihi başına +1 verir. Sonsuz/Rush Elmas vermez. Şema 5→6 göçünde gerçek tamamlanmış ödüllü kimlikler bir kez eklenir; eski günlükler geriye dönük hak üretmez. Harcama geçmişe dahil edilmez, sıfır bakiye yeniden doldurulmaz. Aynı deneme/tahta için kaydedilmiş ipucu ücretsiz yeniden açılır.
- Faz 4'te kampanya, günlük, sonsuz ve Rush denemeleri ayrı kaydedilir. Günlük ödül `daily:YYYY-MM-DD` UTC tarihi başına bir kez 100 Jetondur; kimlikler temizlenmez. Sonsuz ve Rush Jeton kazandırmaz, kampanya/oda/koleksiyon koşullarını ilerletmez.
- Rush yalnız monotonik aktif süreyi sayar. Duraklatma tablayı tamamen örter ve kalan süreyi PAUSED kaydeder; temiz duraklatma olmadan kapanmış ACTIVE koşu eski süreden devam edemez. Saat sınırı testlerinde ayrı sağlayıcı kullan; Windows saatini değiştirme. Hızlandırılmış saat testini, gerçek 90 saniyelik AVD koşusunun yerine sayma.
- 300 bölüm ve 17.100 Jetonluk kalıcı katalog korunur. Temel günlük +100 reklamdan bağımsızdır; ek +50 yalnız gerçek earned olayıyla, sabit UTC seri tarihi başına bir kez kalıcılaştırılır. Tek Destekçi Paketi üç oda atmosferi, makine kaplamaları, pres efekti ve sergi stilini içerir. Bunlar yalnız görseldir. Dokuz makine bonusu toplam 1.800 Jeton verir. Kutu ödülleri bağımsızdır. Bütün profil yazılmadan ödül/hak başarısı ve mağaza ack/finish verilmez.
- Doğrulanmış yayın bilgileri henüz yoktur. Başka projelerin e-posta, URL, yaş, ürün veya imza bilgilerini aktarma. Resmî test reklamı, otomatik sağlayıcı, gerçek mağaza sandbox ve üretim yayını kanıtlarını ayrı tut. Eksikler tek rapordaki kısa “Eksik yayın bilgileri” bölümünde toplanır.
