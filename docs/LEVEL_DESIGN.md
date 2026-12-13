# PUNCH FACTORY — Bölüm tasarımı ve içerik biçimi

İçerik: **0.6.0 / 200 bölüm / 9 ürün**. İlk 150 bölümün tam veri nesneleri korunmuştur. Güncel teslim özeti yalnız `GELISTIRME_RAPORU.md` dosyasıdır. Bu belge içerik tasarımı ve araç kullanımı için teknik başvuru kaynağıdır.

## Korunan içerik ve öğretim sırası

1–30 bölüm nesneleri `tests/fixtures/v0.1.0/levels.json` ile aynıdır; kimlik, sıra, tabla, tarif, çözüm ve ürün yuvaları değiştirilmedi. İlk iki bölüm 1–2 kesim, kalan eski bölümler 3–6 kesimdir. Yeni siparişler 3–8 kesim içerir.

| Aralık | Tasarım odağı |
|---|---|
| 1–30 | Korunan Faz 1 öğreticisi ve kampanyası |
| 31–45 | Mevcut kurallarla konum, sıra ve ortak sütunlar |
| 46–60 | Az sayıda sabit pim ve ayrı yerçekimi bölmeleri |
| 61–80 | Pimler, döndürme ve çok renkli tarifler |
| 81–95 | Görünen üst katman ve açılacak alt renk |
| 96–115 | Tek/çift katmanı birlikte kesme, desen ve dönüş |
| 116–140 | Pim bölmeleri içinde katman planlaması |
| 141–150 | 6–8 kesimli birleşik kurallar |
| 151–160 | Üst katmandan sonra açığa çıkan rengi planlama |
| 161–170 | Pim bölmelerinde konum ve kesim sırası |
| 171–180 | Çok renkli kalıp, dönüş ve katman sırası |
| 181–190 | Pim, katman ve farklı geçerli kesim konumları |
| 191–200 | Birleşik final siparişleri; 200 Usta Üretim Siparişi |

Bölüm 46 kısa bir L + iki ikili siparişidir. `(3,4)` pimi L kalıbının boş köşesine denk gelir: pim kesilmez, L kesimi geçerlidir ve pimin üstündeki mavi çift düşmez. Bölüm 81 iki `[turuncu,mavi]` hücreyle üst katman kesildiğinde alt rengin aynı yerde açılmasını öğretir; bağımsız L parçası üçüncü kesimdir.

Zorluk, dolu hücre veya çözücü düğüm sayısı olarak adlandırılmamıştır. Konum/sıra, destek sınırı ve açığa çıkacak renk kararları hedeflenir. İnsan oyun hissi ve zorluk değerlendirmesi bütün geliştirme fazlarının sonundaki toplu değerlendirmeye ertelenmiştir.

## Veri biçimi

- `board`: 6×6. Yeni hücre `[]`, `[üst]` veya `[üst, alt]`; renkler 1–4. Eski 0–4 tamsayı hücreler aynı davranışla normalize edilir.
- `pins`: sabit `[x,y]` koordinatları; malzeme rengi değildir ve malzemeyle çakışamaz. Her pin sütunu ayrı düşüş bölmelerine ayırır.
- `recipes`: benzersiz `id`, bağlı `cells:[x,y,renk]`, `quantity`, izinli `rotations:0..3`, ürünün benzersiz `slots` kimlikleri. Bölüm başına en fazla üç tarif.
- `solution`: `{recipe,x,y,rotation}` adımları; konum dönmüş kalıbın normalize sol üst köşesidir. Bütün ara durumlar gerçek `FactoryRules` ile oynatılır.
- `trap_path`, `recovery_undo_count`: geçerli kesimlerle sıkışma ve kurallar düzeyinde başlangıca geri dönüş tanığıdır; oyuncuya uygulanacak ipucu kuyruğu değildir. RC2'de oyuncunun her geri alması 1 Elmas, yeniden başlatması ücretsizdir.
- `title_tr/en`, `objective_tr/en`, `mechanic` ve yeni içerikte `mechanics`: kısa amaç ve öğretim bağlamı. `design_metrics` yalnız teknik ölçümlerdir.

Faz 2'de eklenen altı ürün sekizer adlandırılmış yuva taşır. 12 piksellik ürün hücreleri, 280×140 ürün alanında bütün döndürülmüş kalıplarla çakışmadan yerleşir. Oyundaki ayrı silüetler tren, uçak, yelkenli, helikopter, itfaiye ve vinçtir. Faz 6 yeni ürün veya kalıp ailesi eklemez.

151–200 siparişleri 5–8 başarılı kesim içerir; her grupta `focused` ve `combined_choices` tasarım hedefleri dönüşümlüdür. Başarı yolu ve `design_evidence` üst katman açılması, düşüş, pim desteği, dönüş ve başlangıç alternatiflerinin gerçek kurallarla ölçülmüş izlerini taşır. Amaç metinleri somut sütun, açılma ve pim bilgilerini kullanır. Bu ölçümler insan zorluğu değildir.

`author_phase6.gd -- --write` yalnız korunmuş ilk 150'ye yeni 50'yi ekler; `--refresh-evidence` aynı tablalar için teknik izleri yeniler. `validate_content.gd` birebir ve palet yeniden adlandırma tekrarlarını, tarif/montajı, pim/katmanları ve bütün 200 tanığı denetler. Yerçekimi nedeniyle tüm geometrik dönüşümler eşdeğer sayılmaz. `validate_phase6_content.gd` beş gruptan ikişer farklı çözülebilir durumu, yanlış seçimden geri almayı ve yeniden başlatmayı sınar. İpucu yolunun tamamı FactoryRules ile oynatılır; yasal kesim varken UNSOLVABLE ve bütçe dolunca UNKNOWN ayrı kaydedilir. Ham durumlar, tanıklar, arama maliyetleri ve seçim örnekleri `build/test-results/phase6-content-analysis.json` içindedir.

## Tekrarlanabilir içerik araçları

Proje kökünde PowerShell:

```powershell
$godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --script res://tools/content_tool.gd -- validate
& $godot --headless --path . --script res://tools/content_tool.gd -- list --level 46
& $godot --headless --path . --script res://tools/content_tool.gd -- replay --level 116 --steps 1 --output res://build/current-state.json
& $godot --headless --path . --script res://tools/content_tool.gd -- solve --level 116 --state res://build/current-state.json --nodes 50000 --time-ms 1500
# Bütün 120 yeni bölümü deterministik olarak tekrar oluşturur:
& $godot --headless --path . --script res://tools/author_phase6.gd -- --write
```

`solve --state` ham oyun durumu, replay çıktısı veya checksum içeren SaveStore zarfını okur. Yanlış durumu/geçmişi reddeder; sessizce yeniden başlatmaz. `SOLVED` yolu tekrar doğrulanır; `UNSOLVABLE` ve bütçe dolduğunda `UNKNOWN` ayrıdır. Çıkış kodları sırasıyla 0, 0, 2; hatalı veri 1. Açık `--output` dışında araçlar salt okunur.

Hazırlama aracı sabit tohumlu ters yerleştirme ile aday üretir: pim bölmesine yeni hücre ekler veya tek katmanın üstüne ikinci katman koyar. İleri oyun kurallarının ikinci kopyasını içermez. Her aday üretim kurallarıyla doğrulanır; Faz 6 aracı ilk 150'yi korur ve yeni 50 hazır olunca toplam 200'ü yazar. Çalışan kampanyada rastgele malzeme üretimi yoktur.

## İçerik denetimi

Gerçek `tools/validate_content.gd` sonucu: **200/200 tam çözüm, 192 sıkışma/geri alma yolu, 9 ürün; ilk 150 veri nesnesi korunuyor.** Kanıt `build/test-results/content.json`. Renklerin kanonik yeniden adlandırılmasıyla da yeni 50'de açık tekrar yoktur. Her pimli bölümde en az bir pim gerçekten malzemeyi taşır. Yeni katmanlı bölümlerde tek ve çift katmanı aynı kesimde kullanan adım üretim kurallarından yeniden bulunur.

Doğrulayıcı boyut, renk/katman derinliği, malzeme-pim çakışması, tekrar kimlik, tarif ailesi/bağlılığı/miktarı/yönü, yuva eşleşmesi/taşma/çakışma, tam çözüm, yerçekiminde oturmuş başlangıç ve birebir/basit renk kopyalarını denetler. Hatalı örneklerin gerçekten reddedildiği ayrıca kontrol edilir. Bunlar insan değerlendirmesi değildir.

## Korunan 1–150 bölümlerinin amaçları

| No | Ürün | Kesim | Mekanik | Tasarım amacı | Çözüm |
|---|---|---:|---|---|---|
| 001 | Mini Robot | 1 | select | Kalıbı seç; aynı sembollere yerleştir. | PASS |
| 002 | Oyuncak Araba | 2 | select | İki kart arasında seçim yap, iki modülü tamamla. | PASS |
| 003 | Mini Roket | 3 | quantity | Bir tariften iki parça gerektiğini sayıyla takip et. | PASS |
| 004 | Mini Robot | 3 | shape | L kalıbının boş köşesini kesime dahil etme. | PASS |
| 005 | Oyuncak Araba | 3 | choice | Üç tarif arasından istediğini seç, artan malzeme kalabilir. | PASS |
| 006 | Mini Roket | 3 | gravity | Alttaki kesimin üstteki malzemeyi nasıl indirdiğini izle. | PASS |
| 007 | Mini Robot | 3 | gravity | Farklı sütun yüksekliklerinden sonra bir köşe oluştur. | PASS |
| 008 | Oyuncak Araba | 4 | order | Geçerli ilk konumları karşılaştır; bir seçim siparişi sıkıştırabilir. | PASS |
| 009 | Mini Roket | 3 | order | T parçasının orta sütunu ile iki yanını birlikte planla. | PASS |
| 010 | Mini Robot | 4 | gravity | Aynı L tarifini ikinci kez üretmek için sütun sırasını koru. | PASS |
| 011 | Oyuncak Araba | 3 | rotate | Dikey şerit için kalıbı 90 derece döndür. | PASS |
| 012 | Mini Roket | 3 | rotate | Aynalama olmadan L kalıbının yönünü değiştir. | PASS |
| 013 | Mini Robot | 3 | rotate | T kalıbının orta çıkıntısını yatay yönde kullan. | PASS |
| 014 | Oyuncak Araba | 4 | order_rotate | Uzun ve kısa şeritleri aynı sütunlarda yönet. | PASS |
| 015 | Mini Roket | 4 | order_rotate | Düşüşten sonra kalıpların yeni yönünü yeniden değerlendir. | PASS |
| 016 | Mini Robot | 4 | trap | Erken bir kesim ikinci köşeyi bozabilir; geri al ve değiştir. | PASS |
| 017 | Oyuncak Araba | 4 | rotate | İki T parçasının merkez desteklerini farklı yönlerde kullan. | PASS |
| 018 | Mini Roket | 4 | order_rotate | Uzun şeridi çıkarınca oluşan iki farklı köşeyi fark et. | PASS |
| 019 | Mini Robot | 5 | order_rotate | Beş modüllü siparişte ortak sütunların yüksekliğini yönet. | PASS |
| 020 | Oyuncak Araba | 5 | order_rotate | Üç farklı kalıbın yönünü ve kesim sırasını birleştir. | PASS |
| 021 | Mini Roket | 3 | multicolor | Bir kalıptaki her hücrenin rengini ve sembolünü eşleştir. | PASS |
| 022 | Mini Robot | 3 | multicolor_rotate | L döndüğünde renk deseni de birlikte döner. | PASS |
| 023 | Oyuncak Araba | 4 | multicolor_rotate | Kare aynı görünse de renk düzeninin yönü önemlidir. | PASS |
| 024 | Mini Roket | 4 | multicolor_order | Çok renkli uzun şeritleri köşe tarifleriyle birlikte koru. | PASS |
| 025 | Mini Robot | 4 | multicolor_order | Dört sembolü takip ederken T çıkıntısının yerini koru. | PASS |
| 026 | Oyuncak Araba | 5 | multicolor_trap | Aynı desenin iki konumundan biri devam yolunu kapatabilir. | PASS |
| 027 | Mini Roket | 5 | multicolor_order | İki kare modülünü düşüşlerle ayır, sonraki deseni koru. | PASS |
| 028 | Mini Robot | 5 | multicolor_order | Beş kesimde ortak sütunların içindeki renk sırasını değerlendir. | PASS |
| 029 | Oyuncak Araba | 5 | multicolor_order | Kare, şerit ve köşeyi renk deseniyle birlikte sırala. | PASS |
| 030 | Mini Roket | 6 | finale | Altı kesimle bütün temel kuralları bir siparişte birleştir. | PASS |
| 031 | Mini Tren | 5 | gravity_rotation_order_multicolor | köşe kalıbının iki konumunu karşılaştır; alttaki parçayı koruyacak sırayı seç. | PASS |
| 032 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor | T kesimiyle farklı yükseklikteki sütunları hizala. | PASS |
| 033 | Yelkenli | 4 | gravity_rotation_order_multicolor | üçlü parçasından sonra gereken deseni önceden düşün. | PASS |
| 034 | Mini Helikopter | 5 | gravity_rotation_order_multicolor | Aynı sütunu paylaşan T ve diğer tarifleri sırala. | PASS |
| 035 | İtfaiye Aracı | 6 | gravity_rotation_order_multicolor | ikili kalıbını döndürerek komşu malzemeyi yerinde bırak. | PASS |
| 036 | Mini Vinç | 4 | gravity_rotation_order_multicolor | ikili kalıbının iki konumunu karşılaştır; alttaki parçayı koruyacak sırayı seç. | PASS |
| 037 | Mini Tren | 5 | gravity_rotation_order_multicolor | üçlü kesimiyle farklı yükseklikteki sütunları hizala. | PASS |
| 038 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor | köşe parçasından sonra gereken deseni önceden düşün. | PASS |
| 039 | Yelkenli | 4 | gravity_rotation_order_multicolor | Aynı sütunu paylaşan üçlü ve diğer tarifleri sırala. | PASS |
| 040 | Mini Helikopter | 5 | gravity_rotation_order_multicolor | köşe kalıbını döndürerek komşu malzemeyi yerinde bırak. | PASS |
| 041 | İtfaiye Aracı | 6 | gravity_rotation_order_multicolor | köşe kalıbının iki konumunu karşılaştır; alttaki parçayı koruyacak sırayı seç. | PASS |
| 042 | Mini Vinç | 4 | gravity_rotation_order_multicolor | köşe kesimiyle farklı yükseklikteki sütunları hizala. | PASS |
| 043 | Mini Tren | 5 | gravity_rotation_order_multicolor | köşe parçasından sonra gereken deseni önceden düşün. | PASS |
| 044 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor | Aynı sütunu paylaşan kare ve diğer tarifleri sırala. | PASS |
| 045 | Yelkenli | 4 | gravity_rotation_order_multicolor | ikili kalıbını döndürerek komşu malzemeyi yerinde bırak. | PASS |
| 046 | Mini Helikopter | 3 | gravity_rotation_order_pins | L'nin boş köşesindeki pime dokunmadan kes; üstteki mavi çift pimin üzerinde kalır. | PASS |
| 047 | İtfaiye Aracı | 4 | gravity_rotation_order_pins | üçlü kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 048 | Mini Vinç | 3 | gravity_rotation_order_pins | Pimin ayırdığı bölmelerde köşe deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 049 | Mini Tren | 4 | gravity_rotation_order_pins | üçlü parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 050 | Oyuncak Uçak | 3 | gravity_rotation_order_pins | kare için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 051 | Yelkenli | 4 | gravity_rotation_order_pins | ikili kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 052 | Mini Helikopter | 3 | gravity_rotation_order_pins | köşe kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 053 | İtfaiye Aracı | 4 | gravity_rotation_order_pins | Pimin ayırdığı bölmelerde köşe deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 054 | Mini Vinç | 3 | gravity_rotation_order_pins | T parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 055 | Mini Tren | 4 | gravity_rotation_order_pins | ikili için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 056 | Oyuncak Uçak | 3 | gravity_rotation_order_pins | T kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 057 | Yelkenli | 4 | gravity_rotation_order_pins | üçlü kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 058 | Mini Helikopter | 3 | gravity_rotation_order_pins | Pimin ayırdığı bölmelerde köşe deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 059 | İtfaiye Aracı | 4 | gravity_rotation_order_pins | ikili parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 060 | Mini Vinç | 3 | gravity_rotation_order_pins | ikili için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 061 | Mini Tren | 5 | gravity_rotation_order_multicolor_pins | köşe kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 062 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_pins | kare kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 063 | Yelkenli | 4 | gravity_rotation_order_multicolor_pins | Pimin ayırdığı bölmelerde T deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 064 | Mini Helikopter | 5 | gravity_rotation_order_multicolor_pins | köşe parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 065 | İtfaiye Aracı | 6 | gravity_rotation_order_multicolor_pins | ikili için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 066 | Mini Vinç | 4 | gravity_rotation_order_multicolor_pins | üçlü kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 067 | Mini Tren | 5 | gravity_rotation_order_multicolor_pins | köşe kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 068 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_pins | Pimin ayırdığı bölmelerde kare deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 069 | Yelkenli | 4 | gravity_rotation_order_multicolor_pins | köşe parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 070 | Mini Helikopter | 5 | gravity_rotation_order_multicolor_pins | ikili için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 071 | İtfaiye Aracı | 6 | gravity_rotation_order_multicolor_pins | kare kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 072 | Mini Vinç | 4 | gravity_rotation_order_multicolor_pins | köşe kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 073 | Mini Tren | 5 | gravity_rotation_order_multicolor_pins | Pimin ayırdığı bölmelerde üçlü deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 074 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_pins | kare parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 075 | Yelkenli | 4 | gravity_rotation_order_multicolor_pins | ikili için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 076 | Mini Helikopter | 5 | gravity_rotation_order_multicolor_pins | kare kesimini pimin üst bölmesinde yap; alt bölmedeki sıra değişmez. | PASS |
| 077 | İtfaiye Aracı | 6 | gravity_rotation_order_multicolor_pins | kare kalıbını pime değmeden yerleştir; destekli sütunun düşüş sınırını izle. | PASS |
| 078 | Mini Vinç | 4 | gravity_rotation_order_multicolor_pins | Pimin ayırdığı bölmelerde köşe deseninin yönünü ayrı ayrı değerlendir. | PASS |
| 079 | Mini Tren | 5 | gravity_rotation_order_multicolor_pins | köşe parçasını alırken pimin üstündeki sonraki parçayı koru. | PASS |
| 080 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_pins | kare için iki konumu karşılaştır; pimden geçen bir düşüş bekleme. | PASS |
| 081 | Yelkenli | 3 | gravity_rotation_order_layers | Turuncu üst çifti kes; şeritte görünen mavi katman aynı yerde açılır ve ikinci parçayı verir. | PASS |
| 082 | Mini Helikopter | 4 | gravity_rotation_order_layers | Tek ve çift katmanları aynı köşe kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 083 | İtfaiye Aracı | 5 | gravity_rotation_order_layers | ikili desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 084 | Mini Vinç | 3 | gravity_rotation_order_layers | ikili parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 085 | Mini Tren | 4 | gravity_rotation_order_layers | köşe için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 086 | Oyuncak Uçak | 5 | gravity_rotation_order_layers | kare kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 087 | Yelkenli | 3 | gravity_rotation_order_layers | Tek ve çift katmanları aynı ikili kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 088 | Mini Helikopter | 4 | gravity_rotation_order_layers | köşe desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 089 | İtfaiye Aracı | 5 | gravity_rotation_order_layers | ikili parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 090 | Mini Vinç | 3 | gravity_rotation_order_layers | üçlü için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 091 | Mini Tren | 4 | gravity_rotation_order_layers | üçlü kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 092 | Oyuncak Uçak | 5 | gravity_rotation_order_layers | Tek ve çift katmanları aynı ikili kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 093 | Yelkenli | 3 | gravity_rotation_order_layers | köşe desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 094 | Mini Helikopter | 4 | gravity_rotation_order_layers | T parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 095 | İtfaiye Aracı | 5 | gravity_rotation_order_layers | kare için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 096 | Mini Vinç | 4 | gravity_rotation_order_multicolor_layers | ikili kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 097 | Mini Tren | 5 | gravity_rotation_order_multicolor_layers | Tek ve çift katmanları aynı üçlü kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 098 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_layers | köşe desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 099 | Yelkenli | 7 | gravity_rotation_order_multicolor_layers | ikili parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 100 | Mini Helikopter | 4 | gravity_rotation_order_multicolor_layers | köşe için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 101 | İtfaiye Aracı | 5 | gravity_rotation_order_multicolor_layers | köşe kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 102 | Mini Vinç | 6 | gravity_rotation_order_multicolor_layers | Tek ve çift katmanları aynı T kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 103 | Mini Tren | 7 | gravity_rotation_order_multicolor_layers | köşe desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 104 | Oyuncak Uçak | 4 | gravity_rotation_order_multicolor_layers | T parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 105 | Yelkenli | 5 | gravity_rotation_order_multicolor_layers | üçlü için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 106 | Mini Helikopter | 6 | gravity_rotation_order_multicolor_layers | T kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 107 | İtfaiye Aracı | 7 | gravity_rotation_order_multicolor_layers | Tek ve çift katmanları aynı ikili kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 108 | Mini Vinç | 4 | gravity_rotation_order_multicolor_layers | ikili desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 109 | Mini Tren | 5 | gravity_rotation_order_multicolor_layers | köşe parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 110 | Oyuncak Uçak | 6 | gravity_rotation_order_multicolor_layers | ikili için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 111 | Yelkenli | 7 | gravity_rotation_order_multicolor_layers | T kesiminden sonra açılacak alt rengi sonraki tarifle eşleştir. | PASS |
| 112 | Mini Helikopter | 4 | gravity_rotation_order_multicolor_layers | Tek ve çift katmanları aynı üçlü kesiminde kullan; kalan hücrelerin düşüşünü izle. | PASS |
| 113 | İtfaiye Aracı | 5 | gravity_rotation_order_multicolor_layers | ikili desenini üst renklerden kur; alttaki renkler gelecekteki parçayı belirler. | PASS |
| 114 | Mini Vinç | 6 | gravity_rotation_order_multicolor_layers | köşe parçasını çıkarırken diğer tarifin alt katmanlarını erken açma. | PASS |
| 115 | Mini Tren | 7 | gravity_rotation_order_multicolor_layers | üçlü için renk şeritlerini okuyarak iki kesim sonrasını planla. | PASS |
| 116 | Oyuncak Uçak | 7 | gravity_rotation_order_multicolor_pins_layers | kare kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 117 | Yelkenli | 5 | gravity_rotation_order_multicolor_pins_layers | üçlü için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 118 | Mini Helikopter | 6 | gravity_rotation_order_multicolor_pins_layers | köşe sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 119 | İtfaiye Aracı | 7 | gravity_rotation_order_multicolor_pins_layers | ikili sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 120 | Mini Vinç | 5 | gravity_rotation_order_multicolor_pins_layers | T kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 121 | Mini Tren | 6 | gravity_rotation_order_multicolor_pins_layers | kare kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 122 | Oyuncak Uçak | 7 | gravity_rotation_order_multicolor_pins_layers | ikili için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 123 | Yelkenli | 5 | gravity_rotation_order_multicolor_pins_layers | T sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 124 | Mini Helikopter | 6 | gravity_rotation_order_multicolor_pins_layers | üçlü sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 125 | İtfaiye Aracı | 7 | gravity_rotation_order_multicolor_pins_layers | köşe kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 126 | Mini Vinç | 5 | gravity_rotation_order_multicolor_pins_layers | T kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 127 | Mini Tren | 6 | gravity_rotation_order_multicolor_pins_layers | ikili için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 128 | Oyuncak Uçak | 7 | gravity_rotation_order_multicolor_pins_layers | kare sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 129 | Yelkenli | 5 | gravity_rotation_order_multicolor_pins_layers | üçlü sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 130 | Mini Helikopter | 6 | gravity_rotation_order_multicolor_pins_layers | köşe kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 131 | İtfaiye Aracı | 7 | gravity_rotation_order_multicolor_pins_layers | kare kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 132 | Mini Vinç | 5 | gravity_rotation_order_multicolor_pins_layers | T için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 133 | Mini Tren | 6 | gravity_rotation_order_multicolor_pins_layers | köşe sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 134 | Oyuncak Uçak | 7 | gravity_rotation_order_multicolor_pins_layers | kare sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 135 | Yelkenli | 5 | gravity_rotation_order_multicolor_pins_layers | üçlü kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 136 | Mini Helikopter | 6 | gravity_rotation_order_multicolor_pins_layers | üçlü kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 137 | İtfaiye Aracı | 7 | gravity_rotation_order_multicolor_pins_layers | ikili için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 138 | Mini Vinç | 5 | gravity_rotation_order_multicolor_pins_layers | T sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 139 | Mini Tren | 6 | gravity_rotation_order_multicolor_pins_layers | üçlü sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 140 | Oyuncak Uçak | 7 | gravity_rotation_order_multicolor_pins_layers | ikili kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 141 | Yelkenli | 6 | gravity_rotation_order_multicolor_pins_layers | köşe kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 142 | Mini Helikopter | 7 | gravity_rotation_order_multicolor_pins_layers | köşe için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 143 | İtfaiye Aracı | 8 | gravity_rotation_order_multicolor_pins_layers | kare sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 144 | Mini Vinç | 6 | gravity_rotation_order_multicolor_pins_layers | köşe sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 145 | Mini Tren | 7 | gravity_rotation_order_multicolor_pins_layers | köşe kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |
| 146 | Oyuncak Uçak | 8 | gravity_rotation_order_multicolor_pins_layers | ikili kesiminin açtığı alt renkleri pimin aynı bölmesinde yeniden birleştir. | PASS |
| 147 | Yelkenli | 6 | gravity_rotation_order_multicolor_pins_layers | T için hem pimi hem iki katmanlı desteği hesaba kat. | PASS |
| 148 | Mini Helikopter | 7 | gravity_rotation_order_multicolor_pins_layers | kare sonrası ortaya çıkan renkler yalnız kendi pim bölmelerinde düşer. | PASS |
| 149 | İtfaiye Aracı | 8 | gravity_rotation_order_multicolor_pins_layers | köşe sırasını değiştirmenin sonraki renkli kalıbı nasıl bozabileceğini değerlendir. | PASS |
| 150 | Mini Vinç | 6 | gravity_rotation_order_multicolor_pins_layers | üçlü kalıbının yönünü, açığa çıkan renkleri ve sabit desteği birlikte planla. | PASS |

## Yeni 151–200 bölümlerinin amaçları

| Bölüm | Başlık | Parça | Hedef | Somut amaç |
|---:|---|---:|---|---|
| 151.0 | Katman sırası 1 | 5 | focused | 3. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 152.0 | Katman sırası 2 | 6 | combined_choices | 3. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 153.0 | Katman sırası 3 | 6 | focused | 3. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 154.0 | Katman sırası 4 | 7 | combined_choices | 3. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 155.0 | Katman sırası 5 | 5 | focused | 2. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 156.0 | Katman sırası 6 | 8 | combined_choices | 1. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 157.0 | Katman sırası 7 | 6 | focused | 4. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 158.0 | Katman sırası 8 | 6 | combined_choices | 4. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 159.0 | Katman sırası 9 | 5 | focused | 5. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 160.0 | Katman sırası 10 | 7 | combined_choices | 4. sütundaki üst katman açılınca kalan şeklin düşüşünü planla. |
| 161.0 | Pim bölmeleri 1 | 6 | focused | 6. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 162.0 | Pim bölmeleri 2 | 8 | combined_choices | 2. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 163.0 | Pim bölmeleri 3 | 5 | focused | 2. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 164.0 | Pim bölmeleri 4 | 6 | combined_choices | 4. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 165.0 | Pim bölmeleri 5 | 6 | focused | 3. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 166.0 | Pim bölmeleri 6 | 7 | combined_choices | 5. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 167.0 | Pim bölmeleri 7 | 5 | focused | 2. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 168.0 | Pim bölmeleri 8 | 8 | combined_choices | 3. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 169.0 | Pim bölmeleri 9 | 6 | focused | 3. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 170.0 | Pim bölmeleri 10 | 6 | combined_choices | 1. sütundaki pim üst bölmeyi tutar; alt bölmenin kesimini ayrı planla. |
| 171.0 | Dönen desen 1 | 5 | focused | Dönen renk desenini 6. sütunda açılan alt katmanla birlikte planla. |
| 172.0 | Dönen desen 2 | 7 | combined_choices | Dönen renk desenini 3. sütunda açılan alt katmanla birlikte planla. |
| 173.0 | Dönen desen 3 | 6 | focused | Dönen renk desenini 1. sütunda açılan alt katmanla birlikte planla. |
| 174.0 | Dönen desen 4 | 8 | combined_choices | Dönen renk desenini 3. sütunda açılan alt katmanla birlikte planla. |
| 175.0 | Dönen desen 5 | 5 | focused | Dönen renk desenini 2. sütunda açılan alt katmanla birlikte planla. |
| 176.0 | Dönen desen 6 | 6 | combined_choices | Dönen renk desenini 6. sütunda açılan alt katmanla birlikte planla. |
| 177.0 | Dönen desen 7 | 6 | focused | Dönen renk desenini 3. sütunda açılan alt katmanla birlikte planla. |
| 178.0 | Dönen desen 8 | 7 | combined_choices | Dönen renk desenini 1. sütunda açılan alt katmanla birlikte planla. |
| 179.0 | Dönen desen 9 | 5 | focused | Dönen renk desenini 3. sütunda açılan alt katmanla birlikte planla. |
| 180.0 | Dönen desen 10 | 8 | combined_choices | Dönen renk desenini 5. sütunda açılan alt katmanla birlikte planla. |
| 181.0 | Konum seçimi 1 | 6 | focused | 4 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 182.0 | Konum seçimi 2 | 6 | combined_choices | 5 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 183.0 | Konum seçimi 3 | 5 | focused | 3 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 184.0 | Konum seçimi 4 | 7 | combined_choices | 7 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 185.0 | Konum seçimi 5 | 6 | focused | 3 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 186.0 | Konum seçimi 6 | 8 | combined_choices | 6 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 187.0 | Konum seçimi 7 | 5 | focused | 4 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 188.0 | Konum seçimi 8 | 6 | combined_choices | 4 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 189.0 | Konum seçimi 9 | 6 | focused | 4 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 190.0 | Konum seçimi 10 | 7 | combined_choices | 4 yasal başlangıç konumunu karşılaştır; kesimden sonraki katman hizasını izle. |
| 191.0 | Birleşik sipariş 1 | 5 | focused | 4. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 192.0 | Birleşik sipariş 2 | 8 | combined_choices | 4. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 193.0 | Birleşik sipariş 3 | 6 | focused | 1. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 194.0 | Birleşik sipariş 4 | 6 | combined_choices | 3. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 195.0 | Birleşik sipariş 5 | 5 | focused | 1. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 196.0 | Birleşik sipariş 6 | 7 | combined_choices | 3. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 197.0 | Birleşik sipariş 7 | 6 | focused | 4. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 198.0 | Birleşik sipariş 8 | 8 | combined_choices | 5. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 199.0 | Birleşik sipariş 9 | 5 | focused | 6. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |
| 200.0 | Usta Üretim Siparişi | 8 | combined_choices | 4. sütundaki destek, açılan katman ve dönen üç tarifi birlikte sırala. |

## Örnek sıkışma ve kurtarma yolları

Koordinatlar sıfır tabanlıdır; 0/1/2/3 dönüşü 0°/90°/180°/270° saat yönüdür. Her hamleden sonra katman çıkarma ve bölmeli yerçekimi tamamlanır.

### Bölüm 008 — Oyuncak Araba

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l08_r2` | (3,5) | 0° |
| 2 | `l08_r3` | (4,3) | 0° |
| 3 | `l08_r1` | (1,5) | 0° |
| 4 | `l08_r1` | (4,5) | 0° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l08_r1` | (1,5) | 0° |
| 2 | `l08_r1` | (3,4) | 0° |
| 3 | `l08_r2` | (3,5) | 0° |

B yolundan 3 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 016 — Mini Robot

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l16_r2` | (4,4) | 180° |
| 2 | `l16_r3` | (3,4) | 90° |
| 3 | `l16_r2` | (4,3) | 270° |
| 4 | `l16_r1` | (4,4) | 90° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l16_r2` | (4,3) | 0° |
| 2 | `l16_r3` | (3,4) | 90° |

B yolundan 2 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 026 — Oyuncak Araba

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l26_r1` | (1,4) | 180° |
| 2 | `l26_r1` | (3,3) | 270° |
| 3 | `l26_r2` | (3,5) | 0° |
| 4 | `l26_r3` | (3,4) | 270° |
| 5 | `l26_r3` | (3,5) | 180° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l26_r3` | (4,5) | 0° |
| 2 | `l26_r1` | (1,4) | 180° |
| 3 | `l26_r3` | (3,2) | 270° |

B yolundan 3 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 061 — Mini Tren

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l061_r2` | (0,4) | 0° |
| 2 | `l061_r3` | (0,3) | 270° |
| 3 | `l061_r3` | (2,3) | 90° |
| 4 | `l061_r1` | (4,2) | 0° |
| 5 | `l061_r2` | (4,4) | 0° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l061_r3` | (2,3) | 90° |
| 2 | `l061_r2` | (4,4) | 0° |
| 3 | `l061_r2` | (0,4) | 0° |
| 4 | `l061_r3` | (0,3) | 90° |

B yolundan 4 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 096 — Mini Vinç

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l096_r1` | (1,4) | 270° |
| 2 | `l096_r3` | (1,4) | 0° |
| 3 | `l096_r2` | (0,4) | 180° |
| 4 | `l096_r1` | (4,5) | 0° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l096_r1` | (4,5) | 0° |
| 2 | `l096_r1` | (1,5) | 0° |
| 3 | `l096_r3` | (0,4) | 270° |

B yolundan 3 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 116 — Oyuncak Uçak

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l116_r1` | (2,0) | 270° |
| 2 | `l116_r3` | (3,3) | 0° |
| 3 | `l116_r1` | (4,4) | 0° |
| 4 | `l116_r3` | (3,3) | 90° |
| 5 | `l116_r2` | (3,0) | 270° |
| 6 | `l116_r2` | (3,4) | 90° |
| 7 | `l116_r3` | (0,4) | 180° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l116_r3` | (3,3) | 0° |
| 2 | `l116_r3` | (0,4) | 180° |
| 3 | `l116_r1` | (2,0) | 270° |
| 4 | `l116_r2` | (3,0) | 270° |
| 5 | `l116_r1` | (4,4) | 0° |
| 6 | `l116_r2` | (3,5) | 180° |

B yolundan 6 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.

### Bölüm 150 — Mini Vinç

**A: tamamlayan yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l150_r3` | (2,0) | 270° |
| 2 | `l150_r2` | (3,4) | 180° |
| 3 | `l150_r3` | (0,1) | 270° |
| 4 | `l150_r2` | (0,2) | 270° |
| 5 | `l150_r1` | (0,3) | 90° |
| 6 | `l150_r1` | (0,4) | 0° |

**B: yasal seçimlerden sıkışmaya giden yol**

| Adım | Tarif | Konum | Dönüş |
|---:|---|---|---:|
| 1 | `l150_r2` | (3,4) | 180° |
| 2 | `l150_r3` | (2,0) | 270° |
| 3 | `l150_r3` | (0,3) | 90° |
| 4 | `l150_r1` | (0,4) | 0° |

B yolundan 4 kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı.
