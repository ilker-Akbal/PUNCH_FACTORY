param(
    [ValidateSet('Start', 'Stop', 'Install', 'Launch', 'Capture', 'Size')][string]$Action = 'Start',
    [string]$Sdk = "$env:LOCALAPPDATA\Android\Sdk",
    [string]$Java = 'C:\Program Files\Eclipse Adoptium\jdk-17.0.21.10002-hotspot',
    [ValidateSet('host','software','swiftshader','swangle')][string]$Gpu = 'host',
    [ValidateRange(5554,5682)][int]$Port = 5570,
    [ValidateSet('1080x1920','1080x2400')][string]$Resolution = '1080x1920',
    [string]$ScreenshotPath = '',
    [ValidatePattern('^PunchFactory_[A-Za-z0-9_]+$', Options='CultureInvariant')][string]$AvdName = 'PunchFactory_Phase1',
    [ValidateSet('system-images;android-34;google_apis;x86_64','system-images;android-36;google_apis_ps16k;x86_64')][string]$SystemImage = 'system-images;android-34;google_apis;x86_64'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$avdRoot = Join-Path $projectRoot '.local\avd'
$avdName = $AvdName
$serial = "emulator-$Port"
$adb = Join-Path $Sdk 'platform-tools\adb.exe'
$emulator = Join-Path $Sdk 'emulator\emulator.exe'
$logRoot = Join-Path $projectRoot 'build\logs'
$previousJavaHome = $env:JAVA_HOME
$previousAvdHome = $env:ANDROID_AVD_HOME
if (($Port % 2) -ne 0) { throw 'Emulator console port must be even.' }
New-Item -ItemType Directory -Force -Path $avdRoot, $logRoot | Out-Null
function Assert-TaskEmulator {
    $avd = (& $adb -s $serial emu avd name 2>&1 | Out-String)
    if ($avd -notmatch [regex]::Escape($avdName)) { throw "Refusing to target $serial; it is not this task's $avdName AVD." }
}
try {
$env:JAVA_HOME = $Java
$env:ANDROID_AVD_HOME = $avdRoot
switch ($Action) {
    'Start' {
        $existing = (& $adb devices | Out-String)
        if ($existing -match "(?m)^$serial\s+device") {
            Assert-TaskEmulator
            Write-Host "$serial already running."
            break
        }
        if (Get-NetTCPConnection -LocalPort $Port,($Port+1) -State Listen -ErrorAction SilentlyContinue) { throw "Port $Port or $($Port+1) is in use; choose another even port." }
        if (!(Test-Path -LiteralPath (Join-Path $avdRoot "$avdName.ini"))) {
            $manager = Join-Path $Sdk 'cmdline-tools\latest\bin\avdmanager.bat'
            'no' | & $manager create avd --name $avdName --package $SystemImage --path (Join-Path $avdRoot "$avdName.avd") --device 'pixel_2'
            if ($LASTEXITCODE -ne 0) { throw 'Dedicated AVD creation failed.' }
            $configPath = Join-Path $avdRoot "$avdName.avd\config.ini"
            $config = Get-Content -LiteralPath $configPath
            $settings = @{
                'hw.lcd.width' = '1080'; 'hw.lcd.height' = '1920'; 'hw.lcd.density' = '360';
                'hw.ramSize' = '1536'; 'hw.cpu.ncore' = '2'; 'hw.gpu.enabled' = 'yes';
                'hw.gpu.mode' = $Gpu; 'showDeviceFrame' = 'no';
                'disk.dataPartition.size' = '2G'; 'hw.keyboard' = 'yes';
                'fastboot.forceColdBoot' = 'yes'; 'fastboot.forceFastBoot' = 'no'
            }
            foreach ($key in $settings.Keys) {
                $config = @($config | Where-Object { $_ -notmatch ('^' + [regex]::Escape($key) + '=') })
                $config += "$key=$($settings[$key])"
            }
            [IO.File]::WriteAllLines($configPath, $config, [Text.UTF8Encoding]::new($false))
        }
        $arguments = @('-avd', $avdName, '-port', $Port, '-no-window', '-no-audio', '-no-boot-anim', '-no-snapshot', '-gpu', $Gpu, '-camera-back', 'none', '-camera-front', 'none')
        $process = Start-Process -FilePath $emulator -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $logRoot "emulator-$avdName.stdout.log") -RedirectStandardError (Join-Path $logRoot "emulator-$avdName.stderr.log")
        $process.Id | Set-Content -LiteralPath (Join-Path $avdRoot "task-$avdName.pid")
        Write-Host "Started task-owned $serial (PID $($process.Id)) without a window. Wait for adb -s $serial shell getprop sys.boot_completed to report 1."
    }
    'Stop' { Assert-TaskEmulator; & $adb -s $serial emu kill }
    'Install' {
        Assert-TaskEmulator
        & $adb -s $serial install -r (Join-Path $projectRoot 'build\android\PunchFactory-debug.apk')
        if ($LASTEXITCODE -ne 0) { throw 'APK install failed.' }
    }
    'Launch' {
        Assert-TaskEmulator
        & $adb -s $serial shell am start -n 'com.ilkerakbal.punchfactory/com.godot.game.GodotAppLauncher'
        if ($LASTEXITCODE -ne 0) { throw 'Launch failed.' }
    }
    'Size' {
        Assert-TaskEmulator
        & $adb -s $serial shell wm size $Resolution
        & $adb -s $serial shell wm density 360
    }
    'Capture' {
        Assert-TaskEmulator
        if (!$ScreenshotPath) { $ScreenshotPath = Join-Path $projectRoot "build\screenshots\$Resolution.png" }
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ScreenshotPath) | Out-Null
        & $adb -s $serial shell screencap -p '/sdcard/punch-factory-capture.png'
        & $adb -s $serial pull '/sdcard/punch-factory-capture.png' $ScreenshotPath
        & $adb -s $serial shell rm '/sdcard/punch-factory-capture.png'
        if (!(Test-Path -LiteralPath $ScreenshotPath)) { throw 'Screenshot missing.' }
        Write-Host $ScreenshotPath
    }
}
} finally {
    $env:JAVA_HOME = $previousJavaHome
    $env:ANDROID_AVD_HOME = $previousAvdHome
}
