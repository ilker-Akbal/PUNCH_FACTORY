# PUNCH FACTORY · 1.0.0 · 17 Aralık 2026

**[TestFlight Build 3](https://appstoreconnect.apple.com/apps/6846812876/testflight/ios) iç teste açık.** Apple `VALID` ve `IN_BETA_TESTING` döndürdü. Mevcut iç test grubunda testçi bulunduğu ve grubun hem Build 2’ye hem Build 3’e eriştiği doğrulandı. TR/EN test notları doğrulandı. App Review başvurusu veya herkese açık yayın yapılmadı.

[Kaynak 59670ba](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/59670bac6a162955fc28ae205041166f3de01428) · [Otomatik doğrulama](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50111977101) · [Tek teslim](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/50125168100). Depo public kaldı. Xcode 26.3 ve iOS 26.2 SDK ile 13/13 Keychain işlemi, arm64 arşiv, imza, sertifika, profil, IPA doğrulaması ve yükleme geçti.

## Oyun ve ekonomi

Faz 1–4’te kesim, çözücü, fabrika ve modlar korundu. Faz 5’te erişilebilirlik ve ses, Faz 6’da 200/200 çözüm, Faz 7’de mağaza sorgusu ve teslim doğrulandı. Pres hakları korunuyor. Otomatik sarı halka kaldırıldı. Üç kademe yalnız kesim sırasında farklı iz bırakıyor. Yerleştirme önizlemesi, bilinçli ipucu, otomatik kalıp geçişi ve 650 ms kilit sürüyor.

Mağazada Jetonlar ve Elmaslar için üçer kart var. Araçlar Fabrika’da. Önceki Destekçi Paketi, Fabrika → Görünümler üzerinden geri yüklenebilir. Şema 6 eski kayıtları okuyor. Ücretsiz kazanç ve doğrulanmış alımlar toplanıp harcamalar düşülüyor. İşlem kimliğinin özeti ve bakiye birlikte kaydediliyor. Yedek doğrulandıktan sonra işlem tamamlanıyor. Cihaz değişimi veya yeniden kurulumda tüketilebilir bakiye garanti edilmiyor.

## Apple ürünleri

Altı `CONSUMABLE` kaydının TR/EN metinleri, fiyatları ve inceleme görselleri (`COMPLETE`) API’den doğrulandı. Aynı 148 bölge seçildi. AB’nin 27 ülkesi ve yeni bölgelerin otomatik eklenmesi kapsam dışı. Uygulamanın dağıtım sorgusu `404 NOT_FOUND` döndü. Uygulama dağıtımı ve adres ayarları değişmedi.

| Product ID | Apple ID | TL | Durum |
|---|---:|---:|---|
| `com.ilkerakbal.punchfactory.coins_500` | 6848745085 | 29,99 | READY_TO_SUBMIT |
| `com.ilkerakbal.punchfactory.coins_1500` | 6848745174 | 69,99 | READY_TO_SUBMIT |
| `com.ilkerakbal.punchfactory.coins_4500` | 6848745142 | 149,99 | READY_TO_SUBMIT |
| `com.ilkerakbal.punchfactory.diamonds_10` | 6848745143 | 29,99 | READY_TO_SUBMIT |
| `com.ilkerakbal.punchfactory.diamonds_30` | 6848744913 | 69,99 | READY_TO_SUBMIT |
| `com.ilkerakbal.punchfactory.diamonds_80` | 6848745128 | 149,99 | READY_TO_SUBMIT |

## Testler ve paketler

Godot 4.7.2 Compatibility ile 29 grup, 226 paket/tahta kontrolü ve izole Windows headless açılışı geçti. Sentetik işlemlerle kayıt göçü, çift işlem, yazma hatası, yedek dönüşü, 35. bölüm, Pres 0–3, ipucu ve geri alma sınandı.

İki macOS koşusunun her birinde iPhone/iPad TR/EN, 388 kontrol ve 64 görüntü doğrulandı. StoreKit sandbox ürün sorgusu altı ürünü getirdi. Teslimde Türkçe iPad ilk sorguda boş döndü. Alım kapalı kaldı, yeniden açılışta altısı geldi. ABD fiyatları Apple ile eşleşti ($0,99 / $0,99 / $1,99).

- `build/ios/ci/50125168100/signed-ios-28-1/` içinde `PunchFactory-3.ipa` ve `PunchFactory.xcarchive.zip`
- `build/iap/packages/` içinde `android/PunchFactory-debug.apk` ve `PunchFactory-Windows-x64-1.0.0.zip`

Tek kalıcı `.local/avd/PunchFactory_Phase1.avd` ve ortak araçlar kullanıldı. 186 kontrol geçti. QA kaydı ve ekran ölçüleri geri yüklendi. Windows önizlemesinden sonra eski `.local/avd/PunchFactory_RC_API36.avd`, Gradle `intermediates` dizinleri ve eşleşen AAR, APK ve `.local/windows-smoke` kopyaları temizlendi (19,57 GiB). Benzersiz kanıtlar saklandı. Boş alan 191,62 → 210,47 GiB.

## Eksik yayın bilgileri

Paid Apps Agreement, banka ve vergi durumu doğrulanmadı. Play Console yetkisi doğrulanmadı. Play anahtarı eksik, ürünler oluşturulmadı. AVD’de Billing yanıt kodu 3. Fiziksel cihazda sandbox ödemesi ve eski hakkın geri yükleme testi, destek/gizlilik adresleri, yaş ve canlı reklam kimlikleri açık.
