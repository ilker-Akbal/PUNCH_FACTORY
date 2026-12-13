# PUNCH FACTORY — 1.0.0-rc2

PUNCH FACTORY, dikey ekranda oynanan bir oyuncak üretim bulmacasıdır. 6×6 malzeme tablasından tariflere uygun parçalar kesilir; kalan malzemeler aşağı düşer ve parçalar oyuncağın yuvalarına monte edilir. Kampanya 200 sabit bölüm ve dokuz ürün içerir. Sabit pimler, iki katmanlı malzemeler, Elmasla ipucu, üç fabrika alanı, kozmetik geliştirmeler ve koleksiyon korunur. Günlük Sipariş, Sonsuz Üretim, 90 saniyelik Rush ve cihazdaki kişisel rekorlar ayrı saklanır. Arayüz Türkçe ve İngilizcedir; ilk 150 bölümün bütün veri nesneleri değişmez. Yeni 151–200 siparişleri mevcut kuralları birleştirir; son bölüm Usta Üretim Siparişi'dir.

**Güncel durumun tek giriş noktası [GELISTIRME_RAPORU.md](docs/GELISTIRME_RAPORU.md)** dosyasıdır. Test/paket sonuçları ve sınırlar bu kısa özette güncellenir. İlk kullanıcı değerlendirmesi alındı; çekirdek oyun beğenildi. Kaybetme, yardımcı ekonomisi ve fabrikanın anlatımı için RC2 revizyonu uygulanır. Ara oynama onayı beklenmez. Headless veya AVD başarısı insan değerlendirmesi değildir.

## Açma ve çalıştırma

Doğrulanan motor: **Godot `4.7.2.stable.official.ed1daf0bf`**, GDScript, **Compatibility / `gl_compatibility`**. Proje 2D Canvas çizimi kullanır; bulmaca sonucu fizik motoruna bağlı değildir.

Godot Project Manager'dan `C:\Dev\PUNCH_FACTORY\project.godot` dosyasını içe aktarın ve **F5** ile çalıştırın. PowerShell'den doğrudan çalıştırmak için:

```powershell
Set-Location C:\Dev\PUNCH_FACTORY
& 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe' --path C:\Dev\PUNCH_FACTORY
```

Windows paketini `build\windows\PunchFactory.exe` ile açın. **Yanındaki `PunchFactory.pck` gereklidir; yalnız EXE'yi taşımayın.** ZIP içeriğini aynı klasöre çıkarın.

## Kontroller ve oyun akışı

İlk geri bildirim bütün oyuncuların veya platformların doğrulaması değildir. Ek insan değerlendirmesi kapsamı: kesim/katman/pim okunurluğu, zorluk ve eğlence, fabrika/mağaza anlatımı, telefon dokunması, müzik/efekt dengesi ve gerçek cihazda uzun oturum. Headless ve AVD kontrolleri bu değerlendirmelerin yerine geçmez.

Destekçi Paketi, Pastel Atölye/Vitray Galeri/Retro Sevkiyat adlı üç yeni kozmetik görünüm içerir. Fiyat yalnız mobil mağazadan gelir. Günlük seri temel 100 Jetonu reklamsız verir; tamamlanmış serinin sonuç ekranında isteğe bağlı +50 bonus reklamı bulunur. Bu adayda resmî test reklamları kullanılır; gerçek mağaza ürünü ve üretim bilgileri doğrulanmadığı için satın alma kullanılamaz. Windows'ta mobil hizmetler yoktur; önizleme ve çevrim dışı oyun çalışır.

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

**Devam Et**, kayıtlı aktif denemeyi açar; aktif deneme yoksa son açılan bölümü başlatır. Ayarlar; TR/EN, normal/%125 büyük yazı, yüksek kontrast, azaltılmış hareket, standart/düşük efekt, ayrı müzik/efekt düzeyi, ana ses ve titreşim içerir. Uzun menüler kaydırılır; oyun tablası ve temel kontroller birlikte görünür. Ayarlar aktif bulmacayı veya duraklatılmış Rush süresini sıfırlamaz. Ana menüden erişilen **Öğreticiyi Tekrar Oyna**, tamamlananları ve ayarları koruyarak aktif kampanya denemesinin yerine 1. bölümü başlatır.

Faz 5'te sembollü alt katman kesiti, belirgin kart/önizleme işaretleri, ortak tema, kısa pres–ayrılma–düşme–montaj sunumu ve özgün ses/müzik vardır. Bütün sunum seçenekleri aynı **650 ms mantıksal hamle kilidini** kullanır. Ses veya animasyon ödül vermez. Mevcut ekonomik haklar şema 6 göçünde korunur. Ekran okuyucu desteği uygulanmamıştır; ek cihaz, dinleme ve geniş oyuncu değerlendirmesi açıktır.

## Elmas ve yardımcılar

| İşlem | Elmas |
|---|---:|
| Yeni profil | +8 |
| 5, 10, …, 200 kalıcı bölüm kimliklerinin ilk tamamlaması | +2 |
| RC2'de ilk kez ödüllenen günlük üçlü, sabit UTC tarihi başına | +1 |
| Geri alma | −1 |
| Başarılı çözüm ipucu teslimi | −2 |
| Yeniden başlatma | 0 |

Başlangıç dahil kampanya toplamı 88 Elmas'tır. Sonsuz/Rush Elmas vermez; Elmas satın alma ürünü veya yeni reklam konumu yoktur. Bu başlangıç dengesi insan zorluk değerlendirmesiyle optimum ilan edilmez. Şema 5→6 göçünde 8 başlangıç ve gerçekten tamamlanmış ödüllü kimlikler başına 2 Elmas bir kez verilir: 0/7/30/150/200 bölüm için 8/10/20/68/88. Eski günlükler geriye dönük veya tekrarla Elmas vermez. Sıfır bakiye korunur; cüzdan bulmaca geçmişinin dışındadır.

## Fabrika ve koleksiyon

Ana menüden Devam Et, Bölümler, Modlar, Fabrika, Koleksiyon ve Ayarlar açılır. Aktif bölümden fabrikaya veya koleksiyona gidip Devam Et ile dönmek tabla, tarif, montaj ve geri alma geçmişini korur. Kampanya sonuç ekranı ilk tamamlamada **+100 Jeton**, tekrarda ödülün önceden alındığını gösterir; yeni ürün açıldıysa bildirir. Sonraki Bölüm ile hızlıca devam edilebilir; Fabrikaya Git zorunlu değildir.

Fabrikanın amacı: **Ürettiğin oyuncaklarla koleksiyonunu tamamla, kazandığın Jetonlarla kendi fabrikanı geliştir.** İlk ziyaret rehberi gerçek fiyatı ve mevcut/sonraki görünümü gösterir; satın alma kendiliğinden yapılmaz. Koleksiyon /9, sahip olunan kademe /27 ve oda /9 sayaçları eski görünüm seçildiğinde azalmaz. İsteğe bağlı temalar bu sayıya dahil değildir. Sıradaki hedef gerçek bölüm koşulu, bedel ve bakiyeyi gösterir.

Yeni profil **0 Jeton** ile başlar. Her benzersiz kampanya bölümünün ilk tamamlaması 100 kazandırır; aynı kalıcı bölüm kimliği tekrar gelir üretmez. Ödül ve tüm fiyatların tek kaynağı `data/factory_catalog.json` dosyasıdır.

| Alan | Açılma koşulu ve ayrı bedel | Nesneler | Nesne başına kademe 1 / 2 / 3 |
|---|---|---|---|
| Montaj Atölyesi | Başlangıçta açık, ücretsiz | Pres tezgâhı, malzeme rafı, çalışma ışığı | 100 / 200 / 300 |
| Sergi Salonu | 20 benzersiz bölüm + 300 Jeton | Vitrin, sergileme kaidesi, tavan aydınlatması | 200 / 400 / 600 |
| Sevkiyat Atölyesi | 60 benzersiz bölüm + 600 Jeton | Paketleme masası, koli rafı, dekoratif taşıma ünitesi | 400 / 800 / 1.200 |

Fiyatlar her kademeye geçerken ayrıca ödenir. Dokuz nesnenin 27 geliştirmesi **12.600**, oda açılışları **900**, eski katalog toplamı **13.500 Jeton** tutar. Oda koşulları 20 ve 60 olarak kalır; eski fiyatlar değişmez.

Her odaya bir isteğe bağlı görünüm eklenir: Montaj için **Bakır Atölye / 100 benzersiz bölüm**, Sergi için **Modern Galeri / 150 bölüm**, Sevkiyat için **Gece Sevkiyatı / 180 bölüm**. İlgili oda açık olmalı; her görünüm **1.500 Jeton** tutar. Duvar, zemin ve sabit dekor değişir; nesne kademeleri, sergiler, malzeme renkleri ve bulmaca kuralları korunur. Varsayılan ve satın alınmış görünüm arasında geçiş ücretsizdir. Kampanyaya devam için görünüm almak gerekmez.

Genişletilmiş katalog **18.000 Jeton**; 200 ilk tamamlamanın geliri **20.000**, tamamı satın alındığında kalan **2.000**'dir. Önce eski kataloğu bitiren örnek rota: 135 bölümde eski katalog/bakiye 0; 150'de Bakır, 165'te Modern, 180'de Gece/bakiye 0; 200'de bakiye 2.000. Bu sıra zorunlu değildir. Hesaplar gerçek üretim ödül ve satın alma komutlarıyla sınanır.

Nesne seçimi mevcut görünümü, sonraki kademe önizlemesini ve fiyatı gösterir. Satın alma belirli nesne/kademeyi hedefler. Sahip olunan en yüksek kademe ile kullanılan görünüm ayrı kaydedilir; önceki görünüm veya kurulmamış görünüm ücretsiz seçilebilir. Her kademede sahne ayrıntıları değişir. Hareketli nesneler yalnız dekorasyondur; otomatik üretim veya çevrim dışı gelir yoktur.

Bir ürünü isteyen herhangi bir bölümü ilk kez bitirmek o ürünün tek koleksiyon kartını açar. Kartlar mevcut ürün kimliklerini ve çizimini kullanır; kilitli silüet, açılma koşulu ve büyük önizleme gösterilir. Açılmış Sergi Salonu üç sabit yuva sunar. Koleksiyondaki ürünleri yerleştirmek, değiştirmek ve kaldırmak ücretsizdir; başka yuvadaki ürün seçilirse yerler takas edilir. Kopya ürün oluşmaz ve yuvadan kaldırmak koleksiyon sahipliğini silmez.

## Günlük Sipariş, Sonsuz Üretim ve Rush

Üç mod **30 benzersiz kampanya bölümü** tamamlanınca ücretsiz açılır. Her biri ayrı bir deneme saklar; kampanyaya veya başka moda geçmek diğer denemeyi silmez. Mod üretimi kampanya tamamlaması, oda koşulu ilerlemesi veya koleksiyon ürünü açılması sayılmaz. Siparişler kampanyaya eklenmeyen 24 doğrulanmış şablondan hazırlanır: sekizer kolay, orta ve ileri. Her renk varyasyonunun tam çözümü aynı FactoryRules ile doğrulanır; başlangıçta çözülebilirlik, her oyuncu seçiminin çözümü koruduğu anlamına gelmez.

**Günlük Sipariş:** Kolay, orta ve ileri olmak üzere üç farklı sipariş; süre sınırı yoktur. Aynı UTC tarihi ve içerik sürümü aynı üç başlangıcı üretir. Başlatılmış seri gece yarısında veya yeniden açılışta değişmez; eski seriyi bitirmek başladığı tarihin ödülünü verir. Eski denemeyi bırakıp bugüne geçmek açık bir seçimdir. Üçünün tamamı tarih başına bir kez toplam **100 Jeton ve 1 Elmas** (RC2 öncesi ödüllü tarihlerde ek Elmas yok), ara siparişler ve aynı günün tekrarları **0** verir. Ödül kimliği `daily:YYYY-MM-DD` olup içerik sürümü değişse de aynı tarihe yeniden ödeme yapılmaz. Çevrim dışı cihaz tarihi kullanılır; sunucu saati veya doğrulanmış cihaz tarihi yoktur.

**Sonsuz Üretim:** Her tamamlamada yeni, sonlu bir bulmaca başlar. Sipariş 1–5 kolay, 6–15 orta, 16'dan sonrası sınırlı orta/ileri karışımıdır; 6×6 tabla, iki katman, dört renk, üç tarif ve en fazla sekiz başarılı kesim korunur. Kaydedip aynı seriye devam edilebilir veya Seri Bitir seçilebilir. Toplam ürün ve en uzun yardımsız ürün serisi cihazda saklanır. Çözüm gösteren ipucu, gerçekten uygulanan geri alma veya yeniden başlatma o siparişi yardımlı yapar; yardımlı tamamlama temiz seriyi sıfırlar. Başarısız/UNKNOWN ipucu yardım sayılmaz. **Jeton veya Elmas vermez.**

**Rush:** Kısa kolay/orta siparişlerle **90 saniye aktif süre**; her tamamlanan ürün **100 puan**, yarım ürün **0**. Puan Jetondan ayrıdır. Düşünme, sürükleme, geçersiz deneme, ipucu araması ve normal animasyonlar süreyi tüketir. Gerçek içerik hazırlığı sırasında tabla örtülü ve giriş kapalıyken sayaç bekler. Kesim kabul edildiği anda süre pozitifse son ürünü tamamlayan kesim sayılır; animasyonun daha geç bitmesi puanı değiştirmez. Süre bitince yeni kesim kabul edilmez.

Rush duraklatma/arka plan kaydı tablayı örter ve kalan süreyi saklar. Temiz `PAUSED` kaydından aynı süreyle devam edilir; temiz duraklatma olmadan kapanmış `ACTIVE` koşu kesintiye uğramış olarak biter ve kalıcı puanı korunur. Geri alma, yeniden başlatma ve yükleme süre eklemez. Yardım işareti koşu boyunca kalır; en iyi puan ve yardımsız en iyi puan ayrı yerel rekorlardır. Tekrar Dene aynı tohumla yeni koşu, Yeni Koşu farklı tohumla yeni koşu başlatır. **Rush Jeton veya Elmas vermez.**

200 kampanya ve genişletilmiş katalog sonrası bakiye **2.000**, bunlara ek 7 farklı günlük seriyle **2.700**, 30 farklı günlük seriyle **5.000** olur. Aynı bölüm veya günlük tarihin tekrarı ek gelir sağlamaz.

## Kayıt

Oyuncu kaydı değişmeyen `user://progress.json` konumundadır. Windows: `%APPDATA%\Godot\app_userdata\PUNCH FACTORY\progress.json`. Aynı klasörde doğrulanmış `.bak` yedeği tutulur. Şema **6 / kampanya içerik sürümü 0.6.0**; kampanya `profile.active`, diğer denemeler `profile.modes.daily/endless/rush` alanındadır. Başlangıç verileri, katmanlar, pimler, tarifler, montaj ve geçmiş kaydedilir. Ekonomi ayrı `profile.economy` alanındadır. `profile.commerce`, doğrulanmış mağaza haklarını, premium seçimleri ve günlük reklam işlem kimliklerini tutar. `rewarded_daily_bonus_ids` gelir eşitliğine katılır. Şema 5→6 göçü ayrı `profile.assists` Elmas defterini, deneme/teslim ve rehber kayıtlarını ekler. Şema 4 göçü boş ticaret alanlarını ekler; önceki gelir, harcama, görünüm, mod ve ayarları yeniden üretmez. Mod üretici/kural/rekor sürümleri değişmez.

0.5.0'ın 150 bölüm + eski tam katalog + 1.500 Jeton profili güncellenince aynı 1.500 bakiye ve sahipliği korur, 151 açılır, yeni görünümler satın alınmış sayılmaz. Yeni 50 bölümün geliri güncellemede verilmez. Genel kampanya sürümü değişse de bölüm imzası eşleşen aktif deneme/geçmiş korunur. Kampanya sonu gerçek 200 tamamlanmış kimliği kontrol eder; 201'e gitmez. Bölüm listesi 50 yeniden kullanılan düğmeyle kayar; İlk/Açık bölüm/Son kısayolları vardır.

Geçerli kesim animasyondan önce tek mantıksal durum olarak kaydedilir. Kampanya son kesiminde tamamlanma, ilk ödül, ödül kimliği, koleksiyon ve sonraki bölüm aynı işleme girer. Günlük serinin son bulmacası/tamamlanması/ödülü; Sonsuz sayacı/sonraki siparişi; Rush puanı/sipariş kimliği de tek profil işlemidir. Satın alma jeton düşümünü ve sahipliği birlikte kaydeder. `ProfileTransactions`, aday profili yalnız `SaveStore` başarıyla yazdıktan sonra yayımlar; kayıt hatasında önceki profil korunur ve yeniden deneme ikinci kez ücret/ödül oluşturmaz. Bulmaca geçmişi ekonomi, süre, yardım işareti veya rekorları içermez.

Bozuk veya ekonomik/mod açısından tutarsız ana kayıt, tek bir sağlam yedek profil görüntüsüne döner; yeni cüzdanla eski günlük ödül listesi birleştirilmez. Uyumsuz kampanya bölümünde yalnız o aktif deneme yeniden başlar. Devam eden modların saklanmış başlangıçları güncel şablon havuzundan yeniden seçilmez. Testler oyuncu kaydı yerine işlem kimliğine özel geçici dizin kullanır.

0.1.0 ve 0.2.0 kayıtları gerçek eski şemalarından otomatik göç eder. Geçerli, benzersiz tamamlanmış kimlik sayısı × 100 Jeton bir kez verilir: 0/7/30/150 bölüm için 0/700/3.000/15.000. Koleksiyon yalnız bu bölümlerin gerçek ürün eşleşmelerinden kurulur. Göç sürümü ve ödül kimlikleri aynı kayda girer; yeniden açılış harcanmış parayı geri yükseltmez. Eski hak ediş tek toplu bildirimle sunulur.

**0.3.0 şema 3 göçü geçmiş gelirini yeniden vermez.** Harcanmış bakiye, sahiplik/görünüm, koleksiyon/sergiler, kampanya denemesi/geçmişi ve ayarlar aynen korunur; yalnız boş mod alanları ve günlük ödül listesi eklenir. Eski tamsayı hücreler tek katmana çevrilir; parmak izi eşleşen aktif deneme/geçmiş korunur. Gerçek eski kayıtlar `tests/fixtures/v0.1.0/`, `v0.2.0/` ve `v0.3.0/`, eski paketler `build/archive/` altındadır. Tarihsel yakalama araçları yeni şemayı eski örnek diye yazmaz.

## Test ve paket üretimi

PowerShell, proje kökünde:

```powershell
.\tools\test.ps1
.\tools\build.ps1
# Yalnız bir platform:
.\tools\build.ps1 -Target Windows
.\tools\build.ps1 -Target Android
# Windows ZIP üretildikten sonra ayrı paket açılış kontrolü:
.\tools\windows-smoke.ps1
# Paket kimliği, kaynak verileri, iki platformun derlenmiş betikleri ve imza:
python tools/verify_android_rc.py
python tools/verify_rc_packages.py
```

`test.ps1` kaynak importunu, betik yüklemesini ve aşağıdaki gerçek üretim kodu testlerini çalıştırır. `build.ps1` normalde önce aynı test kapısından geçer. Günlükler `build/logs/` dizinine yazılır. Motor farklı konumdaysa `-Godot 'tam\yol\godot.exe'` parametresi verilebilir; build betiği 4.7.2 stable sürümünü denetler.

| Kontrol | Kapsam |
|---|---|
| `tools/validate_core.gd` | Üst katman kesimi, pim bölmeleri, dönüş, geri alma ve eski 30 bölümün kayıtlı durum/hamle izleriyle gerileme kontrolü |
| `tools/validate_content.gd` | 200 tam çözüm, mekanik sırası, ürün/yuva uyumu, geçersiz şema ve renk değişimi kopyaları |
| `tools/validate_solver.gd` | Başlangıç/alternatif durum çözümleri, doğrulanmış tam yol, SOLVED/UNSOLVABLE/UNKNOWN ayrımı, bütçe ve iptal |
| `tools/validate_save.gd` | Gerçek 0.1.0 göçü; yedek/bozulma, katman/pim/geçmiş, 200 bölümde kayıt/devam, tekil tamamlama |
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
| `tools/validate_game_text.gd` | 200 başlangıç ve oyun durum metinleri; TR/EN normal/büyük yazıda tabla sınırı |
| `tools/validate_menu_text.gd` | 96 menü/ayar durumu ve 968 başlığın kendi düğme sınırları içinde kalması |
| `tools/validate_audio.gd` | Master/Music/SFX, ses havuzu, sessizlik, yaşam döngüsü ve gerçek motor miks yakalaması |
| `tools/check_contrast.py` | Temadaki 34 metin, kontrol ve durum renk çiftinin hesaplanmış kontrastı |

Bu giriş testi sentetik olayları headless ortamda üretir. Android AVD dokunmatik ve ekran testleri ayrıca yürütülür; sonuçları teslim raporuna yazılır.

`windows-smoke.ps1`, oluşturulan ZIP'i `.local/` altında ayrı bir dizine çıkarır ve paketteki EXE'yi `--headless --quit-after 10` ile çalıştırır. Alt sürecin kayıt konumu izoledir; gerçek oyuncu kaydına dokunmaz. EXE/PCK'nin kaynak proje olmadan açılışını ve hata günlüğünü kontrol eder; Windows görsel/fare doğrulaması değildir. Günlük: `build/logs/windows-package-smoke.log`.

`verify_rc_packages.py`, son gerçek dosyalardan `build/package-manifest.json` üretir. Windows PCK, debug APK ve AAB'den üretilmiş release APK'nın betik/veri eşliğini, 200 bölümün korunmasını, export anındaki kaynak envanterini, test yollarının dışlanmasını ve eski 0.6.0 ile aynı geliştirme sertifikasını denetler. `verify_android_rc.py` bundletool, manifest, ABI, ELF ve ZIP hizalamasını inceler. Derlenmiş `.gdc`, kaynak `.gd` ile byte eşitliği olarak sunulmaz.

| Paket | Tam yol ve içeriği |
|---|---|
| Windows x64 | `C:\Dev\PUNCH_FACTORY\build\windows\PunchFactory.exe` + aynı dizindeki `PunchFactory.pck` |
| Windows ZIP | `C:\Dev\PUNCH_FACTORY\build\PunchFactory-Windows-x64-1.0.0-rc2.zip` |
| Android debug APK | `C:\Dev\PUNCH_FACTORY\build\android\PunchFactory-debug.apk`; `arm64-v8a` ve `x86_64` |
| Ayrı release ölçüm APK'sı | `C:\Dev\PUNCH_FACTORY\build\android\PunchFactory-perf-rc-rc2-final-scroll.apk`; yalnız ölçüm için |
| Android AAB | `C:\Dev\PUNCH_FACTORY\build\android\PunchFactory-1.0.0-rc2-development.aab`; geliştirme imzalı |

Android paket kimliği `com.ilkerakbal.punchfactory`, sürüm adı `1.0.0`, kodu `8`. minSdk 24, compileSdk/targetSdk 36'dır. Billing 9.2.1, Google Mobile Ads 25.5.0 ve UMP 4.0.0 gerçek native köprüye bağlıdır. Üretim bilgileri eksik olduğundan resmî test reklamları ve mevcut geliştirme sertifikası kullanılır. Windows/Android için temiz klonda `tools/export_presets.cfg.in` dosyasını yalnız yerel `export_presets.cfg` yoksa kopyalayın.

Güncel araç/SDK envanteri `build/package-manifest.json` ve `build/test-results/android-sdk-inventory.json` içindedir. Aynı `4.7.2.stable` export template kullanılır. Üretim anahtarı yoktur; Android export yalnız yerel geliştirme anahtarının yolunu ve standart geliştirme anahtarı ayarını kullanır. Özel üretim bilgileri raporlanmaz.

## iOS derleme ve TestFlight

[PUNCH FACTORY iOS](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/workflows/ios.yml) iş akışı yeni bir macOS çalışma alanında `bash tools/ios/setup.sh`, `bash tools/build_ios_rc.sh simulator 1`, `python3 tools/ios/simulator.py` ve `bash tools/build_ios_rc.sh device 1` komutlarını uygular. Buradaki 1 yerel deneme numarasıdır. İmzalanmamış CI çalışmaları kendi sıra numarasını kullanır. Simülatör için Godot 4.7.2'nin x86_64 kitaplığı ve geçici test kaydı kullanılır. arm64 cihaz paketi test aracını içermez. Mağaza sürümü 1.0.0, cihaz aileleri iPhone ve iPad'dir. Alt sınır iOS 16 olarak seçildi çünkü makbuz doğrulamasında [StoreKit AppTransaction.shared](https://developer.apple.com/documentation/storekit/apptransaction/shared) kullanılır.

`native/ios/application.json` yalnız bu oyunun kimliğini ve paket sürümlerini tutar. `tools/ios/attach.rb` Swift ve Objective-C++ köprüsünü ve Swift paketlerini doğrudan dışa aktarılan uygulama hedefine bağlar. `data/store_catalog.json` içindeki `com.ilkerakbal.punchfactory.supporter_pack` tüketilemeyen üründür. Pastel Atölye, Vitray Galeri ve Retro Sevkiyat görünümlerini açar. Fiyat StoreKit'ten gelir. Satın alma, iade ve geri yükleme gerçek Apple sandbox hesabıyla ayrıca doğrulanmalıdır.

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

RC için güncel sıralama: `python tools/run_rc2_native.py --group all`, ayrı API 36 AVD'de `python tools/validate_api36_rc.py --clean-debug`, ardından yalnız API 34 açıkken `python tools/run_rc_perf.py --apk build/android/PunchFactory-perf-rc-rc2-final-scroll.apk --tag <yeni-etiket> --heights 1920,2400`. Ölçüm APK'sı `python tools/prepare_rc_perf.py` ve `python tools/build_rc_perf.py --tag <yeni-etiket> --study final` ile üretilir. Export/derleme sırasında native veya performans testi çalıştırılmaz. Aşağıdaki Faz 6 komutları eski kanıtın yeniden üretimi içindir.

API 36 için `tools/android.ps1 -Action Start -Port 5572 -AvdName PunchFactory_RC_API36 -SystemImage 'system-images;android-36;google_apis_ps16k;x86_64'` çalıştırılır. Her ADB işlemi açık seri numarası kullanır. Üretim geçidi `python tools/validate_release_config.py` eksik bilgileri bulduğunda bilinçli olarak başarısız çıkar.

`android.ps1`, görev için ayrılan `PunchFactory_Phase1` AVD'sini penceresiz çalıştırır; varsayılan seri numarası `emulator-5570` olur. Her işlem hedef AVD adını doğrular. Kullanıcının aktif masaüstüne fare veya klavye girdisi göndermez.

```powershell
.\tools\android.ps1 -Action Start
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb -s emulator-5570 shell getprop sys.boot_completed
# Çıktı 1 olduktan sonra:
.\tools\android.ps1 -Action Install
.\tools\android.ps1 -Action Launch
# Android'in kendi giriş sistemi üzerinden dokunma ve görüntü kontrolleri:
python tools/run_godot.py prepare_phase6_fixtures
python tools/validate_android_phase6.py --upgrade
python tools/validate_android_phase6.py --full
python tools/phase6_matrix.py
.\tools\android.ps1 -Action Stop
```

`prepare_phase4_fixtures.gd`, `build/test-fixtures/phase4/` altında üretim `SaveStore`, ekonomi ve mod komutlarıyla doğrulanmış EN/TR kayıtları üretir: 29/30 erişim sınırı, ayrı kampanya geçmişi, gerçek harcanmış 0.3.0 göçü, günlük/Sonsuz denemeleri, puanlı PAUSED/ACTIVE Rush. Manifest tam sipariş başlangıçlarını, çözüm tanıklarını ve dosya özetlerini taşır. Önceki ilerleme **yalnız test hazırlığında** oluşturulur. Oyunda çalışma anı hilesi veya bölüm açma bayrağı yoktur; araçlar oyun paketine girmez. Eski kayıtlar ve araçlar tarihsel kanıt olarak korunur.

`validate_android_phase6.py`, açık `emulator-5570` seri numarası ve `PunchFactory_Phase1` AVD adını doğrular. Tıklamalar debug paketinin gerçek ekran dönüşümünden alınır. `--full` yeni beş grubu, 151, 199→200, sonuç, görünüm satın alma ve kampanya/mod dönüşünü oynatır. `phase6_matrix.py` iki telefon oranında EN normal ve TR/EN büyük-kontrastlı profilleri; küçük telefon/tablette yeni uzun ekranları kontrol eder. Önceki Faz 5 araçları tarihsel olarak korunur; önceki gerçek 90 saniye koşusu güncel APK koşusu diye sunulmaz.

`--upgrade`, `build/archive/0.5.0/` içindeki gerçek APK'yı yalnız görev AVD'sine kurup korunmuş eski kayıtları açar; ardından veriyi temizlemeden 0.6.0 APK'sına günceller. Harcanmış bakiye, bütün modlar, fabrika/sergi/geçmiş ve eski sessiz tercihin korunması ile 150→151 denetlenir. Gerçek eski kaynaklar ve profiller `tests/fixtures/v0.5.0/` içinde korunur.

Sonuçlar `build/test-results/`, görüntüler `build/screenshots/` altında sürümle ayrılır. 1080×1920 ve 1080×2400 görüntülerinde süre/puan, tarifler, mod ilerlemesi, duraklatma örtüsü, sonuç ve uzun TR/EN metinleri ayrıca incelenmelidir; dosya oluşması görsel inceleme sayılmaz. Önceki APK'nın sonucu yeni APK kanıtı sayılmaz. Tek görüntü için `android.ps1 -Action Size -Resolution 1080x2400` ve `android.ps1 -Action Capture` kullanılabilir.

Export ve AVD oynanış testini aynı anda yürütmeyin; Godot export sonunda ADB sunucusunu kapatabilir. AVD sonucu fiziksel ARM64 cihaz sonucu değildir. 60 FPS tasarım hedefidir; ölçüm yapılmadan sağlandığı ileri sürülmez.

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
# Yalnız içerik üzerinde bilinçli çalışırken; deterministik üretim bölüm verisini yazar:
& $godot --headless --path . --script res://tools/author_phase6.gd -- --write
```

`--state`, ham oyun durumu, doğrulanabilir SaveStore zarfı veya replay çıktısı alır. Geçersiz durum sessizce sıfırlanmaz. `replay`, kayıtlı çözümü (isteğe bağlı `--steps` adımını); `solve`, mevcut durumu kullanır. Sonuç JSON'unda `SOLVED`, `UNSOLVABLE` veya `UNKNOWN` ayrılır. Çıkış kodları: 0 doğrulanmış sonuç, 2 bütçesi dolan UNKNOWN, 1 hatalı girdi. `validate`, 200 bölümün şemasını, birebir/renk değişimi kopyalarını ve tam çözümleri denetler. Faz 6 hazırlama aracı ilk 150 bölümü korunmuş veriden alır; yeni yolları aynı FactoryRules ile doğrular. Arama verimliliği insan zorluğu veya eğlence ölçümü değildir.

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

Faz 6 teknik analiz araçları: `validate_phase6_content.gd` 200 kaydı, 50 yeni başlangıç ipucunu ve on alternatif/kurtarma örneğini; `validate_phase6_progress.gd` gerçek göç/ödül/satın alma işlemlerini; `validate_phase6_ui.gd` sabit düğme havuzunu ve üç sayfalık fabrika önbelleğini denetler. `run_checks.py` veya `test.ps1` bu kapıları da çalıştırır. Ham çıktı `build/test-results/` içindedir.

Performans hedefi **58 FPS / p95≤20 ms** olarak kalır. `build_phase6_perf.py --tag benzersiz-ad --study final` tek release APK içinde kontrol, bulmaca, standart/düşük efektli fabrika, yeni görünümler ve Rush koşullarını üretir. `run_phase6_perf.py` 10 saniye ısınma +30 saniye örnekleme kullanır. Monotonik process başlangıç aralıkları CPU/GPU/sunum süresi değildir. Bellekte tutulan olay süreleri, planlanan/gönderilen girişler ve kabul edilen işlemler ham JSON'a kaydedilir; sonuçlar koşul bittikten sonra çıkarılır. Normal oyuncu oturumları izlenmez. Standart/düşük aynı APK ve başlangıç profiliyle karşılaştırılır; eski ayrı APK ölçümlerinin sınırları korunur.

Teknik ayrıntılar DESIGN, bölüm verileri ve araçlarda tutulur; güncel teslim sonucu için yalnız [GELISTIRME_RAPORU.md](docs/GELISTIRME_RAPORU.md) yeterlidir. Özgün varlıklar ve Godot lisans bilgileri `docs/ASSET_LICENSES.md` içindedir. Geliştirme sonundaki insan değerlendirme listesi ROADMAP'tedir; şimdi oynama onayı beklenmez.
