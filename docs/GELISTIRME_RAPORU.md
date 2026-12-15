# PUNCH FACTORY · iOS 1.0.0 · 15 Aralık 2026

**Apple build 1’i işledi. TestFlight iç test durumu `READY_FOR_BETA_TESTING`.** [App Store Connect](https://appstoreconnect.apple.com/apps/6846812876/testflight/ios) 20:39’da (TSİ) bu build için `VALID` döndürdü. Dış test durumu `READY_FOR_BETA_SUBMISSION`. Belirli bir testçi grubunun erişimi ayrıca doğrulanmadı. App Review başvurusu ve herkese açık yayın yapılmadı.

[Herkese açık depodaki f618794b195df110913ef63aaef72644c31806f9](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/f618794b195df110913ef63aaef72644c31806f9) ile [otomatik doğrulama](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49407747452) ve [tek TestFlight teslimi](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49594666927) başarılı. Oyun, ekonomi, bölümler, yerel imzalama dosyaları ve altı Secret korundu.

## Hata ve düzeltme

[Önceki arşivde](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49393531806) sertifika çıkarma komutu `exit 1` vermişti. [Aynı sentetik macOS uygulamasındaki deney](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49406875401) hatayı yeniden üretti. `codesign` ayrı argümanla verilen dosya önekini var olmayan bir hedef yol olarak yorumladı. Öneksiz komut hem `-d` hem `--display` ile geçti. Öneki `=` ile bağlayan kontrol de doğru sertifikayı çıkardı.

[Apple TN3161](https://developer.apple.com/documentation/technotes/tn3161-inside-code-signing-certificates) uyarınca arşiv ve IPA için ayrı, boş geçici dizinlerde `codesign --display --extract-certificates` çalışıyor. Betik yalnızca `codesign0` dosyasını DER X.509 olarak ayrıştırıyor. Hem SHA-1 ve SHA-256 parmak izlerini hem de sertifikanın tamamını doğrulanmış P12 kimliğiyle karşılaştırıyor. CMS alternatifine gerek kalmadı.

## Doğrulama ve teslim

- 16 yerel teslim testi geçti. Intel macOS 15.8.3’te sentetik imzalı uygulamadan doğru sertifika çıkarıldı. Yanlış sertifika ve başarısız komut reddedildi. Geçici dosyalar temizlendi.
- Xcode 26.3 ve iOS 26.2 ile her iki çalışmada 8 kurtarma testi, 324 ses kontrolü ve iPhone/iPad TR/EN akışlarının dördü geçti. Çalışma başına 40 PNG doğrulandı.
- Apple kaydı `6846812876`, takım `4WNJT722WH` ve `com.ilkerakbal.punchfactory` eşleşti. Betik kullanılmamış numarayı Apple’dan seçti ve yükleme öncesinde tekrar sorguladı.
- Gerçek Keychain adımlarının 13’ü geçti. arm64 arşivi ve IPA’da sıkı imza, yetki, imzalayan sertifika ve gömülü profil UUID kontrolleri geçti. İndirilen IPA’nın SHA-256 değeri ve oyun kaynakları doğrulandı.
- Tek yükleme sonrasında Apple önce `PROCESSING`, ardından `VALID` bildirdi. İç test için açık teknik engel yok.

## Yerel dosyalar

`build/ios/ci/49594666927/signed-ios-22-1/` altında `PunchFactory-1.ipa` ve `PunchFactory.xcarchive.zip` bulunuyor. Sonuçlar `build/ios/ci/49594666927/ios-22-1/evidence/testflight.json` dosyasında, görüntüler aynı dizinin `simulator/` klasöründe.

Faz 1–4 oyun, fabrika, kayıt ve modlar tamamlandı. Faz 5 fiziksel cihaz performansı ve işitsel değerlendirme açık. Faz 6’daki 200 bölüm korundu. Faz 7’de gerçek mağaza sandbox testi bekliyor. Sonraki adım fiziksel cihazda iç test.

## Eksik yayın bilgileri

Destek ve gizlilik adresleri, hedef yaş, fiyat ve canlı reklam kimlikleri doğrulanmadı.
