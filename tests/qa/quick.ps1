param([string]$Godot = 'godot')
$ErrorActionPreference = 'Stop'
$engine = (Get-Command $Godot -CommandType Application | Select-Object -First 1).Source
$root = Split-Path (Split-Path $PSScriptRoot)
$common = "--audio-driver Dummy --path `"$root`""

function Invoke-GodotCheck([string]$Name, [string]$Options, [string]$Expected) {
    if ($Name -ne 'import') { $Options = "--headless $Options" }
    $log = Join-Path ([IO.Path]::GetTempPath()) "ld-quick-$PID-$Name"
    $process = Start-Process -FilePath $engine -ArgumentList "$common $Options" -WindowStyle Hidden -PassThru `
        -RedirectStandardOutput "$log.out" -RedirectStandardError "$log.err"
    if (-not $process.WaitForExit(120000)) {
        $process.Kill()
        Write-Host "FAIL $Name (timeout) $log.err"
        exit 124
    }
    $process.WaitForExit()
    $lines = Get-Content -LiteralPath "$log.out","$log.err"
    $errorsFound = $lines -match '^\s*(SCRIPT ERROR|ERROR|FATAL):'
    if ($process.ExitCode -ne 0 -or $errorsFound -or ($Expected -and -not ($lines -match $Expected))) {
        Write-Host "FAIL $Name ($log.out, $log.err)"
        $errorsFound | Select-Object -First 3 | ForEach-Object { Write-Host $_ }
        if ($process.ExitCode -ne 0) { exit $process.ExitCode }
        exit 1
    }
    Write-Host "OK $Name"
}

Invoke-GodotCheck import '--import --rendering-method gl_compatibility' ''
Invoke-GodotCheck voice '--script res://tests/voice/run.gd' '^Voice failures: 0$'
Invoke-GodotCheck radio '--script res://tests/qa/radio_test.gd' '^PASS radio$'
Invoke-GodotCheck smoke '--script res://scripts/core/smoke.gd -- --primitives' '^Failures: 0$'
Write-Host 'PASS 3/3 (Dummy)'
exit 0
