# PUNCH FACTORY 5.2 · 19 Aralık 2026 · Yerel teslim

**TestFlight’ta 1.0.0 Build 4 kullanımda.** [Apple envanterinde](../build/b52/ios-local/apple-readonly.json) 4 build, 4 yükleme, bekleyen yok. Mağaza `PREPARE_FOR_SUBMISSION`. Build 4 `VALID / IN_BETA_TESTING`, iç test grubunda. Altı ürün `READY_TO_SUBMIT`. **Build 5 ilk boş numara. Yükleme yapılmadı.**

[Gönderim listesi](../build/b52/ios-local/send-list.json) · Açık depodaki `306250c5` temelinde 54 değişmiş, 477 yeni dosya. Gönderilmedi. [main doğrulaması](../.github/workflows/ios.yml) simülatör, imzasız arm64 ve Apple envanterini çalıştıracak. Manuel teslim numara çakışmasında durur, belirsiz yüklemeyi tekrarlamaz.

## Yerel doğrulama

- Godot 4.7.2 Compatibility [38/38 grup](../build/b52/ios-local/final/results.json). Faz 1–2 kesim, 650 ms kilit ve [300 çözüm, 291 çıkmaz](../build/b52/ios-local/final/audit.log). Faz 3 dokuz dünya, 36 adım, 1.200 → 900 → 500 → 0. Faz 4 duraklatmalı gerçek 90 saniye Rush. Faz 5 erişilebilirlik, 41/81 öğreticileri ve [10 TR/EN bağlantı](../build/b52/ios-local/links.json). Faz 7 sentetik Build 4 göçünde iki açılışta haklar, bakiye, kesim ve ipucu korundu.
- [52 iOS araç testi](../build/b52/ios-local/ios-test.log) geçti. Windows’ta 26 oyun adımı, korumalı profiller ve [ayrı kaynak hazırlığı](../build/b52/ios-local/staging.json) doğrulandı. [Firebase](../build/b52/ios-local/firebase-readonly.json) Apple/Google etkin, istemci birebir eşleşti. Yalnız `IOS_FIREBASE_PLIST_BASE64` eklendi, altı mevcut Secret korundu. [Yerel imzalama profili](../build/b52/ios-local/local-profile.json), sertifika, takım, uygulama ve Apple giriş yetkisi eşleşti.
- [26 sunucu testi](../build/b52/ios-local/server-test.log) geçti. Yapay satın almada 500−300=200, tekrar 200, başka hesap 0, yeni alım 700. Eşzamanlı iki 150 harcamasından biri işlendi, 50 kaldı. Silme, iade, eski oturum, on ödül birimi, imzalı test geri çağrısı ve UTC kotası sınandı. Sunucusuz giriş ve ödüller gizlendi. Silme son onay gerektiriyor.

## Faz 6 · Android · [Son APK](../build/b52/packages/android/PunchFactory-5.2.apk) · `.lab52` 15

[18 ölçüm](../build/b52/ios-local/performance.json) · `fb7fd3a541`, [önceki seri](../build/b52/performance.json) ayrı. Aynı giriş ve ayarlarla 3×(10+30 sn). Medyanlar, toplam uzun kareler. Geçiş ≥58 FPS ve p95≤20 ms.

|Sahne|FPS|p95/p99 ms|>50 ms|PSS/RSS MiB|Geçen|
|---|---:|---:|---:|---:|---:|
|Ayrı kontrol|60,00|19,30/22,77|0|161/253|3/3|
|Bulmaca|59,05|19,41/24,89|5|207/300|3/3|
|Şehir|59,90|19,11/23,31|1|212/305|3/3|
|Dünya|58,87|19,51/26,70|25|205/298|3/3|
|Mağaza|58,25|29,55/36,23|1|263/378|0/3|
|Rush|59,02|28,09/32,38|1|206/298|0/3|

[Korumalı profillerde 60 kontrol](../build/b52/ios-local/android/fb7fd3a541/age-lifecycle-1797700443115503100/checks.json) geçti. Mağaza ve Rush için kare izi alınmalı. [Windows ZIP](../build/b52/packages/PunchFactory-5.2-Windows-x64.zip), [EXE](../build/b52/packages/windows/PunchFactory-5.2.exe)/[PCK](../build/b52/packages/windows/PunchFactory-5.2.pck) ve APK önceki paketlerdir. Son düzenlemeleri içermez. Oyuncu kayıtları korunarak `.local/avd/PunchFactory_Phase1.avd` yeniden kullanıldı ve kapatıldı. [Önizlemeli temizlik](../build/b52/ios-local/cleanup.json) 137,03 MiB. C boş alanı 192,75 → 192,71 GiB.

## Eksik yayın bilgileri

- Gönderim onayından sonra macOS’ta TR/EN iPhone/iPad, güvenli alan ve arm64 sınanmalı. Ardından ayrı onayla IPA imzası ve TestFlight doğrulanmalı. Fiziksel cihazda giriş, geri dönüş, silme ve sandbox alışverişi bekliyor.
- Spark korundu. Python/FastAPI ve SQLite yerelde. [Ayarlar](../server/operator.env.example), güvenilir HTTPS, Apple yetki iptali, mağaza erişimleri, ortak harcama ve gerçek SSV doğrulanmalı. [API](../server/contract-v1.json) hesap silindikten sonra işlem özetlerini 180 gün saklıyor. Süre onayı ve düzenli yedekleme gerekli.
- Ücretsiz [Workers](https://developers.cloudflare.com/workers/platform/limits/) günlük 100.000 istek, 10 ms CPU. [D1](https://developers.cloudflare.com/d1/platform/pricing/) günlük 5 milyon okunan, 100.000 yazılan satır, toplam 5 GB, [veritabanı başına 500 MB ve yedi günlük kurtarma](https://developers.cloudflare.com/d1/platform/limits/). [Pyodide](https://developers.cloudflare.com/workers/languages/python/how-python-workers-work/) için Godot doğrulaması ayrılmalı, işlemler [D1’e uyarlanmalı](https://developers.cloudflare.com/d1/worker-api/d1-database/). [Sırlar](https://developers.cloudflare.com/workers/configuration/secrets/), bağımsız yedek, kota kesintisi ve gecikme sınanmadan taşıma önerilmiyor.
- Yeni hizmet, ücret, canlı reklam, ödeme veya yayın yok. AdMob kimliği, Play imzası, yaş, ülkeler, beyanlar ve Apple sözleşmeleri yayıncıdan doğrulama bekliyor.
