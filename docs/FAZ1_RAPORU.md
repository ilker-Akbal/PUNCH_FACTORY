# PUNCH FACTORY — Faz 1 teslim raporu

Sürüm **0.1.0** · 10 Aralık 2026 · Çalışma dizini `C:\Dev\PUNCH_FACTORY`.

Faz 1'in kaynak, 30 bölüm, Windows/Android test paketi ve AVD doğrulama teslimleri hazırdır. iOS ve fiziksel cihaz sınırları aşağıda ayrı belirtilmiştir.

## Teslim kapsamı

Godot **4.7.2.stable.official.ed1daf0bf**, GDScript ve Compatibility renderer ile oynanabilir Faz 1 uygulandı. Çalışma başlangıcında klasör boştu; mevcut proje veya AGENTS.md bulunmadı. Motorun gerçek sürümü komutla doğrulandı; motor güncellenmedi. Faz 2–7 özellikleri uygulanmadı; kapsam ve kabul koşulları `ROADMAP.md` içinde.

- 30 sabit, yapısal olarak farklı bölüm; Mini Robot, Oyuncak Araba ve Mini Roket.
- Beş bağlı kalıp ailesi, en fazla üç tarif kartı ve dört malzeme rengi. Serbest tarif seçimi, miktarlar, renk deseniyle birlikte 90° dönüş; aynalama yok.
- Deterministik 6×6 kesim ve sütun yerçekimi. Yeni malzeme, rastgele kuyruk veya otomatik temizleme yok.
- Ürün silüetleri ve gerçek parça yuvaları; pres, düşüş ve yuvaya uçuş/dönüş animasyonları. Normal kesim animasyon dizisinin nominal toplamı yaklaşık 0,65 saniye; bu değer cihaz performans ölçümü değildir.
- Karttan sürükle/bırak ve kart seçip tablaya dokunma; fare desteği. Geçerli/geçersiz önizleme renk yanında ✓/× işaretleri kullanır. Malzemeler dört ayrı sembolle ayrılır.
- Ana menü, kısa oynayarak öğretici, devam, sıralı bölüm açılması, bölüm seçimi, duraklatma, yeniden başlatma, ürün sonucu, sonraki bölüm ve ayarlar.
- Türkçe/İngilizce metin anahtarları; kaydedilen dil, ses ve titreşim tercihleri. Beş farklı kısa ses kodla sentezlenir.
- Sürümlü ve doğrulanan yerel kayıt, geçici dosya ve sağlam yedek. Tabla, tarifler, montaj ve geçmiş birlikte saklanır. Son kesim ile tamamlama/açılma aynı kayıt işlemindedir.
- Ücretsiz sınırsız geri alma; kapatıp açtıktan sonra geçmişten devam. Sonuç ekranında denemenin geri alma akışı kapanır.

## Gerçekten çalıştırılan doğrulamalar

| Kontrol | Sonuç | Kanıt / sınır |
|---|---|---|
| Motor sürümü | Doğrulandı | `--version`: `4.7.2.stable.official.ed1daf0bf` |
| Import ve betik yükleme | PASS | Son `build/logs/import.log`; script/parse hatası yok |
| Bölümlerin tam çözümleri | **30/30 PASS** | Aynı `FactoryRules` ile tüm çözüm adımları, miktarlar ve son montaj doğrulandı; `build/test-results/core.json` |
| Yanlış seçim ve kurtarma | **25/25 PASS** | Her yol geçerli kesimlerle sıkışıyor; bütün geçmiş geri alınıp tam çözüm tekrar oynanıyor. 8/16/26 ayrıntıları `LEVEL_DESIGN.md` içinde |
| Öğretici güvenliği | PASS | 1–5'in bütün yasal yollarında çıkmaz yok; 2'de iki sıra, 5'te altı sıra başarılı. 4'te L boşluğu korunuyor; 11'de dönüş gerçekten gerekli |
| Kayıt riskleri | **25 kontrol, 0 hata** | Bozuk ana kayıt/yedek, checksum, yarım geçici yazma, içerik uyumsuzluğu, geçmiş, tekil tamamlama. 29 bölümün ortasında gerçek kayıt/yeniden açma/geri alma; tek kesimli 1. bölümde tamamlanma |
| Sentetik giriş | **26 kontrol, 0 hata** | Headless `InputEventScreenTouch`, `ScreenDrag`, fare ve emüle fare; ikinci parmak, iptal, dışarı bırakma, alt sıra, işlem/animasyon kilidi. Fiziksel dokunma testi olarak sunulmaz |
| Windows ZIP açılışı | PASS | ZIP ayrı klasöre çıkarıldı, işlem için ayrı APPDATA ile EXE `--headless --quit-after 10` çalıştırıldı; çıkış 0. Yerel Windows GUI oynanışı ayrıca test edilmedi |
| Android 1080×1920 | **20/20 PASS** | Son APK, Android giriş sisteminden ADB dokunma/sürükleme; `build/test-results/android-1920.json` |
| Android 1080×2400 | **20/20 PASS** | Aynı son APK ve dokunmatik akış; `build/test-results/android-2400.json` |
| Kampanya sonu, Android | **3/3 PASS** | 30. bölümün altı kesimi dokunmayla tamamlandı; 30 tekil tamamlanma, yeniden açma ve eski bölümü tekrar oynama; `build/test-results/android-2400-campaign.json` |

Çekirdek kontroller, hücre dışı/geçersiz kesimin hiçbir durumu değiştirmemesini, renkli dönüşü, yalnız kalıp hücrelerinin çıkarılmasını, sütun sırasını, doğru miktar/yuva eşleşmesini ve değişmez önceki durumu kapsar. Testlerde ikinci bir oyun kuralı uygulaması kullanılmaz. Yüksek döngü/assert sayısı başarı ölçütü olarak sunulmamıştır.

### Android görsel ve dokunmatik ortamı

Bu görev için `.local/avd/PunchFactory_Phase1.avd` oluşturuldu. Hedef açıkça **`emulator-5570`**, Android **API 34 x86_64**, WHPX, penceresiz **`-gpu host`**; logcat OpenGL ES 3.1 / NVIDIA GeForce RTX 3050 bildiriyor. Kullanıcının aktif masaüstüne fare/klavye otomasyonu yapılmadı; başka AVD veya fiziksel cihaz hedeflenmedi.

Her iki çözünürlükte şu akışlar Android'in gerçek MotionEvent yolu üzerinden çalıştırıldı ve PNG görüntüleri alındı: öğretici, geçerli/çarpılı geçersiz sürükleme önizlemesi, boş hücreye geçersiz kesim, tabla dışına bırakma, alt sıraya sürükleyerek başarılı kesim, ürün sonucu/sonraki bölüm, duraklat/devam, döndürme, geri alma, kapatıp devam, yeniden açtıktan sonra geri alma, kaydedilmiş hamlenin animasyonu sırasında force-stop, yeniden başlatma, hızlı tekrar dokunma, çok renkli ürün tamamlama, TR/EN ayarları, ses/titreşim kapatma, bölüm seçimi, sıkışma/geri alma/kurtarma ve öğreticiyi yeniden oynama.

Hızlı tekrar testinde 21. bölümde **aynı kesimin bir kez yapıldıktan sonra da yasal olduğu** özel durum kullanıldı; iki hızlı dokunuştan yalnız bir parça ve bir geçmiş kaydı oluştu. Kesinti testinde Android'in asenkron dokunma teslimi nedeniyle önce mantıksal kaydın oluştuğu gözlendi, sonra animasyon bitişi beklenmeden uygulama durduruldu. Yeniden açılışta tabla, tarif, parça ve geçmiş birlikte karşılaştırıldı.

`tools/validate_android.py` üretim uygulamasına test kancası eklemez. Önceki bölümlerin tamamlanmış olduğu test profilleri yalnız bu ayrı AVD'ye kopyalanır; bu hazırlık bir oyuncunun 30 bölümü elle oynaması olarak sunulmaz. Gerçek oyuncu Windows kaydı kullanılmadı. Verilen çözümlerin tüm 30 bölüm için gerçek kurallarla oynatılması ayrı çekirdek kanıtıdır.

Görüntüler `build/screenshots/1920/` ve `build/screenshots/2400/` altında. Türkçe karakterler, uzun EN/TR açıklamalar, alt kontroller, bölüm ızgarası, montaj yuvaları ve işaretli önizlemeler incelendi; son görüntülerde metin kesilmesi veya kontrol çakışması görülmedi. 20:9 ekranda merkezlenen çalışma alanının üst/alt boşluğu korunur. Yerleşim `DisplayServer.get_display_safe_area()` kullanır; fiziksel cihazların bütün çentik/gesture düzenlerinin doğrulandığı iddia edilmez.

Ek güvenli alan kontrolünde görev AVD'sinin Android `tall` çentik benzetimi açıldı. `dumpsys display`, 108 piksel üst güvenli alan bildirdi. 1080×1920 görünüm yeniden açılıp incelendi: içerik küçülerek güvenli alanın içine yerleşti, üst başlık ve alt düğmeler kesilmedi. Kanıt `build/screenshots/1920/21-safe-area-cutout.png`. Bu benzetim fiziksel çentikli telefon testi değildir. Test sonunda benzetim kapatıldı ve yalnız görev AVD'si durduruldu.

## Üretilen paketler ve açma

| Platform | Tam yol | Durum |
|---|---|---|
| Windows x64 EXE | `C:\Dev\PUNCH_FACTORY\build\windows\PunchFactory.exe` | Üretildi, ZIP'ten izole headless açılış başarılı |
| Gerekli Windows verisi | `C:\Dev\PUNCH_FACTORY\build\windows\PunchFactory.pck` | **EXE ile aynı klasörde kalmalı** |
| Windows ZIP | `C:\Dev\PUNCH_FACTORY\build\PunchFactory-Windows-x64-0.1.0.zip` | EXE, PCK, açma notu ve iki lisans dosyası; 38.159.124 bayt |
| Android debug APK | `C:\Dev\PUNCH_FACTORY\build\android\PunchFactory-debug.apk` | 57.068.873 bayt; imzalandı/doğrulandı, AVD'ye kuruldu ve oynanış test edildi |
| iOS | Paket yok | **BLOCKED / doğrulanmadı:** macOS/Xcode derleme ve cihaz ortamı yok |

Android APK **arm64-v8a ve x86_64** içerir; min API 24, hedef API 36. ARM64 ikilileri fiziksel cihaz hedefi içindir; fiziksel ARM64 cihazda çalıştırıldığı anlamına gelmez. Geliştirme paket kimliği `com.ilkerakbal.punchfactory`; mağaza kaydı veya müsaitliği doğrulanmadı. Mağazaya yükleme yapılmadı.

Windows'ta ZIP'i tek klasöre çıkarıp `PunchFactory.exe` dosyasını açın. Kaynak projeyi Godot Project Manager'a `C:\Dev\PUNCH_FACTORY\project.godot` üzerinden içe aktarın ve F5'e basın. Android APK test cihazına kurulabilir; yeniden üretim/AVD komutları README ve ENVIRONMENT belgelerinde.

Son paketlerin SHA-256 değerleri `build/package-manifest.json` içinde:

- Windows ZIP: `6A62F7E98E3B2F518F5F0644EF8BDBDD8435FECF701C82C30BB9C57CFC8B3710`
- Android APK: `DA6F4725591559B78B8CC319C19344DA2E28982FE0A6B883CD6320239A8A3269`

## Düzeltilen bulgular

- Godot JSON sayı türü farkının izin verilen dönüşleri yanlış reddetmesi düzeltildi.
- Öğretici 2–5'te erken zorunlu yerçekimi/sıra bağımlılığı kaldırıldı; L boşluğunda korunan malzeme görünür hale getirildi.
- Dokunma önizlemesinin sabit parmak uzaklığının alt sırayı erişilemez yapması, alt kenarda uzaklığı azaltarak düzeltildi.
- Bitmiş karta basınca önceki tarifle sürüklemenin devam etmesi engellendi.
- Tabla başlığı/kenar çakışması ve ürün alanı taşması giderildi; uçan parçanın hedef ölçek/yönü montaj yuvasıyla eşlendi.
- Kayıt hatası bildiriminin animasyon tarafından silinmesi önlendi; sonraki başarılı kayda kadar görünür kalır.
- AVD'nin SwiftShader sürücüsündeki shader uniform sınırı nedeniyle boş görüntü oluşması, görev AVD'sinde `-gpu host` kullanılarak çözüldü. Motor veya diğer projelerin ayarları değiştirilmedi.

## Açık sınırlar ve sonraki çalışmalar

- **Fiziksel Android cihaz testi doğrulanmadı.** Dokunmatik kanıt AVD'dir; gerçek parmak ergonomisi, cihaz titreşimi ve hoparlör ses kalitesi ayrıca değerlendirilmelidir. Emülatör `-no-audio` ile çalıştırıldı; ses olayları ve ayarlar uygulandı, işitsel kalite dinleme testi yapılmadı.
- **Windows yerel GUI testi doğrulanmadı.** Windows paket üretimi/izole açılışı doğrulandı; görüntülü oynanış kanıtı Android AVD'dir.
- **iOS build/TestFlight/cihaz testi BLOCKED.** Platformdan bağımsız dokunma ve dikey güvenli alan yapısı hazır; gerçek Apple derlemesi yapılmadı.
- **60 FPS ölçülmedi.** Tasarım hedefidir. Paket debug Android ve release Windows olarak üretildi; fiziksel performans sonucu iddiası yok.
- Host AVD yeniden açılışlarında önbellek shader'ının yeniden derlenmesine ilişkin sürücü uyarısı görülebiliyor; görüntü ve oynanış testlerini engellemiyor. SwiftShader bu ortamda uygun değildir.
- Faz 2'nin ipucu/içerik araçları ve 150 bölüm hedefi, sonraki fazların ekonomi, mod, mağaza/reklam/satın alma kapsamları uygulanmadı. Fiziksel cihaz, erişilebilirlik ve ölçümlü performans çalışmaları yol haritasında tutuldu.

Özgün SVG/Canvas çizimleri ve sentez seslerinin kaynakları, Godot ve bağımlılık bildirimleri `ASSET_LICENSES.md` ile `assets/THIRD_PARTY_NOTICES.txt` içinde. Tam bildirimler Windows teslimi, PCK ve APK içinde bulunur. Gizli anahtar/parola kaynaklara yazılmadı. `.gitignore` motor önbelleği, paketler, yerel AVD, anahtarlar ve geçici test dosyalarını dışlar.
