param(
    [Parameter(Mandatory=$true)][string]$StockEditor,
    [Parameter(Mandatory=$true)][string]$ForkTemplate,
    [Parameter(Mandatory=$true)][string]$StreamlineReleaseBin,
    [ValidatePattern("^[a-zA-Z0-9_-]+$")][string]$Variant="nvidia-pt",
    [switch]$ReleaseLayout,
    [switch]$ReleaseTemplate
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
# Only actual SR/RR runtime modules. No standalone SDK, FG, Reflex, NIS,
# DeepDVC, Nsight Perf, debug plugins or downloaded runtime components.
$allowedDlls=@('sl.interposer.dll','sl.common.dll','sl.dlss.dll','sl.dlss_d.dll','nvngx_dlss.dll','nvngx_dlssd.dll')
$sdkFiles=@(foreach($name in $allowedDlls){Get-Item -LiteralPath (Join-Path $sdk $name) -ErrorAction Stop})
$runtimeNotice=Get-Item -LiteralPath (Join-Path $sdk 'nvngx_dlss.license.txt') -ErrorAction Stop
$sdkRoot=Split-Path -Parent (Split-Path -Parent $sdk)
$noticeDir=Join-Path $target 'ThirdPartyNotices'
New-Item -ItemType Directory -Path $noticeDir -Force | Out-Null
foreach($name in @('license.txt','3rd-party-licenses.md')){Copy-Item -LiteralPath (Join-Path $sdkRoot $name) -Destination (Join-Path $noticeDir ("NVIDIA-Streamline-$name")) -Force}
Copy-Item -LiteralPath $runtimeNotice.FullName -Destination $noticeDir -Force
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
custom_features="chemlab_nvidia_desktop"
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
    $desktopProject=$orig
    $logFlag=if($ReleaseLayout){'false'}else{'true'}
    if(-not $ReleaseLayout){$desktopProject=$desktopProject.Replace('[application]',"[application]`nconfig/use_custom_user_dir=true`nconfig/custom_user_dir_name=`"ChemLab-NVIDIA-PT-Prototype`"")}
    [IO.File]::WriteAllText($project,$desktopProject.Replace('[rendering]',"[rendering]`nstreamline/streamline_log=$logFlag`nrendering_device/pipeline_cache/enable=true`nrendering_device/pipeline_cache/max_size_mb=256`npathtracing/dynamic_quality_budget=false`npathtracing/cache_custom_spirv=true`npathtracing/max_transparency_layers=8`npathtracing/max_transparency_layers_reflection=6`npathtracing/max_transparency_layers_indirect=2"))
    & $editor --headless --editor --path $projectDir --import --quit
    if($LASTEXITCODE -ne 0){throw "Import failed: $LASTEXITCODE"}
    $exportMode=if($ReleaseTemplate){'--export-release'}else{'--export-debug'}
    & $editor --headless --path $projectDir $exportMode 'NVIDIA PT local' "$target\ChemLab-PT.exe"
    if($LASTEXITCODE -ne 0){throw "Export failed: $LASTEXITCODE"}
} finally {
    [IO.File]::WriteAllText($cfg,$old)
    [IO.File]::WriteAllText($project,$orig)
}
foreach($file in $sdkFiles){Copy-Item -LiteralPath $file.FullName -Destination $target -Force}
Write-Output "Exported isolated NVIDIA prototype: $target\ChemLab-PT.exe"
