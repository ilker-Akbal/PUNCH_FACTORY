# PUNCH FACTORY 5.2 · iOS 1.0.0 · Build 8 · 24 Aralık 2026

**Apple inceleme durumu `Waiting for Review`.** 24 Aralık saat 20.18’de (Türkiye) [Build 8](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/6fa28ddf86acadf2e4a82e94ecf6a0b218a69127), üç Jeton paketi, üç Elmas paketi ve tek seferlik Reklamları Kaldır aynı başvuruda gönderildi. App Store Connect’te sekiz öğenin durumu, yedi ürünün fiyatlı inceleme görselleri ve manuel yayın seçimi doğrulandı. Uygulama ücretsiz, kapsam 147 bölge. Oyun herkese açılmadı.

## Oyun ve teslim

Faz 1–2 kesim ve montaj, Faz 3 Oyuncak Şehri, Faz 4 modlar, Faz 5 sunum ve Faz 6’nın 300 bölümü korundu. Faz 7’de Build 8, ödülü reklamı başlatan profile bir kez yazar. Kullanıcı iPhone’da satın alma, geri yükleme, oturum kalıcılığı, hesap silme ve Reklamları Kaldır sonrasında isteğe bağlı ödül kazanma işlemlerinin çalıştığını bildirdi.

Paket TestFlight → PUNCH FACTORY → 1.0.0 (8) içindedir. [Önceki imzalı teslimde](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51471994993) arşiv ve IPA oyun içerikleri eşleşti. Yükleme sonrası durum sorgusu kesilince [ayrı kontrol](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/51477452314) mevcut yüklemeyi doğruladı. Bu aşamada yeni derleme, yükleme veya cihaz testi yapılmadı.

## Reklam ve gizlilik

AdMob’un imzalı kurulum isteği örnek birim kimliği kullanıyordu. İlk deneme HTTP 400 verdi. [Worker](../server/worker/index.mjs) artık doğrulanmış örnek kimliğini, test işaretini, zamanı ve ödül eşleşmesini kontrol ediyor. Bu istek bakiyeyi değiştirmiyor. Oyuncu işlemlerinde bilet, imza ve tek teslim denetimleri korunuyor.

[Sunucu testleri](../server/worker/integration.test.mjs) önce 24/24, yeni testle hem kaynakta hem dağıtım kodunda 25/25 geçti. Yalnız üretim Worker’ı güncellendi. AdMob’da iOS ve Android için 300 Jeton, 1 Elmas, 1 İpucu, 1 Geri Alma ve günlük 50 Jeton bağlantıları doğrulanıp kaydedildi (10/10). Avrupa ve ABD izin mesajları yayında.

Gizlilik etiketi yayımlandı. Cihaz kimliği ve performans verisi kullanıcıyla ilişkili bildirildi. Türkçe ve İngilizce 10 site sayfası açıldı. `app-ads.txt` yayıncı kaydı eşleşti.

## Eksik yayın bilgileri

Apple kararı bekleniyor. Canlı reklamlar kapalı. Google reklam SDK’sı cihaz kimliği için izleme bildiriyor. Build 8 ATT izni istemiyor. Üretim trafiği ve gerçek ödül teslimi ölçülmedi. İzleme gerektiren yapılandırmalar kapalı tutulmalı. Manuel yayından önce reklam uygunluğu ile Reklamları Kaldır satış kapsamı karşılaştırılmalı. AdMob mağaza eşleştirmesi herkese açık kayıt gerektiriyor.
