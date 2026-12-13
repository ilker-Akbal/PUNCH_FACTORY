"""Refresh the technical level table after content validation; not a delivery report."""
import json
from pathlib import Path

root=Path(__file__).resolve().parents[1]
levels=json.loads((root/'data/levels.json').read_text(encoding='utf-8'))
report=json.loads((root/'build/test-results/content.json').read_text(encoding='utf-8'))
if report['result']!='PASS':
    raise SystemExit('Refusing to mark level notes verified while content validation fails.')
products={'robot':'Mini Robot','car':'Oyuncak Araba','rocket':'Mini Roket','train':'Mini Tren',
          'plane':'Oyuncak Uçak','sailboat':'Yelkenli','helicopter':'Mini Helikopter','firetruck':'İtfaiye Aracı','crane':'Mini Vinç'}
intro=r'''# PUNCH FACTORY — Bölüm tasarımı ve içerik biçimi

İçerik: **0.2.0 / 150 bölüm / 9 ürün**. Güncel teslim özeti yalnız `GELISTIRME_RAPORU.md` dosyasıdır. Bu belge içerik tasarımı ve araç kullanımı için teknik başvuru kaynağıdır.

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

Bölüm 46 kısa bir L + iki ikili siparişidir. `(3,4)` pimi L kalıbının boş köşesine denk gelir: pim kesilmez, L kesimi geçerlidir ve pimin üstündeki mavi çift düşmez. Bölüm 81 iki `[turuncu,mavi]` hücreyle üst katman kesildiğinde alt rengin aynı yerde açılmasını öğretir; bağımsız L parçası üçüncü kesimdir.

Zorluk, dolu hücre veya çözücü düğüm sayısı olarak adlandırılmamıştır. Konum/sıra, destek sınırı ve açığa çıkacak renk kararları hedeflenir. İnsan oyun hissi ve zorluk değerlendirmesi bütün geliştirme fazlarının sonundaki toplu değerlendirmeye ertelenmiştir.

## Veri biçimi

- `board`: 6×6. Yeni hücre `[]`, `[üst]` veya `[üst, alt]`; renkler 1–4. Eski 0–4 tamsayı hücreler aynı davranışla normalize edilir.
- `pins`: sabit `[x,y]` koordinatları; malzeme rengi değildir ve malzemeyle çakışamaz. Her pin sütunu ayrı düşüş bölmelerine ayırır.
- `recipes`: benzersiz `id`, bağlı `cells:[x,y,renk]`, `quantity`, izinli `rotations:0..3`, ürünün benzersiz `slots` kimlikleri. Bölüm başına en fazla üç tarif.
- `solution`: `{recipe,x,y,rotation}` adımları; konum dönmüş kalıbın normalize sol üst köşesidir. Bütün ara durumlar gerçek `FactoryRules` ile oynatılır.
- `trap_path`, `recovery_undo_count`: geçerli kesimlerle sıkışma ve başlangıca ücretsiz geri alma kanıtı; oyuncuya uygulanacak ipucu kuyruğu değildir.
- `title_tr/en`, `objective_tr/en`, `mechanic` ve yeni içerikte `mechanics`: kısa amaç ve öğretim bağlamı. `design_metrics` yalnız teknik ölçümlerdir.

Yeni altı ürün sekizer adlandırılmış yuva taşır. 12 piksellik ürün hücreleri, 280×140 ürün alanında bütün döndürülmüş kalıplarla çakışmadan yerleşir. Oyundaki ayrı silüetler tren, uçak, yelkenli, helikopter, itfaiye ve vinçtir. Koleksiyon ekranı bu faza dahil değildir.

## Tekrarlanabilir içerik araçları

Proje kökünde PowerShell:

```powershell
$godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --path . --script res://tools/content_tool.gd -- validate
& $godot --headless --path . --script res://tools/content_tool.gd -- list --level 46
& $godot --headless --path . --script res://tools/content_tool.gd -- replay --level 116 --steps 1 --output res://build/current-state.json
& $godot --headless --path . --script res://tools/content_tool.gd -- solve --level 116 --state res://build/current-state.json --nodes 50000 --time-ms 1500
# Bütün 120 yeni bölümü deterministik olarak tekrar oluşturur:
& $godot --headless --path . --script res://tools/author_levels.gd -- --write
```

`solve --state` ham oyun durumu, replay çıktısı veya checksum içeren SaveStore zarfını okur. Yanlış durumu/geçmişi reddeder; sessizce yeniden başlatmaz. `SOLVED` yolu tekrar doğrulanır; `UNSOLVABLE` ve bütçe dolduğunda `UNKNOWN` ayrıdır. Çıkış kodları sırasıyla 0, 0, 2; hatalı veri 1. Açık `--output` dışında araçlar salt okunur.

Hazırlama aracı sabit tohumlu ters yerleştirme ile aday üretir: pim bölmesine yeni hücre ekler veya tek katmanın üstüne ikinci katman koyar. İleri oyun kurallarının ikinci kopyasını içermez. Her aday üretim kurallarıyla doğrulanır; veri yazımı bütün 150 bölüm hazır olduğunda yapılır. Çalışan oyunda rastgele malzeme üretimi yoktur.

## İçerik denetimi

Gerçek `tools/validate_content.gd` sonucu: **150/150 tam çözüm, 143 sıkışma/geri alma yolu, 9 ürün; eski 30 nesne korunuyor.** Kanıt `build/test-results/content.json`. Renklerin kanonik yeniden adlandırılmasıyla bile 150 farklı başlangıç düzeni vardır. Her pimli bölümde en az bir pim gerçekten malzemeyi taşır. 96 ve sonrasındaki katmanlı bölümlerde tek ve çift katmanı aynı kesimde kullanan adım üretim kurallarından yeniden bulunur.

Doğrulayıcı boyut, renk/katman derinliği, malzeme-pim çakışması, tekrar kimlik, tarif ailesi/bağlılığı/miktarı/yönü, yuva eşleşmesi/taşma/çakışma, tam çözüm, yerçekiminde oturmuş başlangıç ve birebir/basit renk kopyalarını denetler. Hatalı örneklerin gerçekten reddedildiği ayrıca kontrol edilir. Bunlar insan değerlendirmesi değildir.

## 150 bölümün amaçları

| No | Ürün | Kesim | Mekanik | Tasarım amacı | Çözüm |
|---|---|---:|---|---|---|
'''
lines=[intro.rstrip()]
for level in levels:
    lines.append(f"| {int(level['id']):03d} | {products[level['product']]} | {len(level['solution'])} | {level['mechanic']} | {level['objective_tr'].replace('|','/')} | PASS |")
lines += ['', '## Örnek sıkışma ve kurtarma yolları', '',
          'Koordinatlar sıfır tabanlıdır; 0/1/2/3 dönüşü 0°/90°/180°/270° saat yönüdür. Her hamleden sonra katman çıkarma ve bölmeli yerçekimi tamamlanır.']
for number in [8,16,26,61,96,116,150]:
    level=levels[number-1]
    lines += ['',f"### Bölüm {number:03d} — {products[level['product']]}"]
    for field,label in [('solution','A: tamamlayan yol'),('trap_path','B: yasal seçimlerden sıkışmaya giden yol')]:
        lines += ['',f'**{label}**','', '| Adım | Tarif | Konum | Dönüş |','|---:|---|---|---:|']
        for index,move in enumerate(level[field],1):
            lines.append(f"| {index} | `{move['recipe']}` | ({int(move['x'])},{int(move['y'])}) | {int(move['rotation'])*90}° |")
    lines += ['',f"B yolundan {int(level['recovery_undo_count'])} kez geri alma tam başlangıç durumunu getirir; A yeniden oynatılıp ürün tamamlanır. Her iki yol ve kurtarma aynı kurallarla doğrulandı."]
(root/'docs/LEVEL_DESIGN.md').write_text('\n'.join(lines)+'\n',encoding='utf-8')
print('Updated technical notes for150 validated levels; no delivery report created.')
