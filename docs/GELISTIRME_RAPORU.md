# PUNCH FACTORY 5.2 · iOS 1.0.0 · Build 8 · 24 Aralık 2026

**Build 8 TestFlight’ta mevcut iç gruba açıldı.** [Apple doğrulamasında](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51477452314) tek yükleme `COMPLETE`, derleme `VALID`, erişim `IN_BETA_TESTING` ve bekleyen aktarım sayısı sıfır çıktı. Türkçe ve İngilizce test notları okundu. Build 7 aynı grupta kaldı.

## Reklam ödülü

Build 7’de Apple veya Google hesabıyla izlenen reklamın ödülü misafir kaydına gidiyordu. Oyuncu başarı mesajını görüyor, bağlı hesabındaki tutar değişmiyordu. Misafirde bildirilen eksik tutar otomatik denemede tekrarlanmadı.

[Build 8](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/6fa28ddf86acadf2e4a82e94ecf6a0b218a69127) ödülü videoyu başlatan etkin profile bir kez yazar. Yeni toplamı, kaydı ve yedeği doğrulayınca kazanılan miktarı ve toplamı gösterir. TestFlight ödülleri cihazda profile özel kalır. Eski misafir ödülleri bağlı hesaba taşınmadı. Üretimde sunucu doğrulaması korunuyor.

## Kısa doğrulama ve teslim

[Ödül testleri](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51471994993) macOS’ta Godot 4.7.2 ile kuyruk dahil 5 dakika 20 saniyede bitti. 78 ödül, 1.381 reklam politikası ve 1.669 Sandbox kontrolü geçti. Yapay bildirimlerle misafirde 0 → 300 Jeton ve 8 → 9 Elmas, Apple ve Google profillerinde 500 → 800 ve 18 → 19 görüldü. Yeniden açılış, çift bildirim ve profil ayrımı da geçti.

İmzalı teslim #52’de arm64, arşiv ve IPA’nın PCK özetleri eşleşti. Apple yüklemeyi aldıktan sonra durum sorgusundaki bağlantı hatası çalışmayı başarısız gösterdi. Aynı dosya tekrar gönderilmedi. Yalnız mevcut yüklemeyi ve iç test notlarını doğrulayan işlem 17 saniye sürdü. İlk otomatik kontrole ait kabuk koşulları düzeltildi ve [hızlı kontrol #53](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51472709612) simülatör derlemesiyle geçti. Uzun cihaz ve dil matrisi tekrarlanmadı.

## Kapsam ve eksik yayın bilgileri

Faz 1–6 kesim, montaj, şehir, modlar, sunum ve 300 bölüm korundu. Faz 7’de satın alma ve Reklamları Kaldır davranışı değişmedi. Paket TestFlight → PUNCH FACTORY → 1.0.0 (8) içinde. Fiziksel iPhone’da Mağaza → Reklamla kazan üzerinden toplamı izleme sonrasında ve yeniden açılışta kontrol edin. Sunucu değişikliği, canlı reklam, dış test, App Review ve yayın yapılmadı.
