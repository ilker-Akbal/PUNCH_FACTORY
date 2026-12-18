# PUNCH FACTORY · 1.0.0 (4) · 18 Aralık 2026

**Build 4 mevcut TestFlight iç test grubuna teslim edildi.** Apple, [PUNCH FACTORY](https://appstoreconnect.apple.com/apps/6846812876/testflight/ios) için `VALID` ve `IN_BETA_TESTING` döndürdü. Testçi erişimi doğrulandı. Build 3 aynı grupta korundu. iPhone’da kayıtları korumak için oyunu silmeden TestFlight → PUNCH FACTORY → **Güncelle** seçin.

## Kaynak ve teslim

[Kaynak ed230f6](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/ed230f68ed9143e937821d236faae47b3fcac2ab) · [Otomatik doğrulama](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50326492298) · [Tek TestFlight yüklemesi](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50337505313)

İlk denemelerde simülatör [kurulumu](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50170776428) ve [ilk oyun yanıtı](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50174262859) zaman aşımına uğradı. Bekleme sınırları ayrı ayrı artırıldı. Otomatik doğrulama ve teslim aynı kaynakla geçti.

Apple’da 4 numarasının boş olduğu yükleme öncesinde yeniden doğrulandı. Uygulama `6846812876` · `com.ilkerakbal.punchfactory` · `4WNJT722WH`. Keychain 13/13 geçti. arm64 arşiv ve IPA’da Apple Distribution imzası, sertifika, yetkiler ve gömülü profil doğrulandı. Yerel IPA’nın SHA-256 özeti yüklenenle eşleşti. Türkçe ve İngilizce test notları Apple’dan tekrar okundu.

## Oyun ve kayıt

Faz 1–2’de kesim, çözücü ve 650 ms kilit korundu. Faz 3’te fabrika tek ekranda. Oyuncu beş farklı bölümü ilk kez tamamladığında otomatik sevkiyat sırayla Prova ve Kurtar veriyor. Faz 4’te Günlük, Sonsuz ve 90 saniyelik Rush korundu. Faz 5’te Bilgi kaldırıldı, duraklatma simgesi yenilendi. Faz 6’da ilk 200 bölüm değişmeden kampanya 300’e çıktı. Faz 7’de altı ürün, fiyatlar ve bölgeler değişmedi.

Şema 6 → 7 geçişi 15 izole, sentetik Build 3 profiliyle doğrulandı. İlerleme, tahta, kesimler, modlar, ayarlar, ücretli ipuçları, satın alınan bakiyeler, harcamalar, işlem kayıtları, eski haklar ve sergi korundu. 0/300/600/900 Jeton senaryolarında yalnız ödenmiş oda ücretleri iade edildi. Yazma hatası, yedekten dönüş ve yeniden açılış iadeyi tekrarlamadı. Çift harcama, kayıt sonrası teslim ve bekleyen işlemi kurtarma testleri geçti.

## Kanıt ve paketler

- Godot 4.7.2 Compatibility ile 30/30 grup, 1.396 Build 4 ve 226 mağaza paketi kontrolü geçti. 300 çözüm, 291 çıkmaz ve dönüş, 100 yeni ipucu, fabrikasız bitiriş, 200→201 ve 299→300 doğrulandı. 301 açılmadı.
- macOS, Xcode 26.3 ve iOS SDK 26.2 ile 26 sentetik teslim testi, 14 simülatör testi ve 324 kesim sesi kontrolü geçti. TR/EN iPhone ve iPad simülatörlerinde çalışma başına 468 kontrol ve 96 görüntü doğrulandı. 21 adım ve beş ek kontrolden sonra 400 Jeton, 7 Elmas kaldı. Google Mobile Ads ve UMP bağlandı.
- Teslimde Türkçe iPhone simülatörünün ilk StoreKit 2 sorgusu boş döndü. Alım düğmeleri kapalı kaldı. Yeniden açılışta altı fiyat geldi. Nedeni belirsiz.
- Fabrika, Koleksiyon, Özelleştir, mağaza, 201 ve 300 dahil ekranlarda kritik taşma görülmedi. iPad’de yan boşluklar geniş. İngilizcede büyük yazı seçilince bant fiyatı alt satıra geçiyor.
- `build/ios/ci/50337505313/signed-ios-32-1/` altında `PunchFactory-4.ipa` ve `PunchFactory.xcarchive.zip` var. Otomatik arm64 paketiyle 119/119 kaynak eşleşti. `build/b4/packages/` içindeki Windows ZIP ve Android APK için 88/88 kaynak eşleşti.
- Tek AVD `PunchFactory_Phase1` korundu, çalıştırılmadı. Önizlemeyle geçici kaynak kopyası ve üç UID temizlendi (2,50 MiB). Diskte boş alan 208,14 → 208,42 GiB.

## Eksik yayın bilgileri

Fiziksel iPhone güncellemesi ve işitsel kalite bekliyor. Kullanıcı satın almayı, tekrar alımı ve harcamayı Build 3’te doğruladı. Build 4’te ödeme, dış test, App Review veya yayın yapılmadı. Destek ve gizlilik adresleri, yaş, canlı reklamlar, Apple sözleşme/banka/vergi durumu ve Play yetkisi doğrulanmadı.
