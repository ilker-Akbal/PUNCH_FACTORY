# PUNCH FACTORY · iOS 1.0.0 · 14 Aralık 2026

**İki kusur düzeltildi. TestFlight’a yükleme yapılmadı.** [Herkese açık depodaki](https://github.com/ilker-Akbal/PUNCH_FACTORY) [c62b2e905abdf53bec82cb088517bbbe9b6e474d](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/c62b2e905abdf53bec82cb088517bbbe9b6e474d) kodu otomatik doğrulamayı geçti. Aynı kodla başlatılan tek yeni teslim çalışmasında iPhone simülatörünün açılışı zaman aşımına uğradı.

## Düzeltmeler ve testler

- **Kesim sesi.** Önceki kod yalnızca karenin ulaştığı aşamayı seslendiriyordu. Erken tamamlama da yalnızca son sesi çalıyordu. Artık `_process` ve `finish_presentation(true)` geçilen `press → separate → fall → assembly` olaylarını sırayla birer kez tetikliyor. İptal ve ekran kapanışı bekleyen sesleri siliyor. 100/160/390/650 ms eşikleri, 650 ms kilit, Rush saati, kayıt ve ekonomi korundu.
- **Intel macOS.** Uyumlu hazır paket bulunamadığından `cryptography==51.0.1` artık Godot ve Xcode derlemelerinden önce kaynaktan derleniyor. Clang, Rust ve Homebrew OpenSSL denetlendi. Teslim için ayrılan Python 3.12.10 x86_64 ortamında statik OpenSSL 3.6.3, `pip check` ve altı sentetik test doğrulandı. Parolalı RSA-2048 P12 ile anahtar eşleşmesi ve P-256 ile ES256 imza doğrulaması geçti.
- **Yerel doğrulama.** 200 bölüm, 19 Rush, 49 Elmas ve 32 yardımcı arayüzü kontrolü geçti. Geciken ilk kare, aşama atlama, erken tamamlama, tekrar, iptal ve görüntü seçenekleri dahil 324 ses kontrolü geçti.

## Aynı kodla iki ayrı sonuç

[Otomatik doğrulama 49163360180](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49163360180) başarılı. Xcode 26.6 ve iOS 26.5 ile iPhone 17 Pro Max ve iPad Pro 13″ M5 simülatörlerinde TR/EN akışlarının dördü de gerçek `press` kontrolünü geçti. Test artık ipucunu tahta çizilince istiyor. Yalnızca süre dolup tahta ve bakiye değişmezse bir ek istek yapabiliyor. Dört akışta da ilk istekte çözüm teslim edildi, bakiye 9’dan 7’ye indi ve yeniden açılışta korundu.

[Tek TestFlight denemesi 49169915994](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49169915994) sırasında kaynak derlemesi, sentetik testler, ses kontrolleri ve imzasız arm64 derlemesi geçti. Oyun açılmadan `xcrun simctl bootstatus` 360 saniyede zaman aşımına uğradı. Keychain aktarımı, imzalı arşiv, IPA dışa aktarımı ve yükleme atlandı. Altı Secret ve yerel imzalama dosyaları değiştirilmedi.

**Apple 6846812876 · 1.0.0 · `com.ilkerakbal.punchfactory` · 4WNJT722WH** için build numarası seçilmedi. Bu denemeye ait Apple işleme sonucu veya TestFlight kaydı yok. Yeniden yükleme, App Review başvurusu ve yayın yapılmadı.

## Paketler ve kapsam

`build/ios/ci/49163360180/ios-8-1/` altında `simulator/PunchFactory-simulator.zip`, `device/PunchFactory-unsigned-arm64.zip` ve `evidence/simulator/` içinde 40 ekran görüntüsü doğrulandı. Teslim günlüğü `build/ios/ci/49169915994.log` dosyasında.

Faz 1–4 oyun, fabrika, kayıt ve modlar tamamlandı. Faz 5’te ses olayları doğrulandı, fiziksel cihaz performansı ve işitsel kalite açık. Faz 6’da 200 çözüm geçti. Faz 7’de gerçek mağaza sandbox testi bekliyor.

## Eksik yayın bilgileri

Destek ve gizlilik adresleri, hedef yaş, fiyat ve canlı reklam kimlikleri doğrulanmadı. Sonraki adım simülatör açılışındaki gecikmeyi incelemek ve yeni bir teslim denemesinden önce açılışı doğrulamak.
