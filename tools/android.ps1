param(
    [ValidateSet('Start', 'Stop', 'Install', 'Launch', 'Capture', 'Size')][string]$Action = 'Start',
    [string]$Sdk = $env:ANDROID_HOME,
    [string]$Java = $env:JAVA_HOME,
    [ValidateSet('host','software','swiftshader','swangle')][string]$Gpu = 'host',
    [ValidateRange(5554,5682)][int]$Port = 5570,
    [ValidateSet('1080x1920','1080x2400')][string]$Resolution = '1080x1920',
    [string]$ScreenshotPath = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$avdRoot = Join-Path $projectRoot '.local\avd'
$avdName = 'PunchFactory_Phase1'
if (!$Sdk) { $Sdk = $env:ANDROID_SDK_ROOT }
if (!$Sdk) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
if (!$Java) { $Java = Split-Path -Parent (Split-Path -Parent (Get-Command java.exe).Source) }
if ($env:ANDROID_SDK_ROOT -and (Resolve-Path -LiteralPath $Sdk).Path -ne (Resolve-Path -LiteralPath $env:ANDROID_SDK_ROOT).Path) { throw 'Conflicting shared SDK paths' }
$avdPath = Join-Path $avdRoot "$avdName.avd"
$entry = Get-Content -LiteralPath (Join-Path $avdRoot "$avdName.ini") | Where-Object { $_ -match '^path=' }
if (!$entry -or $entry.Substring(5) -ne (Resolve-Path -LiteralPath $avdPath).Path) { throw 'Check the registered project AVD path' }
foreach ($dir in @((Join-Path $projectRoot '.local'),$avdRoot,$avdPath)) {
    if ((Get-Item -LiteralPath $dir -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unexpected AVD link' }
}
if (!(Select-String -LiteralPath (Join-Path $avdPath 'config.ini') -Pattern 'image.sysdir.1\s*=.*android-34[\\/]google_apis[\\/]x86_64' -Quiet)) { throw 'Unexpected AVD image' }
$oldSdk=$env:ANDROID_HOME
$oldRoot=$env:ANDROID_SDK_ROOT
$oldGradle=$env:GRADLE_USER_HOME
$serial = "emulator-$Port"
$adb = Join-Path $Sdk 'platform-tools\adb.exe'
$emulator = Join-Path $Sdk 'emulator\emulator.exe'
$logRoot = Join-Path $projectRoot 'build\logs'
$previousJavaHome = $env:JAVA_HOME
$previousAvdHome = $env:ANDROID_AVD_HOME
if (($Port % 2) -ne 0) { throw 'Emulator console port must be even.' }
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null
function Assert-TaskEmulator {
    $avd = (& $adb -s $serial emu avd name 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0 -or ($avd -split "\r?\n")[0].Trim() -ne $avdName) { throw "Refusing to target $serial; it is not this task's $avdName AVD." }
}
try {
$env:ANDROID_HOME=$Sdk
$env:ANDROID_SDK_ROOT=$Sdk
if (!$oldGradle) { $env:GRADLE_USER_HOME = Join-Path $env:USERPROFILE '.gradle' }
$env:JAVA_HOME = $Java
$env:ANDROID_AVD_HOME = $avdRoot
switch ($Action) {
    'Start' {
        $existing = (& $adb -s $serial devices | Out-String)
        if ($LASTEXITCODE -ne 0) { throw "ADB inventory failed" }
        if ($existing -match "(?m)^$serial\s+device") {
            Assert-TaskEmulator
            Write-Host "$serial already running."
            break
        }
        if (Get-NetTCPConnection -LocalPort $Port,($Port+1) -State Listen -ErrorAction SilentlyContinue) { throw "Port $Port or $($Port+1) is in use; choose another even port." }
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
    $env:ANDROID_HOME=$oldSdk
    $env:ANDROID_SDK_ROOT=$oldRoot
    $env:GRADLE_USER_HOME=$oldGradle
    $env:JAVA_HOME = $previousJavaHome
    $env:ANDROID_AVD_HOME = $previousAvdHome
}
