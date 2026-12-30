param(
    [Parameter(Mandatory=$true)][string]$StockEditor,
    [Parameter(Mandatory=$true)][string]$ForkTemplate,
    [Parameter(Mandatory=$true)][string]$StreamlineReleaseBin,
    [ValidatePattern("^[a-zA-Z0-9_-]+$")][string]$Variant="nvidia-pt"
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$editor=(Resolve-Path -LiteralPath $StockEditor).Path
$fork=(Resolve-Path -LiteralPath $ForkTemplate).Path
$sdk=(Resolve-Path -LiteralPath $StreamlineReleaseBin).Path
$projectDir=Join-Path $root 'game'
$cfg=Join-Path $projectDir 'export_presets.cfg'
$project=Join-Path $projectDir 'project.godot'
if (-not (Test-Path -LiteralPath (Join-Path $projectDir 'bin/chemlab_godot.dll'))) { throw 'Build/copy the matching Windows Rust bridge before exporting.' }
$old=[IO.File]::ReadAllText($cfg)
$orig=[IO.File]::ReadAllText($project)
if($old -match '\[preset\.1\]') {throw 'Expected isolated project with only Web preset; refusing to overwrite another Windows preset.'}
$target=Join-Path (Join-Path $root 'target') $Variant
New-Item -ItemType Directory -Path $target -Force | Out-Null
$sdkFiles=Get-ChildItem -LiteralPath $sdk -File | Where-Object Extension -in '.dll','.txt'
foreach($dll in ($sdkFiles | Where-Object Extension -eq '.dll')) {
    $sig=Get-AuthenticodeSignature -LiteralPath $dll.FullName
    if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'NVIDIA Corporation') {throw "Invalid NVIDIA signature: $($dll.Name)"}
}
$ptPreset=@"

[preset.1]
name="NVIDIA PT local"
platform="Windows Desktop"
runnable=true
advanced_options=false
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="molecules/catalog.json"
exclude_filter=""
export_path="../target/$Variant/ChemLab-PT.exe"
script_export_mode=0

[preset.1.options]
custom_template/debug="$($fork.Replace('\','/'))"
custom_template/release="$($fork.Replace('\','/'))"
binary_format/embed_pck=false
binary_format/architecture="x86_64"
application/modify_resources=false
codesign/enable=false
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
"@
try {
    [IO.File]::WriteAllText($cfg,$old+$ptPreset)
    [IO.File]::WriteAllText($project,$orig.Replace('[application]',"[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"ChemLab-NVIDIA-PT-Prototype`"").Replace('[rendering]',"[rendering]`nstreamline/streamline_log=true`nrendering_device/pipeline_cache/enable=true`nrendering_device/pipeline_cache/max_size_mb=256`npathtracing/dynamic_quality_budget=false`npathtracing/cache_custom_spirv=true`npathtracing/max_transparency_layers=8`npathtracing/max_transparency_layers_reflection=6`npathtracing/max_transparency_layers_indirect=2"))
    & $editor --headless --editor --path $projectDir --import --quit
    if($LASTEXITCODE -ne 0){throw "Import failed: $LASTEXITCODE"}
    & $editor --headless --path $projectDir --export-debug 'NVIDIA PT local' "$target\ChemLab-PT.exe"
    if($LASTEXITCODE -ne 0){throw "Export failed: $LASTEXITCODE"}
} finally {
    [IO.File]::WriteAllText($cfg,$old)
    [IO.File]::WriteAllText($project,$orig)
}
foreach($file in $sdkFiles){Copy-Item -LiteralPath $file.FullName -Destination $target -Force}
Write-Output "Exported isolated NVIDIA prototype: $target\ChemLab-PT.exe"
