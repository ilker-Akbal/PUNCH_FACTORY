# PUNCH FACTORY 5.2 · iOS 1.0.0 · Build 8 adayı · 24 Aralık 2026

[Build 7](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51451333147) üzerinde oyuncu Reklamları Kaldır hakkını, yeniden açılışı ve geri yüklemeyi doğruladı. Yeni değişiklik yalnız ödüllü reklamın TestFlight kaydına işlenmesi ve ilgili teslim kontrollerini kapsıyor.

## Ödül ve bakiye

Bağlı hesapla izlenen video misafir dosyasını değiştiriyordu. Yapay Apple ve Google oturumlarında 500 Jeton 500 kaldı. Misafir denemesinde bakiye arttı ancak genel başarı metni toplamı gizledi. Fiziksel telefondaki misafir kaybı yerelde tekrarlanmadı.

Artık izleme isteği etkin kayda ve hesaba bağlı. Kazanım tek sefer işlenir. Kaydın, yedeğin ve güncel toplamın doğrulanmasıyla miktar ve yeni toplam gösterilir. TestFlight hakları bu cihazdaki ilgili profilde kalır. Eski misafir ödülleri başka bir hesaba aktarılmaz. Üretimde sunucu doğrulaması korunur.

## Kapsam ve kanıtlar

Faz 1–2 kesim ve montaj, Faz 3 şehir, Faz 4 modlar, Faz 5 sunum ve Faz 6’daki 300 bölüm değişmedi. Faz 7 kapsamında yerelde Godot 4.8 ile 78 ödül, 1.381 reklam politikası ve 1.669 Sandbox kontrolü geçti. Yerel Python iOS testlerinde 92 kontrol geçti. Sağlayıcı ve reklam bildirimleri yapaydı.

Misafirde 0 → 300 Jeton ve 8 → 9 Elmas, bağlı profillerde 500 → 800 ve 18 → 19 doğrulandı. Mağaza, ipucu, geri alma, yinelenen bildirim, yeniden açılış ve profillerin ayrılığı sınandı.

## Teslim ve eksik yayın bilgileri

Yalnız imzalı Build 8 için seçilen `reward-8` iki kısa Godot kontrolünün aynı kaynakta geçmesini gerektirir. Uzun simülatör oynanışı kapsam dışı. Normal tam teslim, temiz arm64, Apple envanteri, imza ve IPA kontrolleri korunur. [Actions sonuçları](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/workflows/ios.yml) ve `build/ios/evidence/` teslim durumunu belirler. Hedef mevcut iç gruptur. Canlı reklam, sunucu değişikliği ve App Review kapsam dışı. Fiziksel iPhone’da izleme sonrası bakiyeyi ve yeniden açılışı kontrol edin.
