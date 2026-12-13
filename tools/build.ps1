param(
    [ValidateSet('All','Windows','Android','AAB')][string]$Target = 'All',
    [string]$Godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe',
    [switch]$SkipTests
)
$ErrorActionPreference = 'Stop'
$version = (& $Godot --version | Out-String).Trim()
if ($version -notlike '4.7.2.stable*') { throw "Expected Godot 4.7.2 stable: $version" }
$previous = $env:PF_GODOT
try {
    $env:PF_GODOT = $Godot
    if (!$SkipTests) { & (Join-Path $PSScriptRoot 'test.ps1') -Godot $Godot }
    $targetMap = @{ All='all'; Windows='windows'; Android='debug'; AAB='aab' }
    & python (Join-Path $PSScriptRoot 'build_rc.py') --target $targetMap[$Target]
    if ($LASTEXITCODE -ne 0) { throw 'RC export failed; see build/logs/rc-export-*' }
    Write-Host 'Local candidate exported with development Android signing. Final audit: python tools/verify_rc_packages.py'
} finally { $env:PF_GODOT = $previous }
