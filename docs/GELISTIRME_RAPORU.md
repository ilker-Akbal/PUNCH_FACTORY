# PUNCH FACTORY · iOS 1.0.0 · 14 Aralık 2026

**Sentetik Keychain testi geçti. Otomatik doğrulama iPhone hazır olma kontrolünde durdu.** [Herkese açık depodaki 1824dc41aff566707e9c6a56373ff5c70fb93074](https://github.com/ilker-Akbal/PUNCH_FACTORY/commit/1824dc41aff566707e9c6a56373ff5c70fb93074) imzalama ve CI değişikliklerini içeriyor. Oyun ve simülatör kodu korunuyor.

## Keychain teşhisi ve düzeltme

[Önceki teslim](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49353712994) yalnızca genel bir Keychain hatası kaydetmişti. Eski alt komut kesin olarak belirlenemiyor. [Kontrollü macOS deneyinde](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49366109768) yerel P12 ile aynı PBES2/AES-256 ve SHA-256 MAC biçimi `security import` aşamasında `exit 1` verdi. Aynı sentetik anahtar, sertifika ve parolayla dört biçimden yalnızca 3DES ve SHA-1 MAC birleşimi geçti.

Betik doğrulanmış anahtar ve sertifikayı yalnızca geçici aktarım için yeniden paketliyor. Bu kopya rastgele, tek kullanımlık bir parolayla şifreleniyor ve içe aktarma sonrasında siliniyor. Her aşamada yalnızca adı, sonucu, çıkış kodu ve sınıflandırılmış hata kaydediliyor. Temizlik hataları asıl hatayı gizlemiyor. Yerel dosyalar, altı Secret ve Apple güven ayarları değiştirilmedi.

[macOS 15 Intel ön testi](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49367050504) başarılı. RSA-2048 kimliğinin içe aktarımı, erişim izinleri, arama listesinin geri yüklenmesi ve temizlik doğrulandı. Yanlış parola, bozuk P12 ve eksik kimlik reddedildi. 12 teslim testinde eşzamanlı temizlik hataları da sınandı.

Yerelde P12, sertifika, takım `4WNJT722WH`, profil ve `com.ilkerakbal.punchfactory` eşleşti. Profilin CMS imzası [Apple köküyle](https://www.apple.com/certificateauthority/) doğrulandı. Dağıtım zincirindeki imzalar ve tarihler geçerli. Genel OpenSSL doğrulayıcısı Apple’a özgü kritik uzantıları tanımadı. macOS dağıtım güven denetimi bekliyor.

## Teslim durumu

[Otomatik doğrulamada](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49371326129) Keychain, 8 kurtarma testi, 324 ses kontrolü ve simülatör derlemesi geçti. İki denemede de `bootstatus` tamamlandı. Sonraki `simctl list` 45 saniyeyi aştı. Tanı sorguları iki cihazı da `Booted` gösterdi. Oyun açılmadı ve cihazlar temizlendi. TR/EN ile arm64 adımları tamamlanmadı.

**Apple 6846812876** için yeni TestFlight çalışması başlatılmadı. Önceki build 1 seçimi kullanılmadı. Yeni numara, gerçek imza, IPA, yükleme, Apple işleme sonucu ve iç erişim durumu yok. App Review veya yayın yapılmadı.

`build/ios/ci/49371326129/ios-17-1/` altında `simulator/PunchFactory-simulator.zip` ve `evidence/` bulunuyor. [Önceki başarılı doğrulamanın](https://github.com/ilker-Akbal/PUNCH_FACTORY/actions/runs/49345360866) arm64 paketi ve 40 görüntüsü `build/ios/ci/49345360866/ios-11-1/` altında korundu.

Faz 1–4 oyun, fabrika, kayıt ve modlar tamamlandı. Faz 5 fiziksel performans ve işitsel değerlendirme açık. Faz 6’daki 200 bölüm korundu. Faz 7’de gerçek mağaza testi bekliyor.

## Eksik yayın bilgileri

Destek ve gizlilik adresleri, yaş, fiyat ve canlı reklam kimlikleri doğrulanmadı. Sonraki adım açılış sonrası sorgunun süre sınırı için kapsam onayı.
