**PUNCH FACTORY — 1.0.0-rc2 · 13 Aralık 2026**

**Ortam/durum değişkenliğine dair kanıt var; RC2’ye özgü ek maliyet belirsiz. ≥58 FPS / p95≤20 ms hedefi tutarlı karşılanmadı; uygulama hedefi doğrulanmadı.**

Fazlar: 1 çekirdek, 2 pim/katman, 3 fabrika/kayıt, 4 modlar tamam; 5 sunum/ses tamam, performans açık; 6 mevcut 200 bölüm doğrulandı; 7 yerel mağaza tamam, yayın bekliyor. Godot 4.7.2 / Compatibility, versionCode 8 ve şema 6 korundu. Oyun değişmedi; yalnız ölçüm APK’ları üretildi.

**Karşılaştırma:** Penceresiz `emulator-5570`, aynı API34 oturumu, 1080×2400; her pencere **10 saniye ısınma +30 saniye örnekleme**. Bölüm 116’da aynı başlangıç tahtası, ses açık/standart efekt ve **21 kabul edilmiş kesim +3 ücretsiz yeniden başlatma** karşılaştırıldı; yardımcı kullanılmadı. Ek turda sürüm sırası ters çevrildi. RC1 şema 5, RC2 şema 6 izole profil kullandı. Ayrı RC2 akışında dört ipucu ve dört geri alma **12 Elmas** harcadı; dört yeniden başlatma ücretsizdi.

Tüm sonuçlar: **FPS / p95 ms** (Godot kare aralıkları). İlk tur altı, tek ek tur beş ölçüm.

| Ölçüm | İlk tur | Tek ek tur |
|---|---:|---:|
| RC1 yeni kontrol | 60,00 / 18,13 | — |
| RC2 yeni kontrol | 60,00 / 18,18 | — |
| RC1 ortak bulmaca | 58,90 / 18,59 | 53,41 / 31,60 |
| RC2 ortak bulmaca | 58,30 / 18,91 | 53,03 / 32,34 |
| RC2 ücretli yardımcı | 58,91 / 18,71 | — |
| RC2 son kontrol | 58,63 / 27,62 | 58,39 / 28,28 |
| RC1 özgün arşiv kontrolü | — | 58,73 / 28,06 |
| RC2 özgün arşiv kontrolü | — | 59,08 / 27,76 |

**Ortam:** Android 14 / Google APIs x86_64 revizyon 7; 2 vCPU, WHPX etkin. İstenen 1536 MB RAM emülatörce **2560 MB** seçildi. Gerçek renderer RTX 3050 / NVIDIA 617.42 üzerinde OpenGL çeviricisi; 60 Hz VSync, motor FPS sınırı 0. Örneklemede host CPU %2,8–58, kullanılabilir RAM 34,9–38,4 GiB, GPU %0–9 kaydedildi. Host ayarları değiştirilmedi.

“Boş” kontrol ana sahne/ızgara, müzik/SFX, mod döngüsü ve gerçek Billing/UMP/AdMob servislerini içeriyor. Aynı özgün APK/probe kontrollerinin önceki 41–44 FPS’den yükselmesi ortam/durum etkisini destekliyor; emülatör ile ortak uygulama/SDK payını ayırmıyor. RC2 farkı iki eşleşmede −0,60/−0,38 FPS; kayıt medyanları RC1/RC2 için **20,65/26,04**, tekrarda **52,99/52,83 ms**. RC2’ye özgü ek maliyet belirsiz.

Eski senaryolarda yardımcı işlem medyanları **16,182–34,668 ms**; yeni ücretli akışta 23,981 ms. İç içe duvar süreleri toplanmadı. Somut uygulama kusuru saptanmadı; kayıt dayanıklılığı, fiyatlar, 650 ms kilit, Rush saati ve görseller korundu.

200 çözüm, 49 Elmas ve 19 Rush kontrolü geçti. [Ham kanıt/kimlikler](../build/performance/rc2-matched-20261213/comparison.json), eski/başarısız kayıtlar korundu. Tam matris tekrarlanmadı; gerçek oyuncu kaydına dokunulmadı.

API36 LOW_MEMORY günlüğünde oyun RSS’i **448 MiB**; PSS ölçülmemiş. 1,5 GB AVD ayarı uygulama tüketimi değildir. Sistem birçok süreci sonlandırmış. 3 GB AVD açılışı düşük bellekli fiziksel cihaz doğrulaması değildir.

[Windows ZIP](../build/PunchFactory-Windows-x64-1.0.0-rc2.zip), [APK](../build/android/PunchFactory-debug.apk), [AAB](../build/android/PunchFactory-1.0.0-rc2-development.aab) ve [manifest](../build/package-manifest.json) değişmedi. Fiziksel cihaz, Windows görüntülü, işitsel kalite, iOS ve gerçek mağaza sandbox sınırları açık; yayın yapılmadı.

**Eksik yayın bilgileri:** Destek e-postası, gizlilik URL’si, hedef yaş onayı, canlı AdMob/UMP, mağaza ürünü/test hesabı/Play anahtarı, üretim imzası, iOS kimlikleri ve macOS/Xcode. Sonraki aşama: kararlı cihaz koşullarında performans ve eksik platform/yayın doğrulamaları.
