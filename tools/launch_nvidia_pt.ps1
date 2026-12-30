param(
    [Parameter(Mandatory=$true)][string]$Engine,
    [switch]$Foam,
    [switch]$Soap
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$project=Join-Path $root 'game'
$exe=(Resolve-Path -LiteralPath $Engine).Path
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Engine executable not found.' }
if ($Foam -and $Soap) { throw 'Choose only one experiment.' }
# Separate imported project and user directory: no settings or save state
# from the installed ChemLab demo is overwritten.
$override=Join-Path $project 'override.cfg'
if (Test-Path -LiteralPath $override) {
    if ((Get-Content -LiteralPath $override -Raw) -notmatch 'ChemLab-NVIDIA-PT-Prototype') { throw 'Unexpected override.cfg: preserve it.' }
} else {
    @"
[application]
config/use_custom_user_dir=true
config/custom_user_dir_name="ChemLab-NVIDIA-PT-Prototype"
[rendering]
streamline/streamline_log=true
pathtracing/max_transparency_layers=8
pathtracing/max_transparency_layers_reflection=6
pathtracing/max_transparency_layers_indirect=2
"@ | Set-Content -LiteralPath $override -Encoding utf8
}
$preset=if ($Foam) {'--foam-preview'} elseif ($Soap) {'--soap-preview'} else {'--thin-film-preview'}
# Launch foreground because this is an explicitly interactive, separate demo.
& $exe --path $project --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x800 -- $preset --nvidia-pt-preview
exit $LASTEXITCODE
