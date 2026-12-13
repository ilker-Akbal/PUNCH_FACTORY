param([string]$ZipPath = '')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
if (!$ZipPath) { $ZipPath = Join-Path $projectRoot 'build\PunchFactory-Windows-x64-1.0.0-rc2.zip' }
$runId = [guid]::NewGuid().ToString('N')
$smokeRoot = Join-Path $projectRoot ".local\windows-smoke\$runId"
$userDataRoot = Join-Path $smokeRoot 'isolated-userdata'
$logPath = Join-Path $projectRoot 'build\logs\windows-package-smoke.log'
New-Item -ItemType Directory -Force -Path $smokeRoot, $userDataRoot, (Split-Path -Parent $logPath) | Out-Null
Expand-Archive -LiteralPath $ZipPath -DestinationPath $smokeRoot
foreach ($file in @('PunchFactory.exe', 'PunchFactory.pck')) {
    if (!(Test-Path -LiteralPath (Join-Path $smokeRoot $file))) { throw "ZIP missing $file" }
}
$priorAppData = $env:APPDATA
try {
    # Child-only profile location, never the player's actual save directory.
    $env:APPDATA = $userDataRoot
    $arguments = @('--headless', '--quit-after', '10', '--log-file', ('"' + $logPath + '"'))
    $gameProcess = Start-Process -FilePath (Join-Path $smokeRoot 'PunchFactory.exe') -WorkingDirectory $smokeRoot -ArgumentList $arguments -WindowStyle Hidden -PassThru
    if (!$gameProcess.WaitForExit(30000)) {
        Stop-Process -Id $gameProcess.Id
        throw 'Task-owned Windows smoke process timed out after 30 seconds.'
    }
    if ($gameProcess.ExitCode -ne 0) { throw "Windows package exited with $($gameProcess.ExitCode)" }
} finally {
    $env:APPDATA = $priorAppData
}
$log = Get-Content -LiteralPath $logPath -Raw -Encoding UTF8
if ($log -match 'SCRIPT ERROR|ERROR:|Parse Error|Failed to load script') { throw 'Windows package startup emitted an error; see build/logs/windows-package-smoke.log.' }
Write-Host 'Extracted Windows ZIP startup passed in headless mode with isolated user data.'
Write-Host 'This verifies package startup, not Windows visual/input behavior.'
