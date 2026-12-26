param([string]$Godot = 'godot', [switch]$Test, [switch]$Primitives)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$engine = Get-Command -Name $Godot -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $engine) {
    throw "Godot 4.4.1 not found: $Godot. Use -Godot 'C:\Path to Godot\Godot.exe' or add godot to PATH."
}
$log = Join-Path ([IO.Path]::GetTempPath()) "ld-gameplay-$PID.log"
$common = @('--path', $root, '--log-file', $log)
& $engine.Source @common --headless --import
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
if ($Test) {
    & $engine.Source @common --headless --script res://scripts/core/smoke.gd -- --primitives
} elseif ($Primitives) {
    & $engine.Source @common -- --primitives
} else {
    & $engine.Source @common
}
exit $LASTEXITCODE
