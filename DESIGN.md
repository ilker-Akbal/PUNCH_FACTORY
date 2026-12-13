# PUNCH FACTORY — Oyun tasarımı

Sürüm **0.4.0**. Oyuncu, sonlu bir malzeme tablasından tarifleri keserek her bölümde bir oyuncak üretir. Amaç bütün tarif miktarlarını tamamlamaktır. Kampanya 150 bölüm, dokuz ürün ve beş kalıp ailesi içerir. Mevcut 150 bölümün kimlikleri, sırası, tarifleri ve çözümleri korunur. Günlük Sipariş, Sonsuz Üretim ve Rush aynı FactoryRules kurallarını kullanır; ekonomi, süre, puan ve bitiş mod bağlamında yönetilir. Fabrika, koleksiyon ve tek para birimiyle kozmetik ilerleme bulmacadan ayrıdır. Güncel teslim sonucu yalnız `docs/GELISTIRME_RAPORU.md` dosyasındadır.

## Kesin kurallar

Tabla 6 sütun × 6 satırdır. Koordinat başlangıcı sol üsttür; `x` ve `y` 0–5 aralığındadır. Çalışma anındaki hücre `[]` (boş), `[üst]` veya `[üst,alt]` katman dizisidir; renkler 1–4 arasındadır. En fazla iki katman vardır. Eski veri biçimindeki `0`/`1`–`4` hücreleri aynı davranışı veren boş/tek katman dizilerine normalleştirilir. Pimler `pins:[[x,y],...]` içinde ayrı tutulur; bir renk değildir ve aynı konumda malzeme bulunamaz. Başlangıçlar her sütun/bölme içinde oturmuştur. Yeni malzeme, rastgele kuyruk, yana kayma veya otomatik temizleme yoktur.

Bir bölümde en fazla üç tarif bulunur. Her tarif benzersiz `id`, `shape`, `[x,y,renk]` hücreleri, `quantity`, izinli `rotations` ve `slots` dizisini taşır. Oyuncu tamamlanmamış tariflerden istediğini seçebilir. Kalıp aileleri iki hücreli düz, üç hücreli düz, üç hücreli L, dört hücreli kare ve dört hücreli T'dir. Şekiller bağlantılıdır; tek hücreli/joker kesici yoktur.

Bir kesim yalnız şu koşullarda geçerlidir:

1. Tarifin kalan miktarı pozitiftir.
2. Yön, tarifin izin verilen yönlerindendir.
3. Kalıbın bütün hücreleri tabla içindedir.
4. Kapsanan hiçbir hücrede pim yoktur.
5. Her kapsanan hücre doludur ve görünen üst rengi tarif hücresinin rengiyle aynıdır.

Konum, dönmüş kalıbın normalize edilmiş sol üst köşesidir. `rotation=0/1/2/3`, ekranda saat yönünde 0°/90°/180°/270° dönüşü ifade eder. Hücre koordinatlarıyla renk deseni birlikte döner. Aynalama uygulanmaz. L ve T gibi kalıpların boşlukları kesime dahil değildir; kalıbın boşluğunda pim olması kesimi bozmaz. Geçersiz kesim hiçbir durum alanını değiştirmez.

Geçerli kesimde kapsanan bütün hücrelerin yalnız üst katmanı aynı işlemde çıkarılır. Alt katman varsa açığa çıkar; yoksa hücre boşalır. Kesilen hücre sayısından/katmanından bağımsız olarak tam bir tarif parçası üretilir: miktar bir azalır ve sıradaki ilgili montaj yuvası `produced` listesine eklenir. Ardından yerçekimi uygulanır. Bir kesim tek ve çift katmanlı hücreleri birlikte kapsayabilir.

Her sabit pim sütunu ayrı yerçekimi bölmelerine böler. Malzemeler yalnız kendi bölmelerinde, iç sıraları korunarak aşağı sıkışır; pimden geçmez. Kalan katmanları olan hücre, katman sırası korunarak tek hücre olarak taşınır. Pim kesilmez, düşmez veya kaldırılmaz. Pimsiz bölümlerde bütün sütun tek bölmedir ve eski davranış aynıdır. Kesim, açığa çıkma, düşüş, tarif ve montaj tek mantıksal işlemdir; animasyon bunu sonradan gösterir.

## Tarif ve gerçek montaj

Ürünler `data/products.json` içinde tanımlıdır: Mini Robot, Oyuncak Araba, Mini Roket, Mini Tren, Oyuncak Uçak, Yelkenli, Mini Helikopter, İtfaiye Aracı ve Mini Vinç. Her ürünün ayrı tamamlanmış silüeti, kimlikli yuvaları, 2D konumları, montaj yönleri ve hücre ölçeği vardır. Bölüm tarifindeki `slots`, istenen her parçayı ayrı yuvaya bağlar; yalnız ürün adı değiştirilmez.

Bulmaca montajı yalnız `state.produced` üzerinden çizilir. Boş yuvalar ve dolu renkli/sembollü parçalar görünür; bağımsız montaj sayacı yoktur. Küçük mekanik öğreticileri az sayıda modül kullanabilir; ileri siparişler çoğunlukla 3–8 kesim ister. Koleksiyon ve sergi mevcut ürün verisini ve aynı çizim bileşenini kullanır; ürün sahipliği çeviri metnine veya ayrı bir görsel kimliğe bağlanmaz.

## Kazanma, sıkışma ve geri alma

Bütün tariflerin kalan miktarı sıfırsa ürün tamamlanır. Tablada artan malzeme olması sonucu etkilemez. Kampanyada tamamlanan bölüm kümesi, ilk ödül, ödül kimliği, yeni koleksiyon ürünü ve sonraki bölüm tek profil işleminde kaydedilir. Mod tamamlaması kampanya işlemine yönlenmez; moda ait sayaç, sonraki sipariş veya son günlük ödülü kaydedilir. Sonuç animasyonu gerçekleşmiş işlemi gösterir, ödül/puan tetikleyicisi değildir. Aynı olayın tekrar gelmesi tamamlanma/ödül kaydını çoğaltmaz. Geri alma yalnız mevcut tamamlanmamış bulmacada çalışır.

Tarif bitmeden geçerli kesim kalmazsa kalıcı başarısız deneme ve tek “Üretim durdu!” ekranı açılır. Önce başarı kontrol edilir; geçersiz kesim ve UNKNOWN kayıp değildir. Kontrol değişen mantıksal konumda sınırlı geçerli kesim taramasıdır; her karede veya hamlede tam çözüm araması yapılmaz. Son hamleyi geri alma 1 Elmas, aynı siparişi yeniden başlatma ücretsizdir. Rush kayıp ekranında saati çalıştırır; gerçek duraklatma örtülü PAUSED sözleşmesini korur. Ayrıntılı A/B yolları [bölüm tasarımı belgesindedir](docs/LEVEL_DESIGN.md).

Geri Al; son geçerli kesimden önceki hücre konumlarını, katmanları, pimleri, kalan miktarları ve üretilen yuvaları 1 Elmas karşılığında birlikte geri getirir. Cüzdan, yardım işareti ve kısalan geçmiş tek profil işlemidir. Aynı işlem kimliği tekrar ücret üretmez; hızlı ikinci dokunma engellenir. Geçersiz kesim geçmişe eklenmez. 650 ms kilit korunur. Yeniden Başlat ücretsizdir; harcamaları iade etmez ve mevcut mod siparişinin tarihini/sırasını değiştirmez.

Kampanya, Günlük Sipariş ve Sonsuz Üretim'de süre, can, enerji veya hamle sınırı yoktur. Rush 90 saniye aktif süre kullanır. RC2'de bütün modlarda geri alma 1, teslim edilmiş ipucu 2 Elmas; yeniden başlatma ücretsizdir. Jeton yalnız kozmetiktir. Elmas satın alma veya yeni reklam konumu yoktur. Mevcut isteğe bağlı reklam ve Destekçi Paketi Faz 7 davranışını korur; idle gelir ve kullanıcı hesabı yoktur.

## Bölüm eğrisi

| Bölümler | Öğretilen veya sınanan mekanik |
|---|---|
| 1–5 | Kart seçme, doğru renk/sembol, miktar takibi, ürün tamamlama; ilk iki bölüm 1–2 kesim |
| 6–10 | Kesim konumu ve sırasının sütun yerçekimiyle etkileşimi |
| 11–20 | 90° dönüş, mevcut kurallar ve anlamlı kesim sırası |
| 21–30 | Çok renkli kalıplar, dönen renk deseni ve bütün temel kurallar |
| 31–45 | Mevcut kurallarla daha derin konum ve sıra kararları |
| 46–60 | Sabit pimlerin aşamalı tanıtımı |
| 61–80 | Pimler, döndürme ve çok renkli kalıplar |
| 81–95 | İki katmanlı malzemenin aşamalı tanıtımı |
| 96–115 | Katmanlar, döndürme ve çok renkli tarifler |
| 116–140 | Pimler ve katmanların birlikte kullanımı |
| 141–150 | Öğrenilen kuralları birleştiren ileri siparişler |

Her bölümün kimliği, amacı, ürün/tarifleri, başlangıcı, mekanikleri ve tam `solution` dizisi vardır. Uygun bölümlerde `trap_path` bulunur. Bölümler yalnız renk/dekor değişimiyle çoğaltılmaz; doğrulayıcı renk adlarını kanonikleştirerek de kopyaları yakalar. Düğüm sayısı veya çözüm uzunluğu gerçek oyuncu zorluğu ölçümü olarak sunulmaz.

## Mevcut durumdan ipucu

`FactorySolver`, canlı oyun durumunun özel bir kopyasında deterministik hamle sıralı ve durum önbellekli arama yapar. Hamle üretme ve uygulama yalnız FactoryRules üzerinden yapılır. Arama anahtarı bölümün kural verilerini/içerik sürümünü, kalan bütün katmanları, pimleri ve tarif miktarlarını kapsar. Başlangıç çözümünün bir adımı değiştirilmiş tablaya körlemesine uygulanmaz.

- `SOLVED`: Bulunan yol baştan sona aynı kurallarla tekrar oynanıp tamamlanma doğrulanmıştır. İlk hamlenin kartı, dönüşü ve konumu işaretlenir; kesim otomatik yapılmaz.
- `UNSOLVABLE`: Arama alanı tamamen tükenmiştir veya kalan tüm katmanları da sayan malzeme yetersizliği gibi sağlam bir gerekli koşul başarısızdır. Sadece “geçerli hamle var/yok” kontrolü değildir.
- `UNKNOWN`: Süre/düğüm bütçesi dolmuştur. Oyuncuya çözüm olmadığı söylenmez; kısa bir yeniden deneme/geri alma mesajı gösterilir.

Arama küçük zaman dilimlerine bölünür. Varsayılan `puzzle/hints/node_budget=50000`, `time_budget_ms=1500`, `slice_ms=3`; gerçek çalışma süresi ve en uzun dilim ham test JSON'una yazılır. Bu bütçeler oyun zaman sınırı değildir. Kesim, geri alma, yeniden başlatma, bölüm değiştirme veya kayıt yükleme eski aramayı iptal/geçersiz kılar. Sonuç gösterilmeden güncel durum anahtarı ve oturum revizyonu yeniden karşılaştırılır; art arda basışlar sınırsız arama biriktirmez.

## Giriş ve sunum

Ana giriş karttan sürükle–bırak, alternatif giriş kart seçip hedefe dokunmadır. İkisi `FactorySession.request_cut(recipe, anchor, rotation)` komutuna bağlanır. Önizleme durum değiştirmez. Geçerli/geçersiz durum onay/çarpı ve metinle anlatılır; çakışan pim görünür biçimde işaretlenir. Tabla ve kartlar aynı renk/sembol eşlemesini kullanır. Alt katmanın renk ve sembolü kesimden önce ayrı bir kenar/köşe işaretinde görünür.

Tek etkin dokunma izlenir; ikinci parmak etkin sürüklemeyi ele geçiremez. İptal edilmiş dokunma kesim yapmaz. Dokunma sonrası yinelenen fare olayı bastırılır. İç bölgede parmakla önizleme arasında 92 tasarım pikseli uzaklık bulunur; alt sıraya erişmek için alt kenara yaklaşırken azalır. Parmağın tabla dışında bırakılması kesim yapmaz.

`FactorySession` ilk kabul edilen kesimde hemen kilitlenir. Her değişimde artan bir revizyon belirteci kullanılır; yalnız o animasyonun belirteci kilidi açabilir. Eski bir animasyon bildirimi yeni denemeyi açamaz. Sıkışma veya kapanmış deneme durumu animasyondan bağımsız kurallardan hesaplanır.

Tasarım tabanı 720×1280'dir; içerik kullanılabilir güvenli alana oranı korunarak yerleşir. Uzun ekranlarda çevrede boşluk kalabilir. Kesim sırası kısa oturma/pres, ayrılma, düşüş ve montaj hareketlerinden oluşur. Pres, geçersiz yerleştirme, düşme, montaj ve tamamlama ayrı sentezlenmiş sesler kullanır. Ses ve desteklenen cihazlarda hafif titreşim ayrı ayarlardır. 60 FPS yalnız tasarım hedefidir; ölçüm kapsamı varsa teslim raporunda belirtilir.

## Ekranlar ve dil

Ana menüden Devam Et, Bölümler, Modlar, Fabrika, Koleksiyon ve Ayarlar açılır. Kampanya oyun → sonuç → sonraki bölüm akışı korunur; sonuçtan fabrikaya gitmek isteğe bağlıdır. Kampanya sonuç ekranında ürün, ilk tamamlamada +100 Jeton veya önceden alınmış ödül ve yeni koleksiyon ürünü görünür. Mod sonuçları ilgili günlük ödülünü veya yerel ürün/puan rekorunu gösterir; Rush puanı Jeton olarak sunulmaz. İlk ödül ve ilk geliştirme kısa, bir kez gösterilen yönlendirme verir. Ekranlar arasında ayrı deneme kayıtları korunur. Bulmaca öğreticisi ilk bölümlerde kısa metin ve hedef işaretleriyle ilerler; ayarlardan yeniden başlatılabilir.

Kullanıcı metinleri `FactoryLocale` anahtarlarıyla alınır. Genel metinler `data/translations.json`, bölüm adı/amaçları bölüm verisindedir; bu alanlar yüklenirken anahtarlara kaydedilir. İlk açılışta sistem dili Türkçeyse TR, diğer dillerde EN kullanılır. Kullanıcının sonraki seçimi kaydedilir.

## Mod bağlamı ve doğrulanmış sipariş üretimi

Oturum türleri `campaign`, `daily`, `endless`, `rush` olarak ayrıdır. Modlar 30 geçerli benzersiz kampanya tamamlamasında açılır; giriş ücretsizdir. Mod ürünleri kampanya `completed`/`rewarded_ids`, koleksiyon veya 20/60 oda koşullarını ilerletmez. Her mod en fazla bir deneme tutar; başka moda geçiş kampanya veya diğer mod başlangıcını silmez.

`data/mode_templates.json`, kampanyadan ayrı kimlik alanında 24 şablon içerir: 8 kolay, 8 orta, 8 ileri. Başlangıç tablası, pim/katman, ürün/tarif, zorluk, uygun modlar ve tam çözüm tanığı saklanır. `FactoryOrderGenerator.generate(mode,seed,index,history,options)` ve `daily_series(day,content_version)` kararlı SHA-256 seçimi kullanır; dil veya cihaz kimliği seçimi değiştirmez. Renk varyasyonu tabla ve montajda çizilen tarif renklerini birlikte dönüştürür. Geometri döndürülmez. Her türetilmiş tam çözüm FactoryRules ile yeniden oynatılır; en fazla üç varyasyon adayından sonra doğrulanmış aynı grup yedeği kullanılır. Çalışma anında uzun çözücü aramasıyla sipariş üretilmez.

Kaydedilmiş başlangıçlar kendi içerik/üretici/kural sürümlerini taşır. Yükleme güncel havuzdan yeniden seçim yapmaz; eski başlangıç ve geri alma geçmişi üretim kurallarıyla doğrulanır. Başlangıç çözüm tanığı, oyuncunun her yasal seçiminin çözümü koruduğu anlamına gelmez.

### Günlük Sipariş

UTC `YYYY-MM-DD`, sırayla kolay/orta/ileri üç farklı şablon seçer; mümkün olduğunda ürünler de farklıdır. Gün ve içerik sürümü aynı üç siparişi üretir. Başlangıç günü, üç tam başlangıç, sıra, aktif durum/geçmiş birlikte kaydedilir. Gece yarısı devam eden seri değişmez; eski seriyi bırakıp bugüne geçmek açık kullanıcı seçimidir. Ücretsiz yeniden başlatma mevcut siparişin aynı başlangıcını kurar.

Üçüncü siparişin tamamlanması, `COMPLETE`, `daily:YYYY-MM-DD` ve 100 Jeton aynı profil işlemidir. Ara siparişler sıfır gelir üretir. `FactoryEconomy.daily_completion(profile,day,levels)` saf, tekrara dayanıklı dönüşümdür; anahtar içerik sürümünü içermez ve ödül listesi yeniden ödeme oluşturacak şekilde temizlenmez. Sunucu yoktur; cihaz tarihinin güvenilirliği iddia edilmez.

### Sonsuz Üretim

Sipariş 1–5 kolay, 6–15 orta; 16 ve sonrası iki orta/bir ileri döngüsüdür. Sınırlar 6×6, dört renk, üç tarif, iki katman ve en fazla sekiz başarılı kesimdir. Küçük, kaydedilen şablon geçmişi yakın tekrarları azaltır. Ürün tamamlaması `total_completed`, temiz seri, sonraki indeks/başlangıç ve boş yeni geri alma geçmişini atomik ilerletir. Para veya koleksiyon ürünü vermez.

Çözüm gösteren `SOLVED` ipucu, başarıyla uygulanan geri alma ve yeniden başlatma mevcut siparişi yardımlı yapar. UNKNOWN/başarısız ipucu yardım sayılmaz. Yardım işareti geri alma/yüklemeyle silinmez. Yardımsız ürün temiz seriyi artırır; yardımlı ürün sıfırlar, toplam ürün değişmez. Kaydedip aynı seriye devam etme, Seriyi Bitir ve yeni seri seçenekleri vardır. Yerel toplam/en uzun temiz seri rekorları maksimum değerlerdir.

### Rush süre ve puan sözleşmesi

Yeni açık koşu 90.000 ms ve sıfır puanla başlar. `RushClock` süreç içi monotonik saat ve testlerde enjekte edilen `Callable` kullanır; takvim tarihi veya kare sayısı süre hesabına girmez. Düşünme, sürükleme, geçersiz kesim, ipucu araması ve normal animasyonlar aktif süre tüketir. Gerçek içerik hazırlığı sırasında örtülü/girişe kapalı tablaya karşılık `begin_loading/end_loading` süreyi bekletir. Başka süreçte eski mutlak monotonik damga kullanılmaz; yalnız kalan süre saklanır.

Kesim komutunun kabul sınırında `remaining_ms > 0` gerekir. Tamamlayan son kesim bu sınırdan geçtiyse sonraki animasyon süreyi aşsa da ürün 100 puan alır. Sıfırdan sonra yeni kesim kabul edilmez. Krediler `run_id:order_index` ile tekildir; ara kesim veya yarım ürün sıfır puandır. Tekrar bitiş/sonuç açılışı puanı veya rekoru ekleyerek çoğaltmaz. Rush Jeton vermez.

Duraklatma/arka plan, geçen süreyi düşürüp `PAUSED` ve kalan süreyi birlikte kaydeder; tabla tamamen örtülür ve sürükleme iptal edilir. Yükleme PAUSED süresini korur. Önceki süreçten `ACTIVE` yüklenirse koşu `INTERRUPTED`, kalan süre sıfır olur; kalıcı puan/rekor korunur. Yeni 90 saniye yalnız yeni koşuyla gelir. Tekrar Dene aynı tohum, yeni `run_id`; Yeni Koşu yeni tohum ve yeni kimlik kullanır. Geri alma veya yeniden başlatma sürenin geri gelmesini sağlamaz.

Çözüm gösteren ipucu/uygulanan geri alma/yeniden başlatma koşunun yardım bayrağını kalıcı yapar. En iyi puan ve yardımsız en iyi puan ayrıdır; yardımsız rekor yalnız yardım kullanılmamış kapanmış koşuyla güncellenir. Bütün rekorlar cihazdaki kişisel rekorlardır; çevrim içi sıralama yoktur.

## Fabrika ekonomisi ve katalog

`FactoryEconomy` sahneden ve `FactoryRules` kurallarından bağımsız saf profil dönüşümleri üretir. `data/factory_catalog.json`, ödülün ve fiyatların tek kaynağıdır. Arayüz ve işlem aynı katalogdan okur. Türkçe Jeton / İngilizce Coins tam sayıdır; yeni profil 0 ile başlar. Her geçerli kalıcı bölüm kimliği ilk tamamlamada 100, tekrarda 0 kazandırır. Ödül kimlikleri `completed` ile tutarlı benzersiz kümedir; görünen ad ve listedeki konum ödül anahtarı değildir.

| Oda kimliği | Açılma | Nesne kimlikleri | Nesne başına ek kademe fiyatları |
|---|---|---|---|
| `assembly` | Ücretsiz başlangıç | `press`, `material_rack`, `work_light` | 100 / 200 / 300 |
| `showroom` | 20 benzersiz bölüm ve 300 Jeton | `showcase`, `pedestal`, `ceiling_light` | 200 / 400 / 600 |
| `shipping` | 60 benzersiz bölüm ve 600 Jeton | `packing_table`, `box_rack`, `carrier` | 400 / 800 / 1.200 |

27 kademenin toplamı 12.600, odaların toplamı 900, bütün katalog 13.500 Jeton tutar. 150 bölümün 15.000 ilk ödülü sonunda 1.500 kalır. Üretim ekonomi komutlarıyla simüle edilen “önce bir alanı bitir, sonra diğerini aç” rotası: 1 bölümde ilk geliştirme; 18'de Montaj Atölyesi; 21'de Sergi Salonu açılışı; 57'de ilk iki alan; 63'te Sevkiyat Atölyesi açılışı; 135'te bütün katalog; 150'de 1.500 bakiye. Oda koşulları 20/60'tır; başka harcama sırası serbesttir. Bu aritmetik oyuncu eğlencesi veya denge ölçümü değildir.

Faz 4 ek geliri yalnız benzersiz günlük tarih başına 100'dür. 150 kampanya +7 gün toplam **15.700**, katalog sonrası **2.200**; +30 gün toplam **18.000**, katalog sonrası **4.500** Jeton verir. Aynı tarih farklı içerik sürümüyle tekrarlansa da toplam artmaz; Sonsuz/Rush gelir sağlamaz. Günlük oynama kozmetik alımları daha erken mümkün kılar fakat kampanya/oda/ürün koşullarını değiştirmez. Faz 6'da 200 bölümün olası 20.000 kampanya geliriyle günlük gelir birlikte yeniden simüle edilmeli; mevcut fiyatlar veya harcanmış haklar sessizce değiştirilmemelidir.

Her nesnede kurulmamış görünüm ve üç ayrı kademe bulunur. Çizim kademeye göre gövde, raf/mekanik ayrıntı, ışık veya kaplama ekler; son kademede hafif atmosfer hareketi olabilir. Sahip olunan en yüksek kademe `owned`, etkin görünüm `equipped` alanındadır. Eski kademe veya 0 görünümü ücretsiz seçilir; sahiplik düşmez. Seçilen nesnenin sonraki görünümü/fiyatı önizlenir. Satın alma komutu `{type:"purchase",item_id,target_tier}` belirli hedef taşır; aynı hedef tekrar uygulanınca ücret düşmez. Önceki kademe, oda, fiyat ve bakiye kontrolü başarısızsa aday durum değişmez. Görsel hareket otomatik üretim veya gelir değildir.

## Koleksiyon ve sergi

Koleksiyonun sahiplik anahtarı mevcut `level.product` / `products[].id` değeridir. Bir ürünü isteyen herhangi bir bölümün ilk tamamlaması o ürünü bir kez açar. Aynı ürünü başka bölümde üretmek yalnız o bölümün ilk ödülünü verir; ek ürün kartı veya koleksiyon para ödülü yoktur. Dokuz ürünün kilitli silüeti/açılmış çizimi, adı, koşulu ve seçili büyük önizlemesi ortak ürün çizim sisteminden gelir.

Açılmış `showroom` üç sabit `exhibits` yuvası sağlar. Yerleştirme, değiştirme ve kaldırma ücretsizdir. Kilitli ürün reddedilir. Başka yuvadaki ürün seçilirse hedefteki ürünle takas yapılır; boş hedefe taşındığında eski yuva boşalır. Bir ürün aynı anda en fazla bir yerde bulunur. Kaldırma koleksiyonu değiştirmez. Vitrin, kaide ve tavan aydınlatması bu alanın görünümünü geliştirir.

## Kayıt sözleşmesi

`SaveStore` şema `5`, kampanya içeriği `0.6.0` ve bölümün veri parmak izini tutar. Profil; `completed`, `unlocked`, kampanyaya ait `active`, `settings`, `economy`, `modes` ve `commerce` içerir. `active`, `level_id`, katman dizili `board`, sabit `pins`, `remaining`, `produced` ve `history` taşır. Geçmiş görüntüleri aynı bulmaca alanlarına sahiptir; ekonomi, mağaza hakkı, reklam bonusu, sayaç, süre, yardım veya rekor içermez.

`modes` içinde `daily`, `endless`, `rush` ayrı sözlüklerdir; `records[rules_version]` içinde `endless_total`, `endless_clean`, `rush_best`, `rush_unassisted` tutulur. Her deneme mod/kimlik/tohum/sürümler, sipariş indeksi, tam başlangıç `level`, aktif durum/geçmiş, durum ve yardım/sayaç alanlarını taşır. Günlük `day/orders`, Rush `remaining_ms/score/credited_order_ids` ekler. Doğrulama saklanmış başlangıç/çözümü ve aktif geçmişi ortak FactoryRules ile kontrol eder; kural sürümleri arasında rekorlar birleştirilmez.

`economy`; `wallet`, kampanya `rewarded_ids`, `daily_rewarded_ids`, `collection`, `rooms`, `owned`, `equipped`, üç `exhibits`, `migration_version`, `legacy_grant` ve `seen` içerir. Cüzdan, kampanya ödülleri + benzersiz günlük kimlik sayısı × katalogdaki `daily_completion_reward` − katalogdan hesaplanan harcamayla eşleşmelidir. Günlük kimlikler gerçek takvim tarihli ve tekildir; COMPLETE günlük denemenin ödül kimliği aynı profilde bulunmalıdır. Ürünler, oda koşulları, kademe sırası ve sergiler de doğrulanır. Fiyat/hak ediş değişikliği açık kayıt göçü gerektirir.

`ProfileTransactions.complete(profile,level_id)` kampanya; `command(profile,data)` fabrika; `mode(profile,data)` mod komutudur. Mod katmanı `FactoryModes.command(profile,data,campaign)` saf adayını üretir. `start` komutu mod/kimlik/tohum ve günlükse tarih taşır; sonraki cut/undo/hint/restart/pause/resume/checkpoint/finish/expire komutları `run_id` ve `order_index` ile eski olayları reddeder. Rush kesimi ayrıca pozitif kabul anı `remaining_ms` taşır. Aday yalnız `SaveStore` bütün profili başarıyla yazdıktan sonra yayımlanır; hata eski profili ve boş başarı olayını döndürür. Tekrar deneme ücret, günlük ödül, ürün sayısı veya puanı çoğaltmaz.

Profil, SHA-256 özeti taşıyan bir JSON zarfına yazılır. Geçici dosya flush edilip tekrar okunarak doğrulanır. Sağlam önceki kayıt yedeğe alınır; geçici dosyanın aynı dosya sistemindeki ana kaydı değiştirmesi işlem noktasıdır. İlk kaydın yedeği ancak bu noktadan sonra oluşur; başarısız ilk işlem yedekten yanlışlıkla tamamlanmış olarak yüklenemez. Bozuk veya ekonomik olarak tutarsız ana dosya sağlam yedeği ezmez. Okuma önce ana kaydı, ardından yedeği dener; yarım `.tmp` dosyası geçerli kayıt sayılmaz. Kurtarma tek profil görüntüsünü seçer; farklı tarihlerden cüzdan, sahiplik veya ilerleme parçaları birleştirilmez.

Yüklemede boyutlar, en fazla iki geçerli renk katmanı, pimlerin sabitliği ve malzemeyle çakışmaması, miktarlar ve yuvalar kontrol edilir. Geçmişin her geçişi üretim kurallarıyla yeniden doğrulanır. Uygulama adı ve kayıt konumu değişmez.

0.1.0 şema 1 ve 0.2.0 şema 2 gerçek eski belgeler olarak tanınır. Geçerli benzersiz tamamlanan kimlik sayısı × 100 bir kez cüzdana aktarılır; 0/7/30/150 bölüm 0/700/3.000/15.000 verir. Koleksiyon yalnız bu bölümlerin gerçek ürünlerinden oluşur. Faz 3'ün bu hak ediş yolu güncel şemaya kadar korunur. `legacy_grant` tek toplu bildirimin tutarıdır; tekrar yükleme harcanmış cüzdanı bu tutara yükseltmez.

Gerçek 0.3.0 şema 3 için `FactoryEconomy.migrate_phase3` yalnız boş günlük ödül listesini ekler; mevcut cüzdan/harcamalar, ödül kimlikleri, odalar, sahip olunan/kullanılan görünüm, koleksiyon, üç sergi ve bildirimler aynen korunur. Kampanya geçmişi/ayarlar korunup mod alanları boş başlar. Eski toplu hak ediş tekrar çalışmaz. Kaynak değişmeden yakalanan 0/29/30, harcanmış 116. bölüm ortası ve tam katalog kayıtları `tests/fixtures/v0.3.0/` içinde eski Store/Economy ve 150 bölümle birlikte saklanır.

0.1.0 tamsayı hücreleri tek katmana, boş hücreler `[]` biçimine; aktif durum ve her geçmiş görüntüsü birlikte dönüştürülür. 0.2.0'ın katman/pim biçimi korunur. Değişmemiş bölüm parmak izi eşleşince genel kampanya sürümü değişse de aktif deneme/geçmiş korunur. Uyumsuz veya bozuk aktif deneme yalnız o bölümde sıfırlanır; tamamlananlar, açılmalar ve dil/ses/titreşim korunur. Eski 30 tamamlanmış bölümde 31, eski 150 tamamlanmış profilde 151 açılır. Tamamlanmış eski aktif deneme de bir kez uzlaştırılır. Şema 1/2 hak edişi yalnız kendi kaynak sürümünde var olan 30/150 kimlikle sınırlanır; geçmişte geçersiz bir kimlik kampanya genişlemesiyle gelir oluşturmaz.

## Mimari ve doğrulama sınırı

Faz 5 sunumu `FactoryPalette` üzerinde renk, yazı ölçeği, kenar ve tekrar kullanılan çizim kaynaklarını merkezileştirir. Dört malzeme kimliği ve daire/artı/üçgen/elmas sembolleri değişmez. Alt katman 22 birimlik, sembollü bir kesit olarak görünür. Geçerli/geçersiz yerleştirme onay/çarpı, seçili kart çift çerçeve ve ipucu iç çerçeve kullanır. Dekorlar normalde en fazla 30, düşük efektte 15 güncelleme/saniye çalışır; azaltılmış harekette ve görünür alan dışında durur.

Noktalı tezgâh zemini, yüzlerce ayrı daire komutu yerine aynı deseni taşıyan tek tekrar eden doku kullanır. Sabit tabla, parçanın uçuşu boyunca yeniden çizilmez; azaltılmış hareket yalnız aşama geçişinde güncellenir. Bu optimizasyonlar içerik kimliğini, kesim hesabını veya kilidi değiştirmez. Büyük yazılı iki satır durum açıklamaları için 88 birim ayrılır; 150 başlangıç ve tüm durum metinleri TR/EN normal/büyük düzenlerinde `validate_game_text.gd` ile denetlenir.

Malzeme çizimi, aynı renk/sembol/geometriyi tanımlayan SVG'den iki kat çözünürlükte bir kez hazırlanan, en fazla 128 dokulu önbellek kullanır; metin içermez. Ayar değişimi önbelleği temizler. Tabla zemini ve pimler ayrı sabit katmandır. Fabrika ışıkları ve taşıyıcı işaretleri ayrı küçük hareket katmanında çizilir; her ışık değişimi bütün odayı ve nesneleri yeniden hazırlamaz. Alt katman kesiti, pimler, dört sembol ve yerleştirme işaretleri düşük efektte de korunur.

0.4.0 kesiminin nominal 100+60+230+260 ms sunum dizisi, `FactorySession.ACTION_LOCK_MS=650` mantıksal kilidine ayrılmıştır. Kabul anındaki monotonik süre kullanılır. Kozmetik bitiş çağrısı erken kilit açamaz; gecikmiş bir efekt kilidi uzatamaz. Ekonomi/puan/ürün/sipariş mantıksal işlemle kaydedilir. Normal, azaltılmış ve düşük efekt aynı kabul sınırını kullanır. Sahneden çıkış eski ipucunu/sürüklemeyi/sunumu temizler. Ayarlar, süren kilidin bitmesini bekler; Rush ayarlarına örtülü PAUSED durumundan girilir.

Oyun 720×1280 tasarım yüzeyinde 576×576 tabla ve 96 birimlik asgari düğme yüksekliği kullanır. Godot ekran/canvas dönüşümü gerçek dokunma hesabının kaynağıdır. 360×640 dp telefon için 96 tasarım birimi 48 dp olur; testlerde gerçek piksel ve yoğunluk ayrı ölçülür. Tablet yüzeyinin genişliği en fazla 600 dp ile sınırlıdır. Uzun menüler, fabrika, koleksiyon ve ayarlar kaydırılır; ana oyun birlikte görünür. Normal/büyük yazı oranı 1/1,25'tir. Ekran okuyucu desteği uygulanmamıştır.

Fare öykünmesi kapalı kalır. Menü dokunmaları özel düğme/oda kontrollerinden kaydırma yüzeyine aktarılır; 12 tasarım birimini aşan sürükleme kaydırmayı başlatır ve basılı hedefi iptal eder. Satın Al üzerinde başlayan kaydırma ücret kesmez. Bu yol, boş alan/düğme/oda üzerinden gerçek viewport olaylarıyla ve APK dokunmalarıyla doğrulanır. Kaydırma sonrası test geometrisi yeni yerleşim tamamlanınca alınır.

Şema 6, `assists` cüzdan/ödül kimlikleri, işlem defteri, deneme kimliği, ödenmiş ipucu ve kayıp durumunu ekler; içerik sürümü 0.6.0 kalır. Şema 5 göçü yalnız bir kez 8 + gerçekten tamamlanmış 5/10/…/200 kimlikleri başına 2 Elmas verir. 0/7/30/150/200 tamamlamada 8/10/20/68/88 verilir. Eski günlük ödülleri ayrı kayıtla dışlanır. Eski ekonomi, ticaret, modlar, aktif geçmiş ve bütün tercihler korunur; 0 Elmas eksik alan sayılmaz. Tam kanonik içerik anahtarlı sınırlı doğrulama önbellekleri değişmiş veriyi yeniden denetler; dosya baytları ve yedek sözleşmesi korunur.

İpucu araması ücret kesmez. SOLVED tam yol gerçek FactoryRules ile yeniden oynatılır; aktif deneme, tahta, revizyon, geçerli ilk hamle, bakiye ve Rush sonlanma sınırı yeniden denetlenir. Elmas düşümü ve teslim makbuzu aynı profil yazımından sonra görünür olur. UNKNOWN, iptal, hata ve eski sonuç ücretsizdir. Aynı deneme/tahtanın ödenmiş ipucu yeniden açılınca, kayıt sonrası görüntüleme öncesi kapanma dahil, ücretsiz gösterilir. Teknik çözücü önbelleği ödeme kaydı değildir.

Fabrika rehberi gerçek mevcut/sonraki görünüm ve fiyatı gösterir; satın alma açık kullanıcı eylemidir. Koleksiyon /9, sahip olunan nesne kademeleri /27 ve oda /9 sayaçları kullanılan eski görünümden bağımsızdır. Temalar ve Destekçi Paketi bu temel sayıya girmez. Sıradaki hedef gerçek bölüm koşulu, ücret ve mevcut durumu gösterir. Yeni ürün bağlantısı koleksiyona veya açık Sergi Salonu'nda kullanıcı yuva seçimine gider; dolu yuva kendiliğinden değişmez.

Özgün PCM sesler Master/Music/SFX kanallarına gider. Tek döngü oynatıcısı, altı efekt sesi ve olay başına tekrar sınırlaması vardır. Sıfır düzey ilgili kanalı susturur; arka plan/duraklatma eski sesleri durdurur. Miks yakalama teknik kanıttır; dinleme değerlendirmesi değildir.

RC ses açık Android koşusunda bulunan WAV döngü sınırı çökmesi için özgün PCM kaynağı kopyalanır, sonuna ilk kare koruma örneği eklenir ve özgün döngü periyodu korunur. Paylaşılan içe aktarılmış kaynak değişmez. Küçük deterministik PCM dizisinin gerçek motor miksinde eksiksiz tekrarı ve farklı miks bloklarında eşitliği doğrulanır. İlgili motor kaydı: https://github.com/godotengine/godot/issues/119778.

Faz 5 araçları: `run_checks.py`, `validate_presentation.gd`, `validate_audio.gd`, `check_contrast.py`, gerçek dönüşümlü `validate_android_phase5.py`. Ayrı release performans kopyası `build_perf.py` ile üretilir. `benchmark_probe.gd` 10 saniye ısınma sonrasında 30 saniye monotonik motor kare aralığını bellekte toplar; CPU/GPU/sunum süresi olarak adlandırılmaz. Android PSS sorguları kare ölçümlerinden ayrıdır. Ham sonuçlar `build/performance`, `build/test-results`, `build/audio` ve `build/screenshots/0.5.0` içindedir.

Kurallar `RefCounted` tabanlı saf durum dönüşümleridir; sahne düğümü, rigid-body veya kullanıcı arayüzüne ihtiyaç duymaz. Bölüm verileri uzun kod koşullarına gömülmez. Giriş, oturum kilidi, görseller, menüler, kayıt, ses ve yerelleştirme ayrı sorumluluklardır. Headless doğrulama ikinci bir oyun kuralı uygulaması kullanmaz.

İçerik araçları 200 tam çözümü baştan sona oynatır; yalnız ilk hamleyi bulmak kanıt değildir. Hatalı ölçü/renk/katman, pin-malzemesi çakışması, yinelenen kimlik, tarif/dönüş/yuva uyumsuzluğu ve renk değişimi kopyaları reddedilir. Belirli bölüm veya durum çözülebilir ve kayıtlı çözümü oynatılabilir; oyuna geliştirme menüsü eklenmez.

`validate_core.gd` kuralları ve önceden kaydedilen 30 eski çözüm/durum/hamle izini karşılaştırır; 150 bölüm ayrıca donmuş 0.2/0.3 örnekleriyle karşılaştırılır. Solver/save/economy/transactions testleri mevcut regresyon kapılarıdır. `validate_mode_content.gd` şablon ve varyasyonların bütün çözümlerini; `validate_modes.gd` tarih/yardım/sayaç/puan/rekor ayrımını; `validate_rush_clock.gd` enjekte saatle sınırları; `validate_phase4_persistence.gd` gerçek şema 3 ve hata enjekte edilmiş atomik mod kayıtlarını sınar. `validate_phase4_ui.gd` gerçek ekran/oturum entegrasyonunu headless çalıştırır. Sentetik giriş ve headless sonucu görsel kanıt sayılmaz.

Son APK, `validate_android_phase6.py` ile açık ADB seri numaralı izole AVD'de iki telefon boyutu, küçük telefon ve dikey tablet oranında ayrıca kontrol edilir. Gerçek 0.5.0→0.6.0 güncellemesi, yeni gruplar/sonuç/seçim, oda görünümleri, normal/büyük-kontrastlı profiller ve TR/EN kapsanır. Kullanıcının Windows saati değiştirilmez. Fiziksel cihaz, Windows görüntülü kullanım, işitsel dinleme veya iOS yapılmadan tamamlandı yazılmaz. Android AVD + host GPU kare ölçümü fiziksel telefon sonucu değildir. İlk kullanıcı değerlendirmesi alındı ve çekirdek oyun beğenildi; RC2 kayıp, yardımcı ekonomisi ve fabrika anlatımını yeniler. Geniş oyuncu ve yeni denge değerlendirmesi açıktır. Güncel kanıtlar ve açık sınırlar yalnız teslim özetinde belirtilir; Faz 7 native ve kalıcılık sınırları aşağıda tanımlanır.

## Faz 6 görünüm, seçim ve ölçüm yapısı

Oda görünümü sahipliği `economy.room_looks_owned`, oda başına etkin seçim `room_looks_equipped` içinde tutulur. Eski şema 4'te ikisi de yoksa boş varsayılan eklenir; yalnız birinin kaybı geçersizdir. Doğrulama sahip olunan oda, benzersiz kampanya koşulu, katalog fiyatı, sahiplik ve gelir–harcama eşitliğini birlikte denetler. Yeni komutlar aynı ProfileTransactions/SaveStore yolunu kullanır. Yeni alanları silmek ödenmiş tutarı geri getirmez. Eski nesne kademeleri, sergiler ve günlük ödül kimlikleri bağımsız kalır.

Kampanya tamamlanması mevcut bütün bölüm kimliklerini gerektirir. 200 numarasını tek başına tamamlamak kampanya sonu sayılmaz. Bölüm seçimi 50 düğmelik havuzla görünür satırları bağlar; satır değişmedikçe aynı düğmeler kalır. Kaydırma sırasında hedef kimlik düğme meta verisinden okunur; satırın önceki bölümüne bağlı eski closure kullanılmaz.

Fabrika önbelleği en fazla üç oda sayfasıdır. Anahtar ekonomi, tamamlanma sayısı ve ayarların kanonik içeriğidir; değişiklikte ilgili sayfa yeniden kurulur. Gizli sayfaların dekor işlemesi durur. Hedefli ölçümde sayfa kurma maliyeti düşmüş olsa da görünürlük değişimindeki render çağrıları ve uzun kareler kalmıştır; önbelleğin çizim maliyetini tamamen kaldırdığı iddia edilmez.

`phase6_perf_trace.gd` yalnız ayrı ölçüm kopyasında sınırlı bellek tamponu kullanır. Seçilmiş kayıt, yerleşim, sayfa, kaynak, oda/nesne çizimi, ses ve çözücü çağrıları `instrument_phase6.py` tarafından sarılır. Örtüşen çağrı süreleri toplanıp CPU zamanı diye sunulmaz; zamanlayıcı duraklamaları içerebilir. Ham kare başlangıçlarıyla olay örtüşmesi ilişkiyi gösterir, GPU veya sürücü nedenini ispatlamaz. Kontrol–standart–düşük–kontrol aynı APK içindedir; son çalışmada bulmaca, yeni görünümlü fabrika ve Rush da aynı pakete eklenir. Hedefler değişmez; boş sahne p95'i oyundan çıkarılarak uygulama maliyeti hesaplanmaz.

## Faz 7 mağaza, dayanıklılık ve native sınırları

`data/store_catalog.json` tek kalıcı ürün ve platform eşlemelerinin kaynağıdır. `FactoryCommerce`, doğrulanmış makbuzları işlem kimliğiyle tekilleştirir; doğrulanmış iptal mezar taşı eski tekrar teslimle geri açılamaz. Premium oda seçimi, kazanılmış oda görünümü ve nesne kademesinden ayrıdır. Kilitli odada kullanılamaz; oda açılınca ücretsiz seçilir. Normal görünüm seçimi aynı bütün profil işleminde premium seçimini kaldırır. Jeton veya oyun avantajı vermez.

Günlük temel +100, mevcut üretim işlemiyle kaydedilir. Bonus yalnız COMPLETE serinin sonuç ekranında istenir. İstek sabit seri tarihini yakalar; earned olayı +50, `rewarded_daily_bonus:YYYY-MM-DD` defteri ve tamamlanmış işlem kimliğini birlikte kaydeder. Kayıt hatası aynı süreçte tekrar denenir; REQUESTED kaydı yeniden açılışta ödül kanıtı değildir. Callback ile kalıcı yazı arasındaki süreç kaybı telafi garantisine sahip değildir; reklam SSV sunucusu yoktur.

Android köprüsü gerçek Billing, AdMob ve UMP kullanır. Play imzası, uygulama/ürün/token/adet/durum doğrulaması olmadan hak verilmez. Bütün profil kalıcılaştıktan sonra ack çağrılır. İmzalama açık anahtarı ve kayıtlı ürün eksikken satın alma kapalıdır. Ağ hatası ve başarılı boş envanter önceden doğrulanmış hakkı iptal etmez. Android için yetkili sunucu/iade bildirimleri yoktur; yerel checksum saldırgan değiştirmesine karşı güvenlik iddiası taşımaz. iOS kaynak köprüsü verified StoreKit 2 ve AppTransaction bundle kontrolünden sonra aynı sırayla finish yapar; macOS üzerinde derlenip denenmeden doğrulanmış sayılmaz.

UMP `canRequestAds` reklam yüklemesini yönetir; gerekli gizlilik seçenekleri görünürdür. iOS UMP ve ATT ayrıdır; ATT isteği/IDFA izni uygulanmamıştır ve ödül izleme iznine bağlı değildir. Tam ekran native akışta oyun girdisi örtülür ve ses askıya alınır. Windows'ta native hizmet yokluğu çevrim dışı oyunu engellemez. Otomatik sağlayıcı yalnız dışlanan `tools/` alanındadır.

Native geri isteğinin 250 ms içinde tekrarı tek gezinme hareketi sayılır; aynı hareket duraklatıp hemen duraklatmadan çıkamaz. Bu koruma yalnız gezinmeyi etkiler; 650 ms kesim kilidini, ödül işlemlerini veya Rush saatini değiştirmez. İlk kullanım Android tam ekran tanıtımı işletim sisteminin arayüzüdür; native test bunu oyun ekranı sanmaz.

Hedefli performans turunda sağlam önceki ana kayıt ve doğrulanmış `bak.tmp` başarıyla yedeğe çevrildiyse aynı yedeğin dördüncü kez okunması kaldırılır. Sağlıklı kayıtta yeni tmp, eski ana kayıt ve yedek tmp doğrulamaları kalır; bozuk/kayıp ana kayıt kurtarması yedeği ayrıca denetler. Statik oda yüzeyleri ve metinleri 2× SubViewport'a bir kez çizilir; hareketli nesneler ayrı kalır. Ölçüm APK'sı aynı native SDK'larla ses açık/sessiz ve kazanılmış/premium görünümleri kapsar. Bu değişiklikler hedef FPS'in sağlandığı anlamına gelmez.
