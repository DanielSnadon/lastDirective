param([string]$Godot = "godot", [switch]$Test)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
# Standalone checkout, before the shared project is added.
if (-not (Test-Path (Join-Path $root 'project.godot'))) {
    $root = Join-Path ([IO.Path]::GetTempPath()) ("ld-gameplay-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Path "$root/scenes","$root/scripts" | Out-Null
    Copy-Item "$PSScriptRoot/main.tscn" "$root/scenes"
    Copy-Item "$PSScriptRoot/../scripts/core" "$root/scripts" -Recurse
    foreach ($folder in 'scripts/voice','scripts/audio','audio','assets','addons') {
        $source = Join-Path "$PSScriptRoot/.." $folder
        if (Test-Path -LiteralPath $source) {
            Copy-Item -LiteralPath $source -Destination "$root/$folder" -Recurse
        }
    }
    @"
config_version=5
[application]
run/main_scene="res://scenes/main.tscn"
[audio]
driver/enable_input=true
[display]
window/size/viewport_width=1600
window/size/viewport_height=800
[rendering]
renderer/rendering_method="gl_compatibility"
"@ | Set-Content "$root/project.godot" -Encoding ASCII
}
$log = Join-Path ([IO.Path]::GetTempPath()) "ld-gameplay.log"
if (-not (Test-Path "$root/.godot" -PathType Container)) {
    & $Godot --headless --log-file $log --path $root --import
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
if ($Test) {
    & $Godot --headless --quit-after 10 --log-file $log --path $root --script res://scripts/core/smoke.gd
} else {
    & $Godot --log-file $log --path $root res://scenes/main.tscn
}
exit $LASTEXITCODE
