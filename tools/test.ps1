param([string]$Godot = 'C:\Dev\Godot\Godot_v4.7.2-stable_win64.exe')
$ErrorActionPreference = 'Stop'
$previous = $env:PF_GODOT
try {
    $env:PF_GODOT = $Godot
    & python (Join-Path $PSScriptRoot 'run_headless_rc.py')
    if ($LASTEXITCODE -ne 0) { throw 'Headless validation failed; see build/test-results/headless-rc.json' }
} finally { $env:PF_GODOT = $previous }
