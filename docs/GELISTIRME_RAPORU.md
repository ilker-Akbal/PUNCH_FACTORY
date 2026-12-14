# PUNCH FACTORY · iOS 1.0.0 · 15 Aralık 2026

**[Otomatik doğrulama](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49381267411) geçti. [Tek TestFlight denemesi](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49393531806) arşivin imza sertifikası çıkarılırken durdu.** IPA üretilmedi ve Apple’a yükleme yapılmadı.

İki çalışma da [bd426c3b8730bb50a8d4c27dbca3a984c5491c29](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/bd426c3b8730bb50a8d4c27dbca3a984c5491c29) kodunu kullandı. Depo herkese açık kaldı. Oyun, ekonomi, sertifikalar ve altı Secret değiştirilmedi.

## Simülatör doğrulaması

[Önceki çalışmada](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49371326129) iki açılış tamamlanmış, ardından durum sorgusu 45 saniyeyi aşmıştı. Yalnızca açılış sonrası CoreSimulator sorgusunun sınırı 150 saniyeye yükseltildi. Ön kontrol ve hata tanısı 45, `bootstatus` 720, `listapps` 90 saniye kaldı. Zaman aşımı hâlâ başarısızlık sayılıyor. Çalışma başına tek kurtarma hakkı korundu.

İki çalışmada da her iki cihaz ilk denemede hazır oldu. Aşağıdaki yaklaşık sorgu süreleri, günlükteki aşama zamanları arasından ölçülen `bootstatus` süresi çıkarılarak hesaplandı.

| Çalışma | iPhone 17 Pro Max | iPad Pro 13″ M5 | TR/EN |
|---|---:|---:|---:|
| Otomatik | 83 sn | 91 sn | 4/4 |
| Teslim | 48 sn | 85 sn | 4/4 |

Yerelde 8 kurtarma testi ve 6 ek süre kontrolü geçti. İki Mac çalışmasında da sentetik Keychain, 12 teslim testi, 324 ses kontrolü ve imzasız arm64 derlemesi geçti. Çalışma başına 40 PNG’nin SHA-256 değeri doğrulandı. İki pakette 89 ortak kaynak eşleşti.

## Gerçek imzalama ve Apple durumu

Betik Apple’daki **6846812876** kaydını doğruladı ve **1.0.0 için build 1** seçti. Gerçek P12 içe aktarımı, Apple Distribution kimliği, profil kurulumu ve temizlik dahil 13 Keychain adımı geçti.

arm64 arşivi oluşturuldu. `codesign --verify --deep --strict` ve imzalı yetkilerdeki `4WNJT722WH` takımı ile `com.ilkerakbal.punchfactory` denetimleri geçti. Ardından `codesign --extract-certificates` komutu `Extract signing certificate failed (exit 1)` hatası verdi. Güvenli günlük kesin nedeni göstermiyor. İmza sertifikasının parmak izi ve arşive gömülü profilin son kontrolü tamamlanamadı.

**Durum `NOT_UPLOADED`.** Apple işleme sonucu, `VALID` onayı veya TestFlight iç erişimi oluşmadı. Yeniden deneme, App Review başvurusu ve yayın yapılmadı.

## Paketler ve kalan işler

`build/ios/ci/49381267411/ios-18-1/` ve `build/ios/ci/49393531806/ios-19-1/` altında `simulator/PunchFactory-simulator.zip`, `device/PunchFactory-unsigned-arm64.zip` ve `evidence/simulator/` bulunuyor. İkinci klasörde `evidence/archive.json` ve `evidence/testflight.json` imzalama sonucunu kaydediyor.

Faz 1–4 oyun, fabrika, kayıt ve modlar tamamlandı. Faz 5 fiziksel performans ve işitsel değerlendirme açık. Faz 6’daki 200 bölüm korundu. Faz 7’de mağaza sandbox testi bekliyor. Sonraki teknik adım sertifika çıkarma hatasını incelemek.

## Eksik yayın bilgileri

Destek ve gizlilik adresleri, yaş, fiyat ve canlı reklam kimlikleri doğrulanmadı.
