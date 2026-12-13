# PUNCH FACTORY geliştirme ve test ortamı

İlk envanter: 10 Aralık 2026. Faz 6 araç güncellemesi: 12 Aralık 2026 (Europe/Istanbul).

## Doğrulanan yerel kurulum

| Bileşen | Gerçek sonuç |
| --- | --- |
| Godot | `C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe` |
| `--version` çıktısı | `4.7.2.stable.official.ed1daf0bf` |
| Export template | `%APPDATA%\Godot\export_templates\4.7.2.stable` |
| Windows template | `windows_release_x86_64.exe`, `windows_debug_x86_64.exe` ve console wrapper dosyaları mevcut |
| Android template | Aynı sürümün `android_debug.apk`, `android_release.apk`, `android_source.zip` dosyaları mevcut |
| JDK | Temurin OpenJDK `17.0.21.1+2`, `C:\Program Files\Eclipse Adoptium\jdk-17.0.21.10002-hotspot` |
| Android SDK | `%LOCALAPPDATA%\Android\Sdk` |
| Platform tools | `37.0.1` |
| Exportta kullanılan build-tools | Tam kurulu `36.1.0`; `35.0.1` klasörü yalnızca yarım kurulum kalıntısı içeriyor |
| Platform | `android-35`, `android-36` mevcut; template manifesti min API 24, target/compile API 36 bildiriyor |
| NDK / CMake | `28.1.13356709` / `3.10.2.4988404` mevcut; bu faz hazır APK template kullandığı için native derleme yapılmadı |
| Emulator | `37.1.11.0`, WHPX kullanılabilir; gizli AVD `-gpu host` ile NVIDIA RTX 3050 / OpenGL ES 3 translator kullanır |
| Test imajı | `system-images;android-34;google_apis;x86_64`, revision 7 |

[Resmî Godot 4.7 Android export belgesi](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_android.html), OpenJDK 17 ve SDK araçlarının kurulumunu tarif eder. Bu ortamda hazır APK template ile bir bağımsız minimal export denemesi başarıyla imzalanmış ve Godot tarafından doğrulanmıştır. Godot, kurulu build-tools `36.1.0` sürümünü kendisi seçmiştir. Eksik `35.0.1` yeniden kurulmamış, sistem veya diğer proje ayarları değiştirilmemiştir. Minimal deneme oyunun oynanış testi değildir.

Godot Android exportu için `rendering/textures/vram_compression/import_etc2_astc=true` gereklidir. Renderer `gl_compatibility` olarak kalır.

## Tekrarlanabilir komutlar

PowerShell, çalışma dizini `C:\Dev\PUNCH_FACTORY`:

```powershell
.\tools\test.ps1
.\tools\build.ps1
.\tools\build.ps1 -Target Windows
.\tools\build.ps1 -Target Android
.\tools\windows-smoke.ps1
```

`build.ps1` normalde önce kaynak importunu ve 19 kapılı çekirdek/kayıt/ekonomi/giriş/mod/sunum/metin/ses testlerini çalıştırır. Yalnız daha önce aynı kaynaklar doğrulandıysa `-SkipTests` kullanılabilir; import yine yapılır. Pencere açılmaz. Derleme günlükleri `build/logs/` altındadır. Windows ZIP, EXE ve yanındaki PCK dosyasını birlikte içerir. 0.5.0 Android paketi sürüm kodu 5 ile `arm64-v8a` ve `x86_64` içerir. Paket kimliği `com.ilkerakbal.punchfactory` olup mağaza kaydı veya müsaitlik iddiası değildir. Mevcut yerel debug imzası korunur; kaynaklarda anahtar/parola bulunmaz. Manifest yalnız build çağrısının ürettiği dosyaların gerçek boyut ve SHA-256 özetlerini kaydeder.

`windows-smoke.ps1`, ZIP'i `.local/` altında yeni bir test klasörüne açıp içindeki EXE'yi `--headless --quit-after 10` ile çalıştırır. Yalnız bu alt süreçte `APPDATA` izole konuma yöneltilir ve ardından eski değeri geri yüklenir; oyuncunun gerçek kaydı kullanılmaz. Kaynak proje dosyalarına ihtiyaç olmadan paket açılışı doğrulanır. Bu kontrol Windows görsel/fare testi yerine geçmez.

## İzole Android AVD

Bu görev için `.local/avd/PunchFactory_Phase1.avd` oluşturuldu. Kullanıcının `Pixel_8` AVD'si kullanılmaz. AVD `-no-window -no-audio -no-snapshot -gpu host` ile açılır; ana masaüstüne fare/klavye girdisi gönderilmez. Varsayılan görev seri numarası `emulator-5570` olur. İlk açılışın tamamlanması birkaç dakika sürebilir. Başlangıçtaki `swiftshader` denemesi Godot canvas shaderı için `GL_MAX_FRAGMENT_UNIFORM_VECTORS (261)` sınırı nedeniyle boş görüntü üretti. Bu test başarısız kabul edildi ve aynı görev AVD'si, başka süreçlere dokunulmadan, host GPU ile yeniden başlatıldı. `-Gpu` parametresi gerektiğinde backend seçimini değiştirir.

```powershell
.\tools\android.ps1 -Action Start
$adb = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb -s emulator-5570 shell getprop sys.boot_completed
.\tools\android.ps1 -Action Install
.\tools\android.ps1 -Action Launch
.\tools\android.ps1 -Action Size -Resolution 1080x1920
.\tools\android.ps1 -Action Capture -ScreenshotPath C:\Dev\PUNCH_FACTORY\build\screenshots\portrait-1920.png
.\tools\android.ps1 -Action Size -Resolution 1080x2400
.\tools\android.ps1 -Action Capture -ScreenshotPath C:\Dev\PUNCH_FACTORY\build\screenshots\portrait-2400.png
# Yalnız görev AVD'sine bir dokunma:
& $adb -s emulator-5570 shell input tap 540 960
.\tools\android.ps1 -Action Stop
```

Betik her işlemden önce hedef AVD adını doğrular. Başka bir emülatörü ya da fiziksel cihazı varsayılan ADB hedefi üzerinden kontrol etmez. Çakışan portta başlatma reddedilir; başka boş çift port `-Port` ile seçilebilir. Ekran görüntüleri önce AVD içinde PNG olarak alınır, sonra `adb pull` ile taşınır; Windows PowerShell ikili çıktı yönlendirmesi kullanılmaz.

Godot komut satırı exportu çıkarken bu görevce açılan ADB sunucusunu kapatabilir. Bu durumda export bittikten sonra `& $adb start-server` çalıştırılıp hedefin tekrar çevrimiçi olması beklenir. Oyun testleri ile export aynı anda çalıştırılmamalıdır.

## Tekrarlanabilir Android oynanış doğrulaması

Güncel APK export edilmiş olmalıdır. Test kayıtlarını AVD oturumundan önce hazırlayın. PowerShell proje kökünde:

```powershell
& 'C:\Dev\Godot\Godot_v4.7.2-stable_win64_console.exe' --headless --path . --script res://tools/prepare_phase4_fixtures.gd
.\tools\android.ps1 -Action Start
# Açılış tamamlandıktan sonra; doğrulayıcı güncel APK'yı kendisi kurar:
python tools/validate_android_phase4.py --serial emulator-5570 --height 1920 --upgrade --real-rush
python tools/validate_android_phase4.py --serial emulator-5570 --height 2400
```

`prepare_phase4_fixtures.gd`, üretim `SaveStore`, `FactoryEconomy` ve `FactoryModes` üzerinden `build/test-fixtures/phase4/` içinde 16 EN/TR kayıt üretir: 29/30 erişim sınırı, ayrı kampanya geçmişi, gerçek harcanmış şema 3 göçü, günlük/Sonsuz, 100 puanlı ve 60.000 ms kalan PAUSED/ACTIVE Rush, bütün modların ayrı kayıtları. Manifestte tam başlangıç/çözüm tanığı ve dosya özetleri bulunur. İlerleme ve harcamalar yalnız izole test hazırlığıdır. Oyunda hile bayrağı veya test kaydı yükleyen çalışma anı kodu yoktur. Araçlar exporttan dışlanır; oyuncunun gerçek `user://progress.json` kaydı kullanılmaz. Tarihsel 0.1/0.2/0.3 kayıtları `tests/fixtures/` altında değiştirilmeden korunur.

Python doğrulayıcı yalnız açık seri numarası verilmiş `PunchFactory_Phase1` emülatörünü kabul eder. Test başlangıcında bu AVD'deki test uygulamasını durdurur ve doğrulanmış hazırlık kaydını uygulamanın dizinine yerleştirir. ADB komutları her seferinde `-s emulator-5570` hedefini taşır. Host masaüstüne fare/klavye otomasyonu yapılmaz; `input tap`, `input swipe` ve `touchscreen motionevent` Android giriş sistemine gerçek dokunma olayları gönderir.

Beklentiler, uygulamanın gerçek kaydı `run-as` ile okunup zarfın SHA-256 özeti doğrulanarak denetlenir. Faz 4 aracı mod kilitleri, üç günlük sipariş/tek ödül, Sonsuz sayaç/yardım, Rush puan/duraklatma/arka plan/devam/kesinti/tekrar ve TR/EN akışlarını kapsar. `--upgrade`, `build/archive/0.3.0/PunchFactory-debug.apk` ve gerçek harcanmış eski kayıt üzerinden veriyi silmeden 0.4.0'a günceller. `--real-rush` en az bir gerçek 90 saniyelik aktif süre koşusudur; enjekte edilmiş test saati bunun yerine sayılmaz. İki görüntü boyutu kullanılır; ikinci boyutta 90 saniyeyi tekrarlamak gerekmez. Eski araçlar tarihsel senaryoları ve paylaşılan ADB yardımcılarını içerir.

Çalıştırılan kontrollerin sonuçları `build/test-results/`, görüntüleri `build/screenshots/` altında 0.4.0 sürümü ve çözünürlükle ayrılır; test edilen APK özeti de kaydedilir. Görüntü üretimi ile inceleme ayrıdır: süre/puan, tarifler, mod ilerlemesi, duraklatma örtüsü, sonuç ekranları, güvenli alan ve uzun TR/EN metinler ayrıca incelenir. Önceki sürümün sonuçları güncel kanıt sayılmaz. Yapılmış güncel kontroller ve sınırlar yalnız [GELISTIRME_RAPORU.md](GELISTIRME_RAPORU.md) içinde özetlenir.

## Sınırlar

Faz 5 tarihsel komutları (export ile AVD testini eşzamanlı çalıştırmayın):

```powershell
python tools/run_checks.py
python tools/check_contrast.py
python tools/analyze_audio_capture.py
.\tools\build.ps1 -Target All -SkipTests
python tools/build_perf.py
python tools/build_perf.py --baseline
python tools/build_perf.py --low
python tools/build_perf.py --control
# Exportlar bittiğinde ADB sunucusunu yeniden açın, hedef boot_completed=1 olsun.
python tools/run_benchmarks.py --apk build/android/PunchFactory-perf-final-control.apk --tag control-before --control --heights 2400
# Sürüm düşürmeden önce aynı imzalı güncel debug APK'yı kurun.
.\tools\android.ps1 -Action Install
python tools/run_benchmarks.py --apk build/android/PunchFactory-perf-baseline.apk --tag baseline-0.4.0
python tools/run_benchmarks.py --apk build/android/PunchFactory-perf.apk --tag final-0.5.0
python tools/run_benchmarks.py --apk build/android/PunchFactory-perf-final-low.apk --tag low-0.5.0 --heights 2400
python tools/run_benchmarks.py --apk build/android/PunchFactory-perf-final-control.apk --tag control-after --control --heights 2400
python tools/validate_android_phase5.py --upgrade
python tools/phase5_matrix.py
python tools/phase5_extra_native.py
python tools/audit_phase5_evidence.py
.\tools\windows-smoke.ps1
python tools/finalize_manifest.py
python tools/verify_packages.py
```

Faz 5 matrisi 1080×1920 ve 1080×2400 / 360 dpi; 720×1280 / 320 dpi (360×640 dp); 1536×2048 / 320 dpi (tablet oranı) kullanır. `ui-layout.json` yalnız debug paketinde gerçek ekran dönüşümü, hedef dp ve metin yerleşimini kaydeder. Dokunma betiği buradaki gerçek dikdörtgenleri okur. Ekran ağacı kurulmasıyla Android yüzeyinin sunulması farklı anlar olduğu için görüntü almadan ayrıca beklenir. Bu tablet oranı gerçek iPad/iOS testi değildir.

`build_perf.py --baseline`, değiştirilmemiş 0.4.0 kaynaklarının ayrı kopyasını kullanır. Performans APK'ları gerçek release export, yerel geliştirme anahtarıyla imzalı test paketleridir; mağaza dağıtımı değildir. Ölçüm autoload'u yalnız bu kopyalara eklenir. Oyuncu paketinde benchmark menüsü/autoload'u yoktur. Üç senaryo aynı sabit kayıt/tohum ve giriş yöntemiyle 10 saniye ısınma +30 saniye örnekleme kullanır. Monotonik motor kare aralıkları bellekte toplanır; medyan/p95/p99 ve uzun sıçramalar ham JSON'dan hesaplanır. Desteklenmeyen GPU/CPU iş/sunum sayaçları `null` kalır. PSS ayrı sorgulanır; süreç yeniden başlatma ölçümü sızıntı kanıtı sayılmaz, ayrıca aynı süreçte ekran döngüleri çalıştırılır.

`build_perf.py --control`, ayrı bir statik yüzey kontrol APK'sı üretir. `run_benchmarks.py --control --heights 2400` bu pakette aynı motor aralığı yöntemini kullanır; oyun sahnesi yerine yalnız zemin ve metin çizer. Bu kontrol ortamın kare aralığı dalgalanmasını gösterir, oyun senaryolarının veya fiziksel cihaz ölçümünün yerine geçmez.

Uzun bir emülatör oturumunda statik kontrol de belirgin yavaşlarsa önceki sonuçlar korunur. Yalnız görev AVD'si aynı `-gpu host` seçenekleriyle yeniden başlatılarak başlangıç/son çift art arda ölçülür; önce ve sonra statik kontrol alınır. Bu işlem kesin bir host darboğazı tanısı değildir. Her tekrar benzersiz `--tag` kullanır; eski ölçümün üzerine yazılmaz. Güncel karşılaştırmanın kaynakları ve ortam gözlemleri `build/performance/comparison-0.5.0.json` içinde bulunur.

Ses kontrolü `--audio-driver Dummy` ile host sesini değiştirmeden motorun Master miksini yakalar. Üretilmiş WAV dosyaları ve `build/audio/engine-master-capture.wav` teknik örneklerdir. AVD `-no-audio` olduğundan dinleme değerlendirmesi yapılmış sayılmaz.

Release ölçüm başlangıcı profil kaydını koşulsuz çalıştırır; yan etkili işlemler `assert` içine konmaz. Her koşuda gerçek ayarlar, kaynak/probe/paket özetleri kaydedilir. Android günlük satırı sınırı nedeniyle sonuçlar kısa parçalara ayrılır; toplayıcı örnek sayısını, kesintisiz sıra numaralarını ve yeniden hesaplanan FPS'yi doğrular. `INVALID.json` taşıyan eski denemeler karşılaştırmaya dahil edilmez. İlk açılış/şader etkileri ısınmadan ayrılır; bu yöntem hiç takılma olmadığı anlamına gelmez.

AVD dokunmatik girdileri Android giriş sisteminden geçer; fiziksel cihaz testi değildir. Host GPU/WHPX ortamı fiziksel ARM64 performansını temsil etmez. Ölçüm yapılmadan 60 FPS sağlandığı iddia edilmez. iOS paketi, macOS/Xcode derlemesi veya iOS cihaz testi bu Windows ortamında yapılmadı. Güncel teslim kaydı `docs/GELISTIRME_RAPORU.md`; `FAZ1_RAPORU.md` tarihsel kayıttır.

## Faz 6 araç kullanımı

Önceki bölümdeki Faz 5 komutları tarihsel yöntemi anlatır. Faz 6, standart/düşük/kontrol için farklı paket kullanmaz. Yeni araçlar:

```powershell
python tools/run_checks.py
python tools/run_godot.py prepare_phase6_fixtures
.\tools\build.ps1 -SkipTests
# Bütün editor/import/export işlemleri bitmeden AVD testini başlatmayın.
# ADB sunucusunu yeniden açın; emulator-5570 boot_completed=1 olmalı.
python tools/validate_android_phase6.py --upgrade
python tools/validate_android_phase6.py --full
python tools/phase6_matrix.py
python tools/phase6_extra_native.py
# Native testler bittikten sonra ayrı ölçüm kopyasını export edin.
python tools/build_phase6_perf.py --tag final-06-transport3 --study final
Copy-Item -LiteralPath build/android/PunchFactory-perf-phase6-final-06-transport3.apk -Destination build/android/PunchFactory-perf.apk
Copy-Item -LiteralPath build/android/PunchFactory-perf-phase6-final-06-transport3.json -Destination build/android/PunchFactory-perf.json
# Export sonrasında ADB sunucusunu yeniden açın.
python tools/run_phase6_perf.py --apk build/android/PunchFactory-perf.apk --tag final-0.6.0-transport2 --heights 1920,2400
python tools/compare_phase6_perf.py
.\tools\windows-smoke.ps1
python tools/finalize_manifest.py
python tools/verify_packages.py
python tools/audit_phase6_evidence.py
```

Her ölçüm etiketi yeni olmalıdır. Önceki yavaş ve yarıda kalan sonuçlar korunur; hedefe ulaşana kadar AVD yeniden başlatılmaz. Görev AVD'sinin host GPU seçeneği ve kullanıcı sistem ayarları değiştirilmez. Örnekleme sırasında export, ağır test, görüntü/özet işleme ve PSS sorgusu çalıştırılmaz. VSync ve FPS sınırı anlamlarıyla kaydedilir; CPU/GPU/sunum süreleri ölçülmediyse null'dır. Son oyuncu APK'sına ölçüm autoload'u veya oturum telemetrisi girmez.

İlk son ölçümün 2400 koşulunda Android günlük aktarımı iki ham veri dizisinin sonunu kaybetti; eksik sonuç `final-0.6.0/INCOMPLETE.json` ve ham günlükle korunur. Ölçüm ve zaman işaretleri durduktan sonra yapılan aktarım 600 karakterlik parçalara 25 ms ara verecek şekilde düzenlendi. İki çözünürlük aynı yeni APK ile tekrar ölçülür; bu aralar 30 saniyelik örneklemeye girmez. Toplayıcı bütün parça konumlarını, uzunlukları ve beş zorunlu veri dizisini doğrular.
