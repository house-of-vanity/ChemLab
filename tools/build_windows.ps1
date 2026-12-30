<# Official native Windows release build, no publication. #>
param(
  [string]$Tag = $env:GITHUB_REF_NAME,
  [string]$Godot = '',
  [string]$NativeToolchain = '1.100.0',
  [switch]$UseInstalledRust,
  [switch]$Nvidia
)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
if ($Tag -notmatch '^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[A-Za-z][A-Za-z0-9]*(\.[A-Za-z0-9]+)*)?$' -or $Tag -like 'v-ci-*') {
    throw 'Provide an exact vMAJOR.MINOR.PATCH[-rcN] version tag.'
}
$version = $Tag.Substring(1)
foreach ($manifest in @('crates/godot_bridge/Cargo.toml','crates/sim/Cargo.toml')) {
    if ((Get-Content -LiteralPath $manifest -Raw) -notmatch ('(?m)^version\s*=\s*"' + [regex]::Escape($version) + '"\s*$')) {
        throw "$manifest version must match $Tag"
    }
}
function Check-Exit([string]$Action) {
    if ($LASTEXITCODE -ne 0) { throw "$Action failed (exit $LASTEXITCODE)" }
}
function Verify-Hash([string]$Path,[string]$Expected) {
    return (Test-Path -LiteralPath $Path -PathType Leaf) -and ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Expected)
}
function Download-Verified([string]$Url,[string]$Path,[string]$Expected) {
    if (!(Verify-Hash $Path $Expected)) {
        & curl.exe --fail --location --retry 3 --show-error --output $Path $Url
        Check-Exit "Download $Url"
    }
    if (!(Verify-Hash $Path $Expected)) { throw "SHA256 mismatch: $Path" }
}
$tools = Join-Path $root 'target/windows-tools'
$dist = Join-Path $root 'target/windows-release'
$stage = Join-Path $root 'target/windows-stage'
if ((Test-Path $dist) -or (Test-Path $stage)) { throw 'Use a fresh build directory (windows-stage and windows-release must not exist).' }
New-Item -ItemType Directory -Force $tools,$stage,$dist | Out-Null
$env:CARGO_TARGET_DIR = Join-Path $root 'target'
$release = 'https://github.com/godotengine/godot-builds/releases/download/4.8-stable'
$engineDigest = 'a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001'
$archiveDigest = 'b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78'
if (!$Godot) {
    $zip = Join-Path $tools 'Godot_v4.8-stable_win64.exe.zip'
    Download-Verified "$release/Godot_v4.8-stable_win64.exe.zip" $zip $engineDigest
    $engineDir = Join-Path $tools 'godot-4.8'
    Expand-Archive -LiteralPath $zip -DestinationPath $engineDir -Force
    $Godot = (Get-ChildItem -LiteralPath $engineDir -Recurse -Filter '*console.exe' | Select-Object -First 1).FullName
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$engineVersion = (& $Godot --version | Out-String).Trim()
Check-Exit 'Godot version'
if ($engineVersion -notmatch '^4\.8\.stable\.official\b') { throw "Expected official Godot 4.8 stable, got $engineVersion" }
# Extract the exact official stock template only for a stock desktop build.
if (!$Nvidia) {
$tpz = Join-Path $tools 'Godot_v4.8-stable_export_templates.tpz'
Download-Verified "$release/Godot_v4.8-stable_export_templates.tpz" $tpz $archiveDigest
$installDir = Join-Path $env:APPDATA 'Godot/export_templates/4.8.stable'
New-Item -ItemType Directory -Force $installDir | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($tpz)
try {
    $name = 'windows_release_x86_64.exe'
    $entry = @($archive.Entries | Where-Object { $_.Name -eq $name })
    if ($entry.Count -ne 1) { throw "Expected one official template: $name" }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0], (Join-Path $installDir $name), $true)
} finally { $archive.Dispose() }
}
if (!$UseInstalledRust) {
    & rustup toolchain install $NativeToolchain --profile minimal --component rust-docs
    Check-Exit 'Native Rust setup'
}
& cargo "+$NativeToolchain" test --locked --release -p chemlab-sim
Check-Exit 'Simulation tests'
& cargo "+$NativeToolchain" build --locked --release -p chemlab-godot
Check-Exit 'Native helper build'
Copy-Item -LiteralPath target/release/chemlab_godot.dll -Destination game/bin/chemlab_godot.dll -Force
& $Godot --headless --path game --editor --import --quit
Check-Exit 'Godot import'
$forkBuild = $null
if ($Nvidia) {
    $fork = Join-Path $root 'target/nvidia-build'
    $lock = Get-Content tools/nvidia-engine-lock.json -Raw | ConvertFrom-Json
    $forkBuild = Get-Content (Join-Path $fork 'engine-build.json') -Raw | ConvertFrom-Json
    if (!$forkBuild.sdk_verified -or $forkBuild.tree -ne $lock.tree -or $forkBuild.patch_sha256 -ne $lock.patch_sha256 -or $forkBuild.streamline_sha256 -ne $lock.streamline_sha256) { throw 'Fork build metadata differs from project lock' }
    $template = Join-Path $fork "engine/bin/godot.windows.$($lock.target).x86_64.exe"
    if ((Get-FileHash -LiteralPath $template -Algorithm SHA256).Hash -ne $forkBuild.template_sha256) { throw 'Fork template hash mismatch' }
    $cfg = Join-Path $root 'game/export_presets.cfg'
    $project = Join-Path $root 'game/project.godot'
    $old = [IO.File]::ReadAllText($cfg)
    $orig = [IO.File]::ReadAllText($project)
    $parts = [regex]::Split($old, '(?m)(?=^\[preset\.1\])')
    if ($parts.Count -ne 2 -or $parts[1] -notmatch 'name="Windows Desktop RTX"') { throw 'Expected single stock desktop export preset' }
    $desktop = $parts[1].Replace('script_export_mode=2','script_export_mode=0').Replace('custom_features=""','custom_features="chemlab_nvidia_desktop"')
    $desktop = $desktop.Replace('custom_template/debug=""','custom_template/debug="' + $template.Replace('\','/') + '"')
    $desktop = $desktop.Replace('custom_template/release=""','custom_template/release="' + $template.Replace('\','/') + '"')
    $desktop = $desktop.Replace('[preset.1.options]',"[preset.1.options]" + [Environment]::NewLine + 'application/modify_resources=false')
    # Desktop-only project settings; preserve original user directory and all shared settings.
    $settings = @(
        'streamline/streamline_log=false',
        'rendering_device/pipeline_cache/enable=true',
        'rendering_device/pipeline_cache/max_size_mb=256',
        'pathtracing/dynamic_quality_budget=false',
        'pathtracing/cache_custom_spirv=true',
        'pathtracing/max_transparency_layers=8',
        'pathtracing/max_transparency_layers_reflection=6',
        'pathtracing/max_transparency_layers_indirect=2'
    )
    $additional = @($settings | Where-Object { $key = ($_ -split '=',2)[0]; $orig -notmatch ('(?m)^' + [regex]::Escape($key) + '=') })
    try {
        [IO.File]::WriteAllText($cfg,$parts[0] + $desktop)
        [IO.File]::WriteAllText($project,$orig.Replace('[rendering]',('[rendering]' + [Environment]::NewLine + ($additional -join [Environment]::NewLine) + [Environment]::NewLine)))
        $exportSwitch = if ($lock.target -eq 'template_debug') { '--export-debug' } else { '--export-release' }
        & $Godot --headless --path game $exportSwitch 'Windows Desktop RTX' '../target/windows-stage/ChemLab.exe'
        Check-Exit 'NVIDIA fork Windows export'
        if ((Get-FileHash -LiteralPath (Join-Path $stage 'ChemLab.exe') -Algorithm SHA256).Hash -ne $forkBuild.template_sha256) { throw 'Export changed the verified engine executable bytes' }
    } finally {
        [IO.File]::WriteAllText($cfg,$old)
        [IO.File]::WriteAllText($project,$orig)
    }
    foreach ($filename in $lock.streamline_runtime) {
        Copy-Item -LiteralPath (Join-Path $fork "sdk/$filename") -Destination $stage -Force
    }
    $expected = @('chemlab_godot.dll') + @($lock.streamline_runtime)
    $actual = @(Get-ChildItem -LiteralPath $stage -File -Filter '*.dll' | Select-Object -ExpandProperty Name)
    if (Compare-Object ($expected | Sort-Object) ($actual | Sort-Object)) { throw 'Unexpected packaged DLL inventory' }
    $engineVersion = $forkBuild.engine_version
} else {
    & $Godot --headless --path game --export-release 'Windows Desktop RTX' '../target/windows-stage/ChemLab.exe'
    Check-Exit 'Stock Windows export'
}
foreach ($name in @('ChemLab.exe','ChemLab.pck','chemlab_godot.dll')) {
    $file = Join-Path $stage $name
    if (!(Test-Path -LiteralPath $file -PathType Leaf) -or (Get-Item -LiteralPath $file).Length -le 0) {
        throw "Export did not create required file $name"
    }
}
# Run an actual exported package headlessly. No GPU is assumed on GitHub runners.
$smokeData = Join-Path $tools 'smoke-user-data'
New-Item -ItemType Directory -Force (Join-Path $smokeData 'roaming'),(Join-Path $smokeData 'local') | Out-Null
$proc = Start-Process -FilePath (Join-Path $stage 'ChemLab.exe') -ArgumentList @('--headless','--quit-after','120','--log-file',('"' + (Join-Path $tools 'export-smoke.log') + '"')) -WorkingDirectory $stage -Environment @{APPDATA=(Join-Path $smokeData 'roaming');LOCALAPPDATA=(Join-Path $smokeData 'local')} -WindowStyle Hidden -PassThru
if (!$proc.WaitForExit(120000)) { $proc.Kill(); throw 'Exported package smoke test timed out' }
if ($proc.ExitCode -ne 0) { throw "Exported package exited with $($proc.ExitCode)" }
$log = Get-Content -LiteralPath (Join-Path $tools 'export-smoke.log') -Raw
if ($log -notmatch ('LAB_VERSION\s+' + [regex]::Escape($version)) -or $log -match 'SCRIPT ERROR:|Failed loading GDExtension|Cannot load library') {
    throw 'Exported package did not initialize the native bridge or had script errors'
}
$metadata = (& cargo "+$NativeToolchain" metadata --locked --format-version 1 | Out-String)
Check-Exit 'Cargo metadata'
$metadataPath = Join-Path $tools 'cargo-metadata.json'
$metadata | Set-Content -Encoding utf8 $metadataPath
$sysroot = (& rustc "+$NativeToolchain" --print sysroot | Out-String).Trim()
Check-Exit 'Rust sysroot'
& python tools/stage_windows_notices.py $stage $metadataPath (Join-Path $sysroot 'share/doc/rust/COPYRIGHT-library.html')
Check-Exit 'Stage desktop notices'
if ($Nvidia) {
    $licenses = Join-Path $stage 'licenses'
    Copy-Item -LiteralPath (Join-Path $fork 'engine/LICENSE.txt') -Destination (Join-Path $licenses 'Godot-LICENSE.txt') -Force
    Copy-Item -LiteralPath (Join-Path $fork 'engine/COPYRIGHT.txt') -Destination (Join-Path $licenses 'Godot-COPYRIGHT.txt') -Force
    Copy-Item -LiteralPath (Join-Path $fork 'engine/AUTHORS.md') -Destination (Join-Path $licenses 'Godot-AUTHORS.md') -Force
    $sdkLicense = Join-Path $fork 'sdk/nvngx_dlss.license.txt'
    if ((Get-FileHash $sdkLicense).Hash -ne (Get-FileHash 'third_party/licenses/NVIDIA-SDK-License.txt').Hash) { throw 'NVIDIA SDK license differs from source-reviewed terms' }
    Copy-Item -LiteralPath $sdkLicense -Destination (Join-Path $licenses 'NVIDIA-SDK-License.txt') -Force
    Copy-Item -LiteralPath (Join-Path $fork 'sdk/license.txt') -Destination (Join-Path $licenses 'Streamline-LICENSE.txt') -Force
    Copy-Item -LiteralPath (Join-Path $fork 'sdk/3rd-party-licenses.md') -Destination (Join-Path $licenses 'Streamline-third-party.md') -Force
    Copy-Item -LiteralPath 'docs/nvidia-runtime-terms.md' -Destination (Join-Path $licenses 'NVIDIA-runtime-terms.md') -Force
}
$sha = (& git rev-parse HEAD | Out-String).Trim()
Check-Exit 'Git revision'
$renderer = if ($Nvidia) { 'NVIDIA Godot fork / project RTX and Path Tracing (hardware dependent)' } else { 'Godot Forward+ / project RTX' }
@{version=$version; commit=$sha; engine=$engineVersion; rust=$NativeToolchain; renderer=$renderer; architecture='x86_64'; fork_build=$forkBuild} | ConvertTo-Json -Depth 6 | Set-Content -Encoding utf8 (Join-Path $stage 'build.json')
Copy-Item -LiteralPath docs/windows-package.md -Destination (Join-Path $stage 'README.md')
& python tools/pack_windows.py $stage $dist $version
Check-Exit 'Package Windows release'
Write-Host "Release staged at $dist (no publishing performed)."
