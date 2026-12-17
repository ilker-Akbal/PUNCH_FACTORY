# PUNCH FACTORY · 1.0.0 · Build 4 yerel çalışma

6×6 tablaya uygun bir kalıp seçin, rengi ve yönü eşleştirip kesin. Kalan taşlar düşer, kesilen parça oyuncağa takılır. Kampanyadaki 300 bölüm, dokuz oyuncak ve üç ek mod Türkçe ve İngilizce oynanır. İlk 200 bölüm Build 3 ile aynı kalır.

[Güncel teslim özeti](docs/GELISTIRME_RAPORU.md)

## Açma ve çalıştırma

Doğrulanan motor: **Godot `4.7.2.stable.official.ed1daf0bf`**, GDScript, **Compatibility / `gl_compatibility`**. Proje 2D Canvas çizimi kullanır; bulmaca sonucu fizik motoruna bağlı değildir.

Godot Project Manager'dan `C:\Dev\PUNCH_FACTORY\project.godot` dosyasını içe aktarın ve **F5** ile çalıştırın. PowerShell'den doğrudan çalıştırmak için:

```powershell
Set-Location C:\Dev\PUNCH_FACTORY
& 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe' --path C:\Dev\PUNCH_FACTORY
```

Windows paketinde `PunchFactory.exe` ile `PunchFactory.pck` yan yana durmalıdır. ZIP’i açıp EXE’yi çalıştırın.

## Kontroller ve oyun akışı

İlk geri bildirim bütün oyuncuların veya platformların doğrulaması değildir. Ek insan değerlendirmesi kapsamı: kesim/katman/pim okunurluğu, zorluk ve eğlence, fabrika/mağaza anlatımı, telefon dokunması, müzik/efekt dengesi ve gerçek cihazda uzun oturum. Headless ve AVD kontrolleri bu değerlendirmelerin yerine geçmez.

Mağazanın Jetonlar ve Elmaslar sekmelerinde üçer tüketilebilir paket bulunur. Fiyatı yalnız mobil mağaza sağlar. Yerel kayıt önce işlem kimliğinin özetini ve bakiyeyi birlikte doğrular. Yedek de doğrulanınca işlem tamamlanır. Hesap veya bulut kaydı olmadığı için cihaz değişiminde veya yeniden kurulumda bu bakiye garanti edilmez. Önceki Destekçi Paketi, Fabrika → Görünümler üzerinden geri yüklenir. Günlük seri 100 Jeton ve 1 Elmas verir. İsteğe bağlı reklamın ödülü 50 Jetondur. Test reklamları kullanılır. Windows’ta mobil ödeme yoktur.

- **Dokunma:** Kalıp kartını alıp tablaya sürükleyin ve bırakın. Önizleme parmağın üstünde görünür; alt sıraya erişim için bu uzaklık tabla alt kenarında azalır. Tabla dışında bırakmak kesim yapmaz.
- **Alternatif:** Bir kalıp kartına, ardından tabladaki hedef hücreye dokunun. Hedef, dönmüş kalıbın sol üst hücresidir.
- **Fare:** Kart seçimi, tıklayarak yerleştirme ve sürükleme desteklenir.
- **Döndür:** İzin verilen bölümlerde seçili kalıbı 90° döndürür. Renk/sembol deseni de döner; aynalama yoktur.
- **İpucu:** O anki tabla, katmanlar, pimler ve kalan tariflerden tamamlanabilir bir yol arar; ilk kesimin kartını, yönünü ve yerini gösterir. Kesimi kendiliğinden yapmaz. Tam yol bulunup güncel denemede teslim kaydı yazıldıktan sonra 2 Elmas harcar. Aynı deneme/tahtadaki ödenmiş ipucunu yeniden açmak ücretsizdir; iptal, UNKNOWN ve eski sonuç ücret üretmez. Arama sırasında geri alma, yeniden başlatma veya normal oyun mümkündür; eski sonuç geçersiz sayılır.
- **Geri Al:** Mevcut tamamlanmamış bulmacadaki son kesimi tabla, tarif miktarı ve montajıyla birlikte geri alır. 1 Elmas harcar ve kaydedilmiş geçmişle yeniden açılışta da çalışır. Ücret ve tahta geri dönüşü birlikte kaydedilir; kayıt hatası ikisini de yayımlamaz. Önceki tamamlanan siparişi, parayı, Rush süresini veya rekorları geri sarmaz.
- **Yeniden Başlat:** Ücretsizdir; aynı bölüm veya mod siparişini başlangıç durumuna getirir. Harcanmış Elması veya Rush süresini iade etmez.
- **Duraklat:** Devam, yeniden başlat, ayarlar veya ana menüye erişim sağlar.

Geçerli önizleme onay işaretleriyle, geçersiz önizleme çarpılarla gösterilir. Dört malzeme rengi ayrıca sembollerle ayırt edilir. Kesme/düşme/montaj animasyonu sırasında ikinci bir kesim kabul edilmez.

İlk bölümler ve yeni mekaniklerin tanıtımları kısa yönlendirmeler gösterir. Metal pimler kesilmez ve sütun yerçekimini bölmelere ayırır. Çift katmanlı hücrelerde alttaki renk/sembol kesimden önce kenar işaretiyle görünür; bir kesim yalnız üst katmanı çıkarır. Bölümler sırayla açılır; tamamlananlar tekrar oynanabilir. Bütün parçalar üretildiğinde ürün tamamlanır; artan malzeme kalabilir. Geçerli kesim kalmazsa “Üretim durdu!” ekranı son kesimi 1 Elmasla geri alma, ücretsiz yeniden başlama ve menüye dönme sunar. Normal bulmacalarda süre, can, enerji veya hamle sınırı yoktur. Jeton yalnız fabrika görünümünü değiştirir; kesim kuralları ve kampanya açılmaları harcamaya bağlı değildir. İpucu ve geri alma ayrı Elmas kaynağını kullanır.

İpucu yalnız doğrulanmış tamamlama yolu bulunca bir konum gösterir. Arama tüm alanı tüketip çözüm bulamazsa geri alma önerilir; süre/düğüm bütçesi dolarsa daha fazla arama gerektiği belirtilir, “çözüm yok” denmez. `project.godot` içindeki `puzzle/hints/node_budget`, `time_budget_ms` ve `slice_ms` ayarları bütçeleri belirler. Varsayılanlar 50.000 düğüm, 1.500 ms toplam ve 3 ms dilimdir; gerçek ölçümler test JSON'larında tutulur.

**Devam et** yarım bulmacayı, yoksa son açık bölümü açar. Ayarlar dil, %125 metin, kontrast, hareket, efekt, müzik, ses ve titreşimi yönetir. Öğretici tekrarı, lisanslar ve yapılandırılmış bağlantılar aynı sayfadadır.

Faz 5'te sembollü alt katman kesiti, belirgin kart/önizleme işaretleri, ortak tema, kısa pres–ayrılma–düşme–montaj sunumu ve özgün ses/müzik vardır. Bütün sunum seçenekleri aynı **650 ms mantıksal hamle kilidini** kullanır. Ses veya animasyon ödül vermez. Mevcut ekonomik haklar şema 7 göçünde korunur. Ekran okuyucu desteği uygulanmamıştır; ek cihaz, dinleme ve geniş oyuncu değerlendirmesi açıktır.

## Elmas ve yardımcılar

| İşlem | Elmas |
|---|---:|
| Yeni profil | +8 |
| 5, 10, …, 300 kalıcı bölüm kimliklerinin ilk tamamlaması | +2 |
| RC2'de ilk kez ödüllenen günlük üçlü, sabit UTC tarihi başına | +1 |
| Geri alma | −1 |
| Başarılı çözüm ipucu teslimi | −2 |
| Yeniden başlatma | 0 |

Kampanya ve başlangıç toplamı 128 Elmas eder. Sonsuz ve Rush Elmas vermez. Aynı deneme ve tahta için ödenmiş ipucu yeniden ücretsiz açılır.

## Fabrika ve koleksiyon

Her yeni kampanya bölümü +100 Jeton ve bir kutu verir. Beş kutu dolduğunda kamyon otomatik çıkar. İlk sevkiyat +1 Prova, ikinci +1 Kurtar verir ve bu sıra sürer. Kampanyanın sonunda 60 sevkiyat ile her güçlendiriciden 30 hak kazanılır.

- **Prova** bir kesim seçtikten sonra taşların nereye düşeceğini gösterir. Başka dene ve Vazgeç aynı tahtadaki hakkı korur. Kes gerçek hamleyi yapar.
- **Kurtar** çıkmazda en yakın çözülebilir konuma döner. Bir hamle yetiyorsa Geri al kullanın. Yalnız başlangıç çözülüyorsa ücretsiz yeniden başlatın.
- Stok varsa bir hak harcanır. Stok yoksa onayla üretip hemen kullanabilirsiniz. Fabrikaya önceden gitmek gerekmez.

| Bant derecesi | Prova | Kurtar | Sıfırdan tam kademe bedeli |
|---|---:|---:|---:|
| 0 | 200 | 300 | — |
| 1 | 175 | 275 | 300 |
| 2 | 150 | 250 | 600 |
| 3 | 125 | 225 | 900 |

Pres, malzeme rafı ve çalışma ışığının en düşük sahiplik derecesi fiyatı belirler. Yükselt yalnız eksik parçaları alır. Özelleştir panelinde 27 kademeyi ve üç oda stilini yönetebilirsiniz. 0 seçimi görünümü kapatır. Odalar ücretsizdir. Sergi için Koleksiyon’da bir oyuncağa, sonra bir yuvaya dokunun. Aynı oyuncak yerindeyse çıkar, başka yuvadaysa takas edilir.

300 ilk bitiriş 30.000 Jeton getirir. Ekipmana bağlı dokuz ayrı makine bonusu 1.800 Jeton verir. Kalıcı kataloğun tamamı 17.100 Jeton tutar. Fazladan üretim yapmadan kalan 14.700 Jetondur.

## Günlük Sipariş, Sonsuz Üretim ve Rush

Üç mod **30 benzersiz kampanya bölümü** tamamlanınca ücretsiz açılır. Her biri ayrı bir deneme saklar; kampanyaya veya başka moda geçmek diğer denemeyi silmez. Mod üretimi kampanya tamamlaması, oda koşulu ilerlemesi veya koleksiyon ürünü açılması sayılmaz. Siparişler kampanyaya eklenmeyen 24 doğrulanmış şablondan hazırlanır: sekizer kolay, orta ve ileri. Her renk varyasyonunun tam çözümü aynı FactoryRules ile doğrulanır; başlangıçta çözülebilirlik, her oyuncu seçiminin çözümü koruduğu anlamına gelmez.

**Günlük Sipariş:** Kolay, orta ve ileri olmak üzere üç farklı sipariş; süre sınırı yoktur. Aynı UTC tarihi ve içerik sürümü aynı üç başlangıcı üretir. Başlatılmış seri gece yarısında veya yeniden açılışta değişmez; eski seriyi bitirmek başladığı tarihin ödülünü verir. Eski denemeyi bırakıp bugüne geçmek açık bir seçimdir. Üçünün tamamı tarih başına bir kez toplam **100 Jeton ve 1 Elmas** (RC2 öncesi ödüllü tarihlerde ek Elmas yok), ara siparişler ve aynı günün tekrarları **0** verir. Ödül kimliği `daily:YYYY-MM-DD` olup içerik sürümü değişse de aynı tarihe yeniden ödeme yapılmaz. Çevrim dışı cihaz tarihi kullanılır; sunucu saati veya doğrulanmış cihaz tarihi yoktur.

**Sonsuz Üretim:** Her tamamlamada yeni, sonlu bir bulmaca başlar. Sipariş 1–5 kolay, 6–15 orta, 16'dan sonrası sınırlı orta/ileri karışımıdır; 6×6 tabla, iki katman, dört renk, üç tarif ve en fazla sekiz başarılı kesim korunur. Kaydedip aynı seriye devam edilebilir veya Seri Bitir seçilebilir. Toplam ürün ve en uzun yardımsız ürün serisi cihazda saklanır. Çözüm gösteren ipucu, gerçekten uygulanan geri alma veya yeniden başlatma o siparişi yardımlı yapar; yardımlı tamamlama temiz seriyi sıfırlar. Başarısız/UNKNOWN ipucu yardım sayılmaz. **Jeton veya Elmas vermez.**

**Rush:** Kısa kolay/orta siparişlerle **90 saniye aktif süre**; her tamamlanan ürün **100 puan**, yarım ürün **0**. Puan Jetondan ayrıdır. Düşünme, sürükleme, geçersiz deneme, ipucu araması ve normal animasyonlar süreyi tüketir. Gerçek içerik hazırlığı sırasında tabla örtülü ve giriş kapalıyken sayaç bekler. Kesim kabul edildiği anda süre pozitifse son ürünü tamamlayan kesim sayılır; animasyonun daha geç bitmesi puanı değiştirmez. Süre bitince yeni kesim kabul edilmez.

Rush duraklatma/arka plan kaydı tablayı örter ve kalan süreyi saklar. Temiz `PAUSED` kaydından aynı süreyle devam edilir; temiz duraklatma olmadan kapanmış `ACTIVE` koşu kesintiye uğramış olarak biter ve kalıcı puanı korunur. Geri alma, yeniden başlatma ve yükleme süre eklemez. Yardım işareti koşu boyunca kalır; en iyi puan ve yardımsız en iyi puan ayrı yerel rekorlardır. Tekrar Dene aynı tohumla yeni koşu, Yeni Koşu farklı tohumla yeni koşu başlatır. **Rush Jeton veya Elmas vermez.**

Kutu ve makine ödülleri günlük seriyle, Sonsuz ile veya Rush ile kazanılmaz.

## Kayıt

Kayıt `user://progress.json` konumunda, doğrulanmış `.bak` yedeğiyle saklanır. Şema 7, kampanya sürümü 1.0.0 kullanılır.

Şema 6 önce eski fiyat ve 200 bölüm sınırıyla doğrulanır. Ödenmiş oda giderleri bir kez geri alınır, hak edilmiş sevkiyatlar ve eksik makine bonusları tanınır. 200 bölümü tamamlayan 201 ile devam eder.

Geçerli kesim animasyondan önce tek mantıksal durum olarak kaydedilir. Kampanya son kesiminde tamamlanma, ilk ödül, ödül kimliği, koleksiyon ve sonraki bölüm aynı işleme girer. Günlük serinin son bulmacası/tamamlanması/ödülü; Sonsuz sayacı/sonraki siparişi; Rush puanı/sipariş kimliği de tek profil işlemidir. Satın alma jeton düşümünü ve sahipliği birlikte kaydeder. `ProfileTransactions`, aday profili yalnız `SaveStore` başarıyla yazdıktan sonra yayımlar; kayıt hatasında önceki profil korunur ve yeniden deneme ikinci kez ücret/ödül oluşturmaz. Bulmaca geçmişi ekonomi, süre, yardım işareti veya rekorları içermez.

Bozuk veya ekonomik/mod açısından tutarsız ana kayıt, tek bir sağlam yedek profil görüntüsüne döner; yeni cüzdanla eski günlük ödül listesi birleştirilmez. Uyumsuz kampanya bölümünde yalnız o aktif deneme yeniden başlar. Devam eden modların saklanmış başlangıçları güncel şablon havuzundan yeniden seçilmez. Testler oyuncu kaydı yerine işlem kimliğine özel geçici dizin kullanır.

0.1.0 ve 0.2.0 kayıtları gerçek eski şemalarından otomatik göç eder. Geçerli, benzersiz tamamlanmış kimlik sayısı × 100 Jeton bir kez verilir: 0/7/30/150 bölüm için 0/700/3.000/15.000. Koleksiyon yalnız bu bölümlerin gerçek ürün eşleşmelerinden kurulur. Göç sürümü ve ödül kimlikleri aynı kayda girer; yeniden açılış harcanmış parayı geri yükseltmez. Eski hak ediş tek toplu bildirimle sunulur.

Eski şemaların ilerlemesi kendi sürüm sınırına tabidir. Ücretli ipuçları, geçerli tahta, üretim, harcama ve mağaza kredileri tek profil halinde korunur.

## Test ve yerel paket üretimi

Önce merkezi Android kurallarını ve projeye özel yerel ortam kaydını okuyun. Godot 4.7.2 ve Compatibility kullanın. Örnek komutlarda çalışma dizini proje köküdür.

```powershell
python tools/run_headless_rc.py
python tools/build_rc.py --target debug --out build/b4/packages
python tools/build_rc.py --target windows --out build/b4/packages
python tools/verify_workshop_packages.py --out build/b4/packages
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools/windows-smoke.ps1 -ZipPath build/b4/packages/PunchFactory-Windows-x64-1.0.0.zip
```

| Araç | Kapsam |
|---|---|
| `tools/validate_build4.gd` | Dondurulmuş profiller, önizleme, kurtarma ve ekonomi |
| `tools/validate_core.gd` | Üst katman kesimi, pim bölmeleri, dönüş, geri alma ve eski 30 bölümün kayıtlı durum/hamle izleriyle gerileme kontrolü |
| `tools/validate_content.gd` | 300 tam çözüm, mekanik sırası, ürün/yuva uyumu, geçersiz şema ve renk değişimi kopyaları |
| `tools/validate_solver.gd` | Başlangıç/alternatif durum çözümleri, doğrulanmış tam yol, SOLVED/UNSOLVABLE/UNKNOWN ayrımı, bütçe ve iptal |
| `tools/validate_save.gd` | Gerçek 0.1.0 göçü; yedek/bozulma, katman/pim/geçmiş, 300 bölümde kayıt/devam, tekil tamamlama |
| `tools/validate_input.gd` | Sentetik `InputEventScreenTouch`/`ScreenDrag`, fare, çoklu dokunma, iptal, alt sıra ve işlem kilidi |
| `tools/validate_hint_ui.gd` | Arama sonucu, görsel ipucu seçimi ve durum değişikliğinde eski sonucun geçersiz kalması |
| `tools/validate_economy.gd` | Katalog toplamı, 150 ilk ödül, harcama rotası, oda koşulları, belirli hedefe çift satın alma, görünüm ve sergi sahipliği |
| `tools/validate_transactions.gd` | 0.1/0.2 hak edişi, kalıcı alışveriş, kayıt hatası/yeniden deneme, işlem kesilmesi, tutarlı yedek ve geri alma/ekonomi ayrımı |
| `tools/validate_phase3_ui.gd` | Gerçek ekran/oturum entegrasyonu, sonuç ödülü, fabrika/koleksiyon geçişi ve aktif denemenin korunması |
| `tools/validate_factory_ui.gd` | Gerçek satın alma düğmesinde aynı hedefe çift etkinleştirme, açık sonraki önizleme, ücretsiz görünüm ve sergi takası |
| `tools/validate_mode_content.gd` | Ayrı 24 şablon, deterministik seçim/renk varyasyonları, her tam çözüm ve sınırlı yedek üretim |
| `tools/validate_modes.gd` | Mod erişimi/ayrımı, günlük tarih/ödül, Sonsuz sayaç/yardım, Rush puan/tekrar ve sürümlü rekor |
| `tools/validate_rush_clock.gd` | Enjekte edilmiş monotonik saatle süre sınırları, duraklatma, yükleme ve son kesim kabulü |
| `tools/validate_phase4_persistence.gd` | Gerçek şema 3 göçü, günlük gelir toplamları, atomik mod işlemlerinde yazma hatası, tek profil yedeği ve ACTIVE/PAUSED ayrımı |
| `tools/validate_phase4_ui.gd` | Mod ekranları ve gerçek oturum/kayıt entegrasyonu; sentetik giriş headless kapsamındadır |
| `tools/validate_presentation.gd` | Sunum profilleri arasında aynı 650 ms kabul sınırı, son milisaniye Rush, ayarlar ve kayıt |
| `tools/validate_game_text.gd` | 300 başlangıç ve oyun durum metinleri; TR/EN normal/büyük yazıda tabla sınırı |
| `tools/validate_menu_text.gd` | 96 menü/ayar durumu ve 968 başlığın kendi düğme sınırları içinde kalması |
| `tools/validate_audio.gd` | Master/Music/SFX, ses havuzu, sessizlik, yaşam döngüsü ve gerçek motor miks yakalaması |
| `tools/check_contrast.py` | Temadaki 34 metin, kontrol ve durum renk çiftinin hesaplanmış kontrastı |

Bu giriş testi sentetik olayları headless ortamda üretir. Android AVD dokunmatik ve ekran testleri ayrıca yürütülür; sonuçları teslim raporuna yazılır.

`windows-smoke.ps1`, oluşturulan ZIP'i `.local/` altında ayrı bir dizine çıkarır ve paketteki EXE'yi `--headless --quit-after 10` ile çalıştırır. Alt sürecin kayıt konumu izoledir; gerçek oyuncu kaydına dokunmaz. EXE/PCK'nin kaynak proje olmadan açılışını ve hata günlüğünü kontrol eder; Windows görsel/fare doğrulaması değildir. Günlük: `build/logs/windows-package-smoke.log`.

`verify_workshop_packages.py` iki paketin kaynak eşleşmesini, ürün kimliklerini, APK imzasını ve dosya içeriklerini sınar. Windows ZIP yanında `windows/` içinde EXE/PCK, `android/` içinde debug APK bulunur.

## iOS derleme ve TestFlight

[PUNCH FACTORY iOS](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/workflows/ios.yml) iş akışı yeni bir macOS çalışma alanında `bash tools/ios/setup.sh`, `bash tools/build_ios_rc.sh simulator 1`, `python3 tools/ios/simulator.py` ve `bash tools/build_ios_rc.sh device 1` komutlarını uygular. Buradaki 1 yerel deneme numarasıdır. İmzalanmamış CI çalışmaları kendi sıra numarasını kullanır. Simülatör için Godot 4.7.2'nin x86_64 kitaplığı ve geçici test kaydı kullanılır. arm64 cihaz paketi test aracını içermez. Mağaza sürümü 1.0.0, cihaz aileleri iPhone ve iPad'dir. Alt sınır iOS 16 olarak seçildi çünkü makbuz doğrulamasında [StoreKit AppTransaction.shared](https://developer.apple.com/documentation/storekit/apptransaction/shared) kullanılır.

`native/ios/application.json` yalnız bu oyunun kimliğini ve paket sürümlerini tutar. `tools/ios/attach.rb` Swift ve Objective-C++ köprüsünü ve Swift paketlerini doğrudan dışa aktarılan uygulama hedefine bağlar. `data/store_catalog.json` içindeki `com.ilkerakbal.punchfactory.supporter_pack` tüketilemeyen üründür. Pastel Atölye, Vitray Galeri ve Retro Sevkiyat görünümlerini açar. StoreKit 2 yalnız altı tüketilebilir paket için fiyat ister. Otomatik sağlayıcı sonuçlarını Apple sandbox ödemesi olarak değerlendirmeyin.

Bu adayda [Google test reklamı](https://developers.google.com/admob/ios/test-ads) kullanılır. `test_gad_app_id` alanı Info.plist içindeki `GADApplicationIdentifier` değerine, `ios_rewarded_unit` ödüllü birime karşılık gelir. Üretimde bu uygulamaya ait iki kimlik, hedef kitle, yaş ayarları ve [UMP mesajları](https://developers.google.com/admob/ios/privacy) doğrulanmalıdır. SDK yalnız UMP izin verdiğinde reklam ister. Gerçek destek ve gizlilik adresleri doğrulanana kadar alanlar boş kalır.

### İmzalı teslim

Yalnız `main` dalında elle başlatılan `testflight` seçeneği teslim yapar. GitHub Actions Secret değerleri şu kaynaklardan sağlanır.

| Ad | İçerik |
|---|---|
| `IOS_DISTRIBUTION_P12_BASE64` | 4WNJT722WH takımına ait Apple Distribution sertifikası ve özel anahtarının parolalı PKCS#12 dosyası, Base64 |
| `IOS_DISTRIBUTION_PASSWORD` | PKCS#12 parolası |
| `IOS_APPSTORE_PROFILE_BASE64` | Aynı sertifikayı içeren, yalnız `com.ilkerakbal.punchfactory` için App Store Connect dağıtım profili, Base64 |
| `ASC_KEY_ID`, `ASC_ISSUER_ID` | Mevcut uygulamayı okuyabilen ve yükleme yetkisi olan takım API anahtarının kimliği ve issuer kimliği |
| `ASC_PRIVATE_KEY_BASE64` | Karşılık gelen .p8 dosyası, Base64 |

Teslim betiği mevcut 6846812876 kaydını, SKU'yu ve dili denetler. iOS build listesinden ve geçmiş yüklemelerden bir sonraki tamsayıyı seçer ve yükleme öncesi yeniden kontrol eder. Android kodunu kullanmaz. Arşiv, IPA ve imzalar doğrulandıktan sonra Apple işlem sonucu ve iç/dış TestFlight durumları `build/ios/evidence/testflight.json` dosyasına kaydedilir. Test gruplarına dağıtım ve App Review gönderimi otomatik yapılmaz.

## İzole Android kontrolü

Önce `DEV_ANDROID_RULES.md` ve Git dışında kalan `ANDROID_ENV.local.md` kaydını doğrudan diskten okuyun. Yalnız projeye ayrılmış mevcut `PunchFactory_Phase1` AVD’si, `emulator-5570` seri numarası ve ortak SDK/JDK/Gradle kullanılır. Dışa aktarma sırasında emülatörü çalıştırmayın.

`tools/android.ps1 -Action Start -Gpu host` mevcut AVD’yi penceresiz açar. `tools/validate_workshop_android.py` yalnız yedeği alınmış sentetik QA kayıtlarıyla çalışır. Gerçek profil üzerinde çalıştırmayın. Dil, yüksek kontrast ve boyut seçenekleri `--language en --large --tall` veya `--tablet` şeklinde verilebilir. `--flows rush` gerçek zamanı ölçer. İş bitiminde test yedeğini ve ekran ölçülerini geri yükleyin, `tools/android.ps1 -Action Stop` ile yalnız görev AVD’sini kapatın.

## Kaynak yapısı

### İçerik araçları

Araçlar oyuna geliştirme ekranı eklemez. Proje kökünden Godot'u headless çalıştırın; `--` sonrasındaki seçenekler araca aittir:

```powershell
$godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --script res://tools/content_tool.gd -- list
& $godot --headless --path . --script res://tools/content_tool.gd -- validate
& $godot --headless --path . --script res://tools/content_tool.gd -- replay --level 116
& $godot --headless --path . --script res://tools/content_tool.gd -- replay --level 116 --steps 1 --output res://build/test-results/state116.json
& $godot --headless --path . --script res://tools/content_tool.gd -- solve --level 116 --nodes 50000 --time-ms 1500
& $godot --headless --path . --script res://tools/content_tool.gd -- solve --level 116 --state build/fixtures/level116-en.json --nodes 50000 --time-ms 1500
& $godot --headless --path . --script res://tools/content_tool.gd -- solve --level 116 --state res://build/test-results/state116.json --output res://build/test-results/solution116.json
& $godot --headless --path . --script res://tools/author_build4.gd
```

`--state`, ham oyun durumu, doğrulanabilir SaveStore zarfı veya replay çıktısı alır. Geçersiz durum sessizce sıfırlanmaz. `replay`, kayıtlı çözümü (isteğe bağlı `--steps` adımını); `solve`, mevcut durumu kullanır. Sonuç JSON'unda `SOLVED`, `UNSOLVABLE` veya `UNKNOWN` ayrılır. Çıkış kodları: 0 doğrulanmış sonuç, 2 bütçesi dolan UNKNOWN, 1 hatalı girdi. `validate`, 300 bölümün şemasını, birebir/renk değişimi kopyalarını ve tam çözümleri denetler. Build 4 aracı yalnız son 100 kaydı üretir ve yolları FactoryRules ile doğrular. Arama verimliliği insan zorluğu veya eğlence ölçümü değildir.

| Yol | Sorumluluk |
|---|---|
| `scripts/core/rules.gd` | Sahne bağımsız deterministik kurallar, katmanlar, pim bölmeleri ve durum dönüşümleri |
| `scripts/core/solver.gd` | Canlı durumu değiştirmeyen, dilimlerle yürüyen deterministik arama ve tam yol doğrulaması |
| `scripts/core/economy.gd`, `data/factory_catalog.json` | Bulmacadan bağımsız saf ekonomi dönüşümleri; tek ödül/fiyat kaynağı ve kalıcı kimlikler |
| `scripts/core/order_generator.gd`, `data/mode_templates.json` | Ayrı şablon havuzu, deterministik ve çözümü doğrulanan sipariş başlangıçları |
| `scripts/core/mode_rules.gd`, `scripts/services/rush_clock.gd` | Saf mod komutları, yardım/puan/rekor işlemleri ve süreç içi monotonik aktif süre |
| `scripts/services/profile_transactions.gd` | Kampanya/fabrika/mod adayını doğrulanmış bütün profil kaydından sonra yayımlama |
| `scripts/game_session.gd` | Tek kesim komutu, animasyon kilidi, geri alma ve kapanmış deneme |
| `data/levels.json`, `data/products.json` | Bölüm, tarif, çözüm, sıkışma yolu ve montaj yuvası verileri |
| `data/translations.json`, `scripts/services/localization.gd` | TR/EN anahtarları; bölüm adı/amacı verilerinin çeviri kayıtları |
| `scripts/ui/` | Dokunma/fare yönlendirme, tabla, ürün, kalıp kartları ve ekranlar |
| `scripts/services/save_store.gd`, `sound_bank.gd` | Yerel kayıt ve üretilen ses/titreşim |
| `tools/` | Headless doğrulama, paketleme ve görev AVD'si |

`author_build4.gd` kaynak satırlarını ayrı aday dosyada sınar. İlk 200 bölümün imzaları ve çözüm bağlamları Build 3 temeliyle karşılaştırılır. Yalnız 200 kayıtlı özgün tabana `--append` uygulanabilir.

Performans hedefi **58 FPS / p95≤20 ms** olarak kalır. `build_phase6_perf.py --tag benzersiz-ad --study final` tek release APK içinde kontrol, bulmaca, standart/düşük efektli fabrika, yeni görünümler ve Rush koşullarını üretir. `run_phase6_perf.py` 10 saniye ısınma +30 saniye örnekleme kullanır. Monotonik process başlangıç aralıkları CPU/GPU/sunum süresi değildir. Bellekte tutulan olay süreleri, planlanan/gönderilen girişler ve kabul edilen işlemler ham JSON'a kaydedilir; sonuçlar koşul bittikten sonra çıkarılır. Normal oyuncu oturumları izlenmez. Standart/düşük aynı APK ve başlangıç profiliyle karşılaştırılır; eski ayrı APK ölçümlerinin sınırları korunur.

Teknik ayrıntılar DESIGN, bölüm verileri ve araçlarda tutulur; güncel teslim sonucu için yalnız [GELISTIRME_RAPORU.md](docs/GELISTIRME_RAPORU.md) yeterlidir. Özgün varlıklar ve Godot lisans bilgileri `docs/ASSET_LICENSES.md` içindedir. Geliştirme sonundaki insan değerlendirme listesi ROADMAP'tedir; şimdi oynama onayı beklenmez.
