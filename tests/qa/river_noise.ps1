param([string]$Godot = "godot", [switch]$Check)
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
$project = Join-Path ([IO.Path]::GetTempPath()) ("ld-radio-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path "$project/scripts","$project/tests" | Out-Null
Copy-Item "$root/audio" $project -Recurse
Copy-Item "$root/scripts/audio" "$project/scripts" -Recurse
Copy-Item $PSScriptRoot "$project/tests" -Recurse
"config_version=5`n[audio]`ndriver/enable_input=false" | Set-Content "$project/project.godot" -Encoding ASCII
Write-Host "Temporary audio project: $project"
& $Godot --headless --path $project --import
if ($LASTEXITCODE) {
    Write-Warning "Godot import exited with $LASTEXITCODE. Retrying once."
    & $Godot --headless --path $project --import
    if ($LASTEXITCODE) { throw 'Audio import failed' }
}
if ($Check) {
    & $Godot --headless --path $project --script res://tests/qa/radio_test.gd
    if ($LASTEXITCODE) { throw 'Radio checks failed' }
    & $Godot --headless --path $project --script res://tests/qa/river_noise.gd
} else {
    & $Godot --display-driver headless --audio-driver WASAPI --path $project --script res://tests/qa/river_noise.gd
}
exit $LASTEXITCODE
