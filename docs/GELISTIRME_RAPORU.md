# PUNCH FACTORY · iOS 1.0.0 · 14 Aralık 2026

**Simülatör doğrulaması geçti. TestFlight’a yükleme yapılmadı.** [Herkese açık depodaki acb0a5134c3a241df9206ff673be715babd8f636](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/acb0a5134c3a241df9206ff673be715babd8f636) ile [otomatik doğrulama](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49345360866) başarılı oldu. Aynı commit ile başlatılan [tek TestFlight çalışması](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49353712994) geçici Keychain işleminde durdu.

## Simülatör

[Önceki başarılı çalışma](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49163360180) ile [zaman aşımı](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49169915994) aynı iOS 26.5 yapılandırmasını kullandı. İkincisinde `bootstatus` 360 saniyeyi aştı. Ekranda Apple logosu ve ilerleme çubuğu vardı. Oyun henüz başlatılmamıştı. Eski kayıtlar geciken sistem bileşenini göstermiyor.

Yeni betik her komutu süreyle sınırlar ve takılan komutun süreç grubunu sonlandırır. `bootstatus` sınırı 720 saniye. Cihaz, runtime, CoreSimulator durumu ve filtrelenmiş komut çıktıları her denemede ayrı kaydedilir. Açılış başarısızlığında yalnızca oluşturulan cihaz silinir. Çalışma boyunca en fazla bir kez yeni cihaz oluşturulabilir. Uygulama kurulumu veya oyun hatası bu yolla tekrarlanmaz.

[İlk otomatik işe](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49341620767) GitHub çalıştırıcı atayamadı. Intel macOS 15.8.3, Xcode 26.3 ve iOS 26.2 ile her iki cihaz da iki çalışmada ilk denemede hazır oldu. Kurtarma yolu sentetik testte sınandı.

| Çalışma | iPhone 17 Pro Max | iPad Pro 13″ M5 | TR/EN |
|---|---:|---:|---:|
| Otomatik | 155,63 sn | 146,63 sn | 4/4 |
| Teslim | 148,68 sn | 142,71 sn | 4/4 |

Süreler yalnızca `bootstatus` komutuna aittir. İki çalışmada da 8 kurtarma testi, 6 sentetik teslim testi, 324 ses kontrolü ve imzasız arm64 derlemesi geçti. Kurulum, başlatma, gerçek `press`, kaybetme, Elmas, fabrika, kayıt ve yeniden açılış doğrulandı. Otomatik kontrolde iPad’de ilk ipucu isteklerinin süresi doldu. Bakiye korundu ve ikinci istekler başarılı oldu. Her çalışmada 40 PNG’nin SHA-256 değerleri doğrulandı. Simülatör ve arm64 paketlerindeki 89 ortak kaynak eşleşti.

## Apple ve TestFlight

P12 anahtarı ve sertifikası eşleşti. App Store profili, sertifika, takım `4WNJT722WH` ve `com.ilkerakbal.punchfactory` kontrolleri geçti. Betik Apple’daki **6846812876** kaydını doğruladı ve **1.0.0 için build 1** seçti.

`Temporary signing keychain failed (exit 1)` hatasında hangi `security` komutunun durduğu bilinmiyor. Keychain içe aktarımı, imzalı arm64 arşivi ve IPA doğrulanamadı. Durum `NOT_UPLOADED`. Apple işleme sonucu ve TestFlight iç erişim durumu oluşmadı. Altı Secret ve imzalama dosyaları korundu. App Review veya yayın yapılmadı.

## Paketler ve kapsam

`build/ios/ci/49345360866/ios-11-1/` ve `build/ios/ci/49353712994/ios-12-1/` altında `simulator/PunchFactory-simulator.zip`, `device/PunchFactory-unsigned-arm64.zip` ve `evidence/simulator/` bulunuyor. Teslim sonucu ikinci klasördeki `evidence/testflight.json` dosyasında.

Faz 1–4 oyun, fabrika, kayıt ve modlar tamamlandı. Faz 5 fiziksel cihaz performansı ve işitsel değerlendirme açık. Faz 6’daki 200 bölüm korundu. Faz 7’de mağaza sandbox testi bekliyor.

## Eksik yayın bilgileri

Destek ve gizlilik adresleri, hedef yaş, fiyat ve canlı reklam kimlikleri doğrulanmadı. Sonraki adım, gizli verileri kaydetmeden Keychain alt komutunu ve çıkış kodunu ayırt etmek.
