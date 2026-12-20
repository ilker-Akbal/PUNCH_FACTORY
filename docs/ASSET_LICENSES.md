# Varlıklar, kaynaklar ve lisans bilgileri

İnceleme tarihi: 21 Aralık 2026. Harici stok görsel, ücretli varlık paketi, indirilen ses örneği veya ek font dosyası kullanılmadı. Mağaza tanıtım PNG'leri özgün çizimlerden üretildi; tipografi yerel Arial ile rasterleştirildi, font dosyası dağıtılmadı.

| İçerik | Kaynak | Durum |
|---|---|---|
| Uygulama simgesi | `assets/icon.svg` | Bu proje için oluşturulmuş özgün SVG |
| Tabla, blok kabartıları, semboller, düğmeler ve kartlar | `scripts/ui/palette.gd`, `board_view.gd`, `recipe_card.gd`, `action_button.gd` | Özgün Godot Canvas 2D çizimleri |
| Mini Robot, Oyuncak Araba, Mini Roket ve montaj yuvaları | `scripts/ui/product_view.gd`, `data/products.json` | Bu proje için oluşturulan geometri ve ürün verileri |
| 11 kısa işlev sesi ve 8 saniyelik müzik döngüsü | `assets/audio/*.wav`, üretici `tools/generate_audio.py` | Bu proje için matematiksel dalgalardan üretilen özgün PCM; CC0-1.0; harici kayıt örneği yok |
| Bölümler, tarifler, TR/EN metinleri | `data/levels.json`, `data/translations.json` | Bu görev için hazırlanmış proje içeriği |
| Yazı gösterimi | Godot'un yerleşik yazı tipi ve metin sistemi | Projeye ayrıca font dosyası kopyalanmadı; motorun üçüncü taraf lisansları geçerlidir |

Yeni özgün ses varlıkları CC0-1.0 ile sağlanır; bildirim `assets/THIRD_PARTY_NOTICES.txt` içinde paketlenir. Diğer özgün proje içeriği için ayrıca bir açık kaynak dağıtım lisansı seçilmedi. Godot'un lisansı, oyun içeriğine kendiliğinden uygulanmaz.

## Oyuncak Şehri

Build 5 ve 5.1 paketlerindeki 42 şehir, 50 pist görseli, simge ve 12 ses kaynağı aynı dosyalarla eşleşti. Yarış sahnesi ve şehir parçaları için proje içinde `tools/render_track.py`, `tools/render_circuit.py` ve `tools/bake_city_map.gd` bulunur. Bu karşılaştırma kaynakların sürekliliğini gösterir. Dışarıdan sağlanan çizim ve modellerin hak sahipliğini yayıncı teyit etmelidir.

## Godot Engine

Bu oyun **Godot Engine 4.7.2** ile yapılmıştır. Godot MIT/Expat lisanslıdır. Motorun hak sahipleri ve lisans metni [resmî Godot lisans sayfasında](https://godotengine.org/license/) yer alır. Bu bağlantı paketle birlikte verilen belgelerde korunmalıdır.

Motorla gelen fontlar ve diğer bileşenlerin kendi lisansları bulunur. Godot 4.7.2'nin [üçüncü taraf telif ve lisans dökümü](https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable/COPYRIGHT.txt) Noto Sans, Open Sans ve Inter gibi fontlar için OFL-1.1 bilgilerini ve diğer motor bağımlılıklarını listeler. Proje, yerleşik fontu kullanır; belirli bir sistem fontunun kurulu olmasını gerektirmez.

Tam bildirimler çevrim dışı dağıtım için [assets/THIRD_PARTY_NOTICES.txt](../assets/THIRD_PARTY_NOTICES.txt) dosyasına eklenmiştir. Bu dosya, 10 Aralık 2026 tarihinde resmî `4.7.2-stable` etiketi üzerinden HTTP 200 ile alınan [LICENSE.txt](https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable/LICENSE.txt) ve [COPYRIGHT.txt](https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable/COPYRIGHT.txt) içeriklerini tam olarak saklar; motorun gömülü/yedek font bildirimleri dahil bağımlılık listesi elle daraltılmamıştır. Kaynak adresleri metin dosyasında da bulunur. Dosya Windows teslim klasörüne kopyalanır ve Android/Windows kaynak paketlerine dahil edilir.

Android SDK, JDK ve emülatör geliştirme araçlarıdır; proje sanat veya ses varlığı değildir. Yerel debug imzalama bilgileri teslim kaynaklarına eklenmez. Godot motorunun ve paketlerin içerdiği bağımlılıkların lisans bildirimleri dağıtım belgeleriyle birlikte tutulmalıdır.

## Mobil hizmetler

Android adayında Google Play Billing 9.2.1, Google Mobile Ads 25.5.0 ve UMP 4.0.0 doğrudan kullanılır. Yerel köprü `native/android/PunchFactoryMobile.java` proje kodudur. Google SDK'ları Godot MIT lisansı kapsamında değildir; Google Android SDK/Play ve Mobile Ads kullanım koşulları geçerlidir. Bağımlılıkların POM lisansları ve arşivlerindeki LICENSE/NOTICE dosyaları paket envanterinde ayrıca saklanır. Firebase Auth 24.0.1, AndroidX Credentials 1.5.0 ve Google ID 1.1.1 hesap akışını sağlar. Firebase Analytics ve Crashlytics bu sürüme dahil edilmedi.

iOS kaynak projesinin Xcode iskeleti [Godot StoreKit2 v0.2](https://github.com/godot-sdk-integrations/godot-storekit2/tree/v0.2) MIT lisansından uyarlanmıştır; tam lisans `native/ios/LICENSE` dosyasındadır. İşlem köprüsü doğrulama, kalıcı kayıt sonrası finish ve uzlaştırma akışı için değiştirildi. Google Mobile Ads 13.13.0, UMP 3.1.0, Firebase Auth 13.3.0 ve Google Sign-In 10.1.0 macOS üzerinde derlendi. Firebase iOS ve Google Sign-In açık kaynak kodu Apache-2.0 kapsamındadır. Google hizmetlerinin ayrı kullanım koşulları geçerlidir. Bildirimler `assets/MOBILE_NOTICES.txt` dosyasında bulunur. İncelenen Poing/Billing eklenti indirmeleri `.local/mobile-upstream` altında araştırma girdisidir ve oyuncu paketine dahil edilmez.

Kaynak koşullar: [Mobile Ads SDK](https://developers.google.com/admob/android/sdk), [Google API koşulları](https://developers.google.com/terms), [Android SDK lisansı](https://developer.android.com/studio/terms).
