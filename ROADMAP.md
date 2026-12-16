# PUNCH FACTORY yol haritası

## 1.0.0 · Build 1 sonrası oyuncu revizyonu

Eski bölüm tariflerini ve çözümlerini sabitleyen karar kaldırıldı. Kimlikler, sıra, ürünler ve FactoryRules korunur. Tek renkli kalıplardan iki, üç ve dört renkli desenlere geçilir. Yeni çözümler, zor seçimler ve geri dönüşler gerçek kurallarla denetlenir. Değişen aktif bölüm bildirimle yeniden hazırlanır. Tamamlamalar, eski bedeller, iki bakiye, oda ve mağaza hakları saklanır.

Kayıt sonrası ücretsiz kalıp seçimi, ortak bakiye göstergeleri ve sabit ana eylemler önceliklidir. Yeniden başlatma duraklatma menüsündedir. Jeton kataloğu üretim araçlarını, sergi düzenini ve tekil sevkiyat hedeflerini birleştirir. Mevcut Destekçi Paketi yalnız görseldir. Gerçek mağaza ve TestFlight kanıtları [tek güncel özette](docs/GELISTIRME_RAPORU.md) yer alır.

## Geçmiş sürümler

Aşağıdaki kapsam ve sayılar ilgili fazın tarihsel kabul koşullarıdır. Güncel tasarım yukarıdaki revizyonu izler.

Kullanıcı tercihi: Ara oynama/test onayı beklenmez. Teknik, headless ve izole AVD doğrulamaları bağımsız sürer. İlk kullanıcı değerlendirmesi alındı; çekirdek oyun, görünüm ve genel deneyim beğenildi. Bu geri bildirim bütün oyuncular, pazar veya platformlar için insan doğrulaması değildir; yeni yardımcı dengesi optimum ilan edilmez.

## Faz 1 / 0.1.0 — Oynanabilir temel

Kapsam: 30 bölüm, üç ürün, kesme, sütun yerçekimi, döndürme, çok renkli kalıplar, görünür montaj, oynayarak öğretici, TR/EN, güvenilir yerel kayıt ve Windows/Android test paketleri.

Tamamlanan kaynak işleri:

- [x] Deterministik 6×6 kurallar; beş bağlantılı kalıp ailesi; serbest tarif seçimi.
- [x] 30 farklı bölüm ve üç ürün; her bölüm için tam çözüm; 25 sıkışma/geri alma yolu.
- [x] Başlangıç menüsü, öğretici, devam etme, bölüm seçimi, oyun, duraklatma, sonuç, sonraki bölüm ve ayarlar.
- [x] Dokunma sürükle–bırak, seçip dokunma ve fare; önizleme ve tekrar giriş kilidi.
- [x] Ürün yuvalarına montaj, kısa pres/düşüş/montaj hareketleri, ayarlanabilir ses ve titreşim.
- [x] TR/EN metin anahtarları ve kaydedilen tercih.
- [x] Sürümlü, geçici dosya/yedek yaklaşımıyla kayıt; yeniden açıldıktan sonra geri alma; tutarlı tamamlama.
- [x] Tekrarlanabilir headless doğrulama ve paket/AVD PowerShell betikleri.
- [x] Windows EXE/PCK/ZIP ve ARM64+x86_64 Android debug APK; izole Windows açılışı ve Android kurulumu.
- [x] Son APK ile 1080×1920 ve 1080×2400 AVD dokunmatik/görsel kontrolleri; kampanya sonu doğrulaması.
- [x] Teslim raporu, bölüm tasarımı, kullanım belgeleri ve paketlenmiş lisans bildirimleri.

Kabul koşulları:

| Kapı | Gereken kanıt |
|---|---|
| Kaynaklar | Gerçek Godot 4.7.2 importu ve hatasız betik yüklemesi |
| Kurallar | 30/30 tam çözüm; geçersiz kesim, renkli dönüş, yerçekimi, yuva/miktar tutarlılığı |
| Anlamlı seçim | En az iki geçerli başlangıçtan sıkışma yolu, geri alma ve tamamlayan alternatif; uygulamada 25 yol |
| Kayıt | Bozulma/yedek, yarım yazma, yeniden açma, geçmiş ve tamamlamanın tekil kalması |
| Giriş | Gerçek dokunma olay yolu, hızlı/çift giriş kilidi, iptal, ikinci parmak, tabla dışında bırakma |
| Görsel kontrol | Öğretici, geçerli/geçersiz kesim, dönüş, çok renkli tarif, geri alma, sonuç/sonraki bölüm, kapat/devam, TR/EN |
| Ekranlar | 1080×1920 ve 1080×2400 görüntülerinde güvenli alan, alt kontroller ve metinler |
| Windows | EXE + gerekli PCK; bütün dosyaları içeren ZIP; paket açılış kontrolü |
| Android | ARM64 debug APK, AVD için x86_64; kurulum, açılış ve Android dokunmatik akışı |
| Teslim | README, DESIGN, bölüm tasarımı, kaynak/lisans dökümü ve açık engelleri saklamayan rapor |

Kaynak uygulaması ve headless sonuçlar, görsel/platform kapılarının yerine geçmez. Bu kapıların tamamlanan/bekleyen durumu teslim raporunda ayrı belirtilir. Fiziksel ARM64 cihaz, gerçek iOS derlemesi/testi ve ölçülmüş geniş cihaz performansı sonraki çalışmalar için açık kalır.

## Faz 2 / 0.2.0 — Daha geniş kampanya ve içerik araçları

Durum: **Tamamlandı; 0.2.0 teslim edildi.** İlk 30 bölüm korunarak 150 bölüm, altı yeni ürünle dokuz ürün, sabit pimler, iki katmanlı malzemeler, içerik hazırlama/oynatma/çözme/doğrulama araçları ve mevcut durumdan çözüm arayan ipucu. RC2 kullanıcı talimatı, eski ücretsiz yardımcı kuralını değiştirir: teslim edilmiş ipucu 2, geri alma 1 Elmas; yeniden başlatma ücretsizdir.

- [x] 150 tam çözüm ve ilk 30 bölümün eski durum/hamle karşılaştırması.
- [x] Pimlerin ayırdığı yerçekimi bölmeleri; üst katman kesimi ve katman sırası.
- [x] Bütçeli, karelere yayılan çözücü; SOLVED/UNSOLVABLE/UNKNOWN ayrımı ve eski sonuç iptali.
- [x] Gerçek 0.1.0 kayıtlarıyla göç; aktif geçmişi koruma ve 30→31 açılması.
- [x] Windows 0.2.0 EXE/PCK/ZIP ve ARM64+x86_64 APK üretimi.
- [x] Güncel APK ile 1080×1920 ve 1080×2400 izole AVD akışları; gerçek eski APK'dan güncelleme ve altı yeni ürün montajı.
- [x] Tek güncel teslim özeti: `docs/GELISTIRME_RAPORU.md`; ham kanıtlar sürümle ayrılan test/görüntü klasörlerinde.

Kabul: Bütün 150 bölümün tam çözümü üretim kurallarıyla doğrulanır; yeni mekanikler kısa öğreticiyle sunulur. İçerik aracı yanlış veya çözümsüz veriyi açık hata ile reddeder. İpucu, oyuncunun o anki tabla/tarif durumundan yasal devam çözümü arar; başlangıç çözümü değiştirilmiş duruma körlemesine uygulanmaz. Yeni içerik sürümünde kayıt geçişi tamamlananları ve tercihleri korur.

## Faz 3 / 0.3.0 — Fabrika ve koleksiyon

Durum: **Tamamlandı; 0.3.0 teslim edildi.** Montaj Atölyesi, Sergi Salonu ve Sevkiyat Atölyesi; dokuz nesne × üç görünür kademe; Jeton/Coins; dokuz ürün koleksiyonu ve üç sergi yuvası.

- [x] İlk benzersiz tamamlama +100, tekrar +0; ödül ve fiyatlar tek katalogdan.
- [x] Sergi Salonu için 20 bölüm +300, Sevkiyat için 60 bölüm +600; koşul ve fiyat ayrı.
- [x] 27 geliştirme 12.600, oda açılışları 900, katalog 13.500; 150 bölüm sonunda kalan 1.500 Jeton.
- [x] Sahip olunan/etkin kademe ayrımı, ücretsiz eski görünüm ve tekil sergi takası.
- [x] Şema 3; 0.1/0.2 tamamlanmış gerçek kimliklerden bir defalık toplu hak ediş ve ürün açılması.
- [x] Kaydetmeden başarı yayımlamayan işlemler; çift hedef, yetersiz bakiye, tutarlı yedek ve bulmaca geri alma ayrımı.
- [x] Son 0.3.0 Windows ZIP ve ARM64/x86_64 APK paket doğrulaması.
- [x] Güncel APK'da iki boyutlu AVD, gerçek 0.2→0.3 güncelleme ve kademe öncesi/sonrası görsel kontrol.

Kabul: Fabrika/koleksiyon durumu tek profil görüntüsünden geri gelir. Sonuç animasyonu ödül vermez; gerçekleşmiş işlemi gösterir. Satın alma belirli hedef kademe taşır; yeterli bakiye olsa da aynı hedefin çift dokunması ikinci ücret veya sonraki kademe oluşturmaz. Oda/kozmetik harcamaları kesim, ipucu, geri alma, yeniden başlatma veya kampanya açılmalarını değiştirmez. İnsan eğlence/denge değerlendirmesi geliştirme sonunda bekler.

## Faz 4 / 0.4.0 — Alternatif oyun modları

Durum: **Tamamlandı; 0.4.0 teslim edildi.** Üç mod 30 benzersiz kampanya tamamlamasında ücretsiz açılır. Kampanya 150 bölüm olarak kalır; modların ürünleri kampanya ilerlemesi, oda koşulu veya koleksiyon açılması sayılmaz.

- [x] Kampanyadan ayrı 24 şablon: 8 kolay, 8 orta, 8 ileri; her varyasyonun tam FactoryRules çözüm tanığı ve sınırlı yedek üretim.
- [x] UTC tarihli üç günlük sipariş; saklanan başlangıçlar/geçmiş, gece yarısında devam ve `daily:YYYY-MM-DD` başına bir kez toplam +100 Jeton.
- [x] Sonsuzda ayrı sonlu siparişler, sınırlı zorluk, kaydedilen seçim geçmişi, toplam ürün ve en uzun yardımsız seri; sıfır Jeton.
- [x] Rush'ta 90 saniye monotonik aktif süre, ürün başına tekil +100 puan, kalıcı yardım işareti ve ayrı yardımsız rekor; sıfır Jeton.
- [x] PAUSED kalan süreyi korur; temiz duraklamadan kapanmış ACTIVE koşu INTERRUPTED olur ve kalıcı puanı korunur.
- [x] Kampanya ve üç modun ayrı kayıtları; kural sürümüne bağlı yerel maksimum rekorlar; atomik sipariş/puan/ödül geçişleri.
- [x] Şema 4, gerçek 0.3.0 harcanmış bakiye/fabrika/sergi/geçmiş göçü; eski 0.1/0.2 zinciri ve bütün profil yedeği.
- [x] Üretim ekonomi hesabı: 150 kampanya sonrası katalogdan kalan 1.500; +7 farklı günlük seriyle 2.200; +30 seriyle 4.500.

Teslim kapıları: Son kaynaktan 0.4.0 Windows EXE/PCK/ZIP ve sürüm kodu 4 ARM64/x86_64 APK üretilir. Gerçek 0.3.0 APK'sından veriyi silmeden güncelleme, iki AVD boyutu, TR/EN, modlar arası geçiş, yardım, günlük tek ödül, Sonsuz seri, Rush duraklatma/kesinti/tekrar ve en az bir gerçek 90 saniyelik aktif koşu doğrulanır. Güncel tamamlanan kapılar ve ham kanıt yolları yalnız teslim özetinde belirtilir; hızlandırılmış saat, görsel veya fiziksel cihaz testi yerine sayılmaz.

Ekonomi etkisi: Katalog 13.500, kampanya geliri 15.000 olarak korunur; günlük gelir tarihe bağlı olarak birikir. Yedi gün 700, otuz gün 3.000 ek Jeton getirir. Bu, kozmetik harcama zamanını değiştirir fakat 20/60 kampanya koşulunu ilerletmez. Faz 6'nın 200 bölüm dengelemesi kampanya ve biriken günlük geliri birlikte simüle etmelidir; Faz 4 kapsamında fiyat veya 200 bölümlük kampanya değişikliği yoktur. Offline cihaz tarihi güvenilir biçimde doğrulanmış kabul edilmez.

## Faz 5 / 0.5.0 — Sunum, erişilebilirlik ve performans

Durum: **Sunum, erişilebilirlik ve ses uygulandı; performans hedefi açık.** Faz 4'ün süre, duraklatma örtüsü, sonuç metinleri ve ayrı mod kayıtları korunur. Faz 5 tesliminde 150 bölüm, 24 şablon, kurallar ve ekonomi değişmedi.

- [x] Merkezi sıcak fabrika teması; sembollü malzemeler, belirgin alt katman şeridi, metal pimler, pres/düşüş/montaj sunumu.
- [x] Kozmetik animasyondan bağımsız 650 ms hamle kilidi; normal, azaltılmış hareket ve düşük efektte eşit mantıksal sonuç.
- [x] Kalıcı %125 yazı, yüksek kontrast, azaltılmış hareket, düşük efekt ve bağımsız ses düzeyleri; hesaplanan kontrast çiftleri.
- [x] Piksel/yoğunluk dönüşümünden 48 dp hedefleri; sınırlı tablet genişliği ve kaydırılan uzun sayfalar. Kaydırma, düğme veya oda seçimini etkinleştirmez.
- [x] Fabrikada sahip olunan/kullanılan/önizlenen kademelerin ayrı gösterimi; koleksiyon ve sergi düzeninin korunması.
- [x] Özgün 11 efekt ve müzik döngüsü; Master/Music/SFX, sınırlı eşzamanlı ses, gerçek motor miksinin teknik yakalanması ve analizi.
- [x] Şema 4 üzerinde güvenli ayar varsayılanları; gerçek 0.4 APK'dan veri silmeden güncelleme, eski sessiz tercih ve harcanmış bakiye/geçmiş korunması.
- [x] Korunmuş 0.4 kaynaklarıyla aynı release ölçüm probu; ölçülmüş yeniden çizim/kaynak/kayıt maliyetleri için sınırlı önbellekler ve statik çizimin korunması.
- [x] Windows EXE/PCK/ZIP, Android debug ve ayrı release test APK'sı; kaynak/paket manifesti ve teknik regresyonlar.

Kabul kanıtları ve son ölçülen değerler yalnız güncel teslim özetindedir. Ortalama 58 FPS ve p95 20 ms proje hedefleridir; hedef dışı sonuçlar başarı olarak yazılmaz. Motor kare aralığı, GPU süresi ve fiziksel cihaz performansı birbirinin yerine geçmez. Gerçek dinleme, ekran okuyucu, Windows GUI, fiziksel cihaz ve iOS doğrulamaları ayrıca yapılmadıkça tamamlanmış sayılmaz. İnsan değerlendirmesi geliştirme sonundaki toplu oturumda bekler.

## Faz 6 / 0.6.0 — Teknik dengeleme ve 200 bölüm

Durum: **200 bölüm ve teknik dengeleme tamamlandı; insan değerlendirmesi geliştirme sonunda bekliyor.** İlk 150 veri nesnesi korunur. 151–200 katman, pim, çok renkli dönüş, konum ve sıra seçimini beş grupta birleştirir. Daha odaklı ve birleşik karar hedefleri dönüşümlüdür; bu tasarım hedefi insan zorluk ölçümü değildir.

Teknik kapılar: 200 tam FactoryRules çözümü; yeni 50 başlangıçtan ipucu; beş gruptan on farklı durum/geri alma/yeniden başlatma örneği; SOLVED/UNSOLVABLE/UNKNOWN ayrımı. Eski katalog 13.500, yeni görünümler 4.500, toplam 18.000; 200 bölümden kalan 2.000 ve 7/30 günlüklerle 2.700/5.000 üretim komutlarıyla doğrulanır. Şema 4'e eklenen boş görünüm alanları eski parayı, aktif denemeleri, günlük kimlikleri, modları ve rekorları korur. Fabrika sayfaları en fazla üç öğelik önbellekte yeniden kullanılır; görünmeyen dekorlar durur. Son performans paketinin iki çözünürlükte ölçümü ve platform sınırları güncel teslim özetindedir; hedef 58 FPS / p95≤20 ms olarak kalır.

## Faz 7 / 1.0.0 yayın adayı — Mağaza hazırlığı

Yerel kapsam: günlük seri başına earned olayıyla +50, kalıcı Destekçi Paketi ve üç yeni görünüm, şema 5 göçü, Android Billing/AdMob/UMP ve iOS StoreKit 2 kaynakları, AAB, TR/EN mağaza materyalleri. Üretim yapılandırması, gerçek mağaza sandbox testleri, macOS/Xcode derlemesi, performans hedefi ve insan değerlendirmesi ayrı açık koşullardır. Mağaza yükleme/yayımlama bu görevin kapsamında değildir.

Kabul: Reklam tamamen isteğe bağlıdır; ödül iptal/yeniden denemede çoğalmaz. Satın alma, başarısızlık ve geri yükleme mağaza test ortamında doğrulanır. Android AAB gerçek Play test kanalında; iOS gerçek macOS/Xcode derlemesiyle TestFlight'ta test edilir. Gizlilik, ürün bilgileri, ekran görüntüleri ve mağaza materyalleri uygulamayla tutarlı olur. Hedef platformların yayın engelleri kapatılır ve aday sürüm yeniden doğrulanır. Mağaza hesap işlemleri/yüklemeler ayrıca yetkilendirilir; mevcut görev bunları kapsamaz.

Geliştirme sonundaki toplu insan değerlendirmesi hâlen bekler. Şimdi kullanıcıdan oynama veya dinleme onayı istenmez. Kontrol listesi:

- İlk oynayışta anlaşılma.
- Kesme ve montaj hissi.
- Orta/ileri bölümlerde anlamlı karar verme.
- Günlük, Sonsuz ve Rush'ın birbirinden farkı.
- Fabrika ilerlemesi ve isteğe bağlı görünüm seçimleri.
- Ses ve fiziksel dokunma.
- Gerçek cihaz akıcılığı.

Gerçek oyuncu oturumu olmadan D1/D7, terk oranı, insan tamamlama süresi, memnuniyet veya eğlence sonucu üretilmez.
