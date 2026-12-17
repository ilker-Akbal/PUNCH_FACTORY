# PUNCH FACTORY · 1.0.0 · 17 Aralık 2026

**[TestFlight Build 2](https://appstoreconnect.apple.com/apps/6846812876/testflight/ios) iç teste açık.** Apple `VALID` ve `IN_BETA_TESTING` döndürdü. Mevcut otomatik dağıtım grubunda Build 1 ve 2 ile testçi erişimi doğrulandı. Build 1 geçerli. Yeni grup oluşturulmadı. App Review başvurusu ve herkese açık yayın yapılmadı.

## Dokuz oyuncu geri bildirimi

1. Kesim kaydedilince biten kalıp sağdaki uygun kalıba geçer, gerekirse soldan devam eder. Manuel seçim, ayrı açılar ve 650 ms kilit korunur.
2. Ana menüde Jeton solda, Elmas sağda. Oyunda sağ üstteki bakiye kayıt sonrası güncellenir.
3. Fabrikanın üç odasında dokuz makine ve 27 kademe var. İlk ekranda önceki ve yeni görünüm, fayda, kademe, fiyat ve bakiye karşılaştırılır.
4. Menü, modlar, sonuç, fabrika ve mağazada temel işlemler kaydırmadan erişilebilir.
5. Mağazada Jeton araçları ile tek Destekçi Paketi ayrıldı. Mevcut sahipler üç atmosfer, makine kaplamaları, yıldızlı pres ve sergi stilini kullanabilir.
6. 200 bölümün 178’i yenilendi. Hamle sırası, alternatifler, dönüş, yerçekimi, pim, katman ve tuzaklar incelendi. İlk iki, üç ve dört renkli kalıplar sırasıyla 41, 101 ve 142. bölümlerde.
7. Alt sırada geniş döndürme ve geri alma düğmeleri var. Ücretsiz yeniden başlatma molada.
8. Molada tahta örtülüyor. Devam, yeniden başlatma, ayarlar ve ana menü kaldı.
9. Koleksiyon 3×3 ızgara, büyük önizleme, kilit bilgisi, sergileme ve sabit salon düğmesi içeriyor.

## Ekonomi ve kayıt

Kampanyada pres uygun konumları işaretler. Raf yerleşim sayısını, lamba geçerli dönüşleri gösterir. Sergi ekipmanı sunumu değiştirir. Dokuz tekil sevkiyat toplam 1.800 Jeton sağlar. Reklamsız simülasyonda ilk 100 Jetonla bir kademe, 10 bölümde altı, 20’de dokuz kademe alındı. 200 bölüm ve 18.000 Jetonluk katalog sonunda 3.800 Jeton kaldı. Geri alma 1, doğrulanmış ipucu 2 Elmas.

Şema 6 göç testinde yalnızca yarım kalan 116. bölüm, tarifi değiştiği için bildirimle yenilendi. İlerleme, bakiyeler, modlar ve örnek satın alma hakları korundu. Çift işlem, yazma hatası ve yedek dönüşü sınandı.

## Doğrulama ve teslim

Godot 4.7.2 ve Compatibility korundu. Faz 1–4 kapsamında oynanış, çözücü, fabrika ve modlar tamamlandı. Faz 5’te erişilebilirlik, 6’da içerik, 7’de mağaza ve teslim sınandı. 28 test grubu, 200/200 çözüm, 191 tuzak kurtarması, izole Windows headless açılışı ve Android AVD’de 310 kontrol geçti. Android ve iOS görüntüleri önceki sürümle karşılaştırıldı. %125 yazı, kontrast, azaltılmış hareket ve güvenli alanlar sınandı.

[iPad’deki ipucu zaman aşımından](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49903522500) sonra ipucu bütçesinden kare beklemeleri çıkarıldı. [Kaynak 63bfd27](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/63bfd27510adcfc2cfe2e1c8d2d224268a3145e8) [otomatik doğrulamayı](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49920972747) geçti. TR/EN iPhone ve iPad simülatörlerinde 332 kontrol ve 60 görüntü doğrulandı. [Tek teslimde](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49931434962) 13 Keychain adımı, arm64 arşiv, IPA, imza, sertifika, profil ve yükleme geçti. Teslim çalışması test notlarında HTTP 409 ile başarısız görünüyor. [Türkçe kodu `tr` olarak düzeltildi](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/9df9a5ab772b04f8315117daf3811824c81c4069). Build 2’de iki dilin metinleri geri okunarak doğrulandı. [Son kontrol](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50088269518) 22 teslim testiyle geçti.

`build/PunchFactory-Windows-x64-1.0.0.zip` · `build/android/PunchFactory-debug.apk` · `build/ios/ci/49931434962/signed-ios-25-1/PunchFactory-2.ipa` ve aynı klasörde `PunchFactory.xcarchive.zip`

## Eksik yayın bilgileri

StoreKit 2 bağlandı. Apple’da `com.ilkerakbal.punchfactory.supporter_pack` bulunamadı. Android Billing’e erişilemedi. Gerçek satın alma ve geri yükleme testleri, fiyat, destek ve gizlilik adresleri, yaş, Play doğrulama anahtarı ve canlı reklam kimlikleri açık. UMP hazır duruma geçti. Resmî AdMob test reklamı dört teslim akışının üçünde hazırdı. Sırada fiziksel iPhone, performans ve işitsel değerlendirme var.
