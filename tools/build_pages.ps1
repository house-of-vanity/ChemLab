<#
Reproducible Windows Pages build; use defaults on GitHub Actions.
Local development may point at existing matching Godot/emsdk installations.
No remote publication occurs here.
#>
param(
  [string]$Godot = '',
  [string]$Emsdk = '',
  [string]$NativeToolchain = '1.100.0',
  [string]$WasmToolchain = 'nightly-2026-12-27',
  [switch]$UseInstalledRust
)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
$tools = Join-Path $root 'target/web-tools'
New-Item -ItemType Directory -Force $tools | Out-Null
$env:CARGO_TARGET_DIR = Join-Path $root 'target'

function Check-Exit([string]$Action) {
    if ($LASTEXITCODE -ne 0) { throw "$Action failed (exit $LASTEXITCODE)" }
}
function Verify-Hash([string]$Path,[string]$Expected) {
    return (Test-Path -LiteralPath $Path -PathType Leaf) -and
        ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Expected)
}
function Download-Verified([string]$Url,[string]$Path,[string]$Expected) {
    if (!(Verify-Hash $Path $Expected)) {
        & curl.exe --fail --location --retry 3 --show-error --output $Path $Url
        Check-Exit "Download $Url"
    }
    if (!(Verify-Hash $Path $Expected)) { throw "SHA256 mismatch: $Path" }
}

# Official immutable release assets (GitHub release API sha256 digest).
$release = 'https://github.com/godotengine/godot-builds/releases/download/4.8-stable'
$engineDigest = 'a7e86c1dcbf8a1846f5f26c3d35a2bdd222459b5fc74c52f13f4422941e38001'
$archiveDigest = 'b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78'
$templates = [ordered]@{
    'web_dlink_nothreads_debug.zip' = '09b1f2f8c351eee4d343b551335e9ef293cf47a32dc14d801ab0b9383158e2a9'
    'web_dlink_nothreads_release.zip' = '24dd29952a65a6d5f10991d51f097b66fe6712de2f8078baae234437cf81b745'
}
if (!$Godot) {
    $zip = Join-Path $tools 'Godot_v4.8-stable_win64.exe.zip'
    Download-Verified "$release/Godot_v4.8-stable_win64.exe.zip" $zip $engineDigest
    $engineDir = Join-Path $tools 'godot-4.8'
    Expand-Archive -LiteralPath $zip -DestinationPath $engineDir -Force
    $Godot = (Get-ChildItem -LiteralPath $engineDir -Recurse -Filter '*console.exe' |
        Select-Object -First 1).FullName
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$version = (& $Godot --version | Out-String).Trim()
Check-Exit 'Godot version'
if ($version -notmatch '^4\.8\.stable\.official\b') { throw "Expected official Godot 4.8 stable, got $version" }

# The two stock extension-enabled non-threaded templates are the only required
# templates. Prefer the already-verified range extractor; use the full signed
# release digest fallback when a CDN does not honor Range requests.
$installDir = Join-Path $env:APPDATA 'Godot/export_templates/4.8.stable'
New-Item -ItemType Directory -Force $installDir | Out-Null
$downloadDir = Join-Path $tools 'templates'
New-Item -ItemType Directory -Force $downloadDir | Out-Null
$missing = @($templates.Keys | Where-Object { !(Verify-Hash (Join-Path $installDir $_) $templates[$_]) })
if ($missing.Count -gt 0) {
    & python tools/fetch_web_templates.py
    $rangeOK = ($LASTEXITCODE -eq 0)
    foreach ($name in $templates.Keys) {
        if (!(Verify-Hash (Join-Path $downloadDir $name) $templates[$name])) { $rangeOK = $false }
    }
    if (!$rangeOK) {
        $tpz = Join-Path $tools 'Godot_v4.8-stable_export_templates.tpz'
        Download-Verified "$release/Godot_v4.8-stable_export_templates.tpz" $tpz $archiveDigest
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $archive = [IO.Compression.ZipFile]::OpenRead($tpz)
        try {
            foreach ($name in $templates.Keys) {
                $entry = @($archive.Entries | Where-Object { $_.Name -eq $name })
                if ($entry.Count -ne 1) { throw "Expected one official template: $name" }
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0], (Join-Path $downloadDir $name), $true)
            }
        } finally { $archive.Dispose() }
    }
    foreach ($name in $templates.Keys) {
        $src = Join-Path $downloadDir $name
        if (!(Verify-Hash $src $templates[$name])) { throw "Template SHA256 mismatch: $name" }
        Copy-Item -LiteralPath $src -Destination (Join-Path $installDir $name) -Force
    }
}

# Build exact tagged dependency graph with normal native edition first so Godot's
# headless editor can import the project on Windows. The native DLL is not in
# the published Web artifact.
if (!$UseInstalledRust) {
    & rustup toolchain install $NativeToolchain --profile minimal
    Check-Exit 'Native Rust setup'
    & rustup toolchain install $WasmToolchain --profile minimal --component rust-src --target wasm32-unknown-emscripten
    Check-Exit 'WASM Rust setup'
}
& cargo "+$NativeToolchain" build -p chemlab-godot --release --locked
Check-Exit 'Native helper build'
Copy-Item -LiteralPath target/release/chemlab_godot.dll -Destination game/bin/chemlab_godot.dll -Force

if (!$Emsdk) {
    $Emsdk = Join-Path $tools 'emsdk'
    if (!(Test-Path (Join-Path $Emsdk 'emsdk.ps1'))) {
        & git clone --depth 1 --branch 6.0.12 https://github.com/emscripten-core/emsdk.git $Emsdk
        Check-Exit 'Fetch emsdk'
    }
    $sdkCommit = (& git -C $Emsdk rev-parse HEAD | Out-String).Trim()
    Check-Exit 'Verify emsdk'
    if ($sdkCommit -ne '35ff8a6d150541276abbc6bae512ca90bcfbe220') { throw "Unexpected emsdk commit $sdkCommit" }
    & (Join-Path $Emsdk 'emsdk.ps1') install 6.0.12
    Check-Exit 'Install emsdk'
    & (Join-Path $Emsdk 'emsdk.ps1') activate 6.0.12
    Check-Exit 'Activate emsdk'
}
$Emsdk = (Resolve-Path -LiteralPath $Emsdk).Path
. (Join-Path $Emsdk 'emsdk_env.ps1')
$emVersion = (& emcc --version | Out-String)
Check-Exit 'Emscripten version'
if ($emVersion -notmatch '\b6\.0\.12\b') { throw "Expected Emscripten 6.0.12, got $emVersion" }

# Existing audited wasm32 Variant alignment patch. Copy the exact locked crate
# into the ignored build directory rather than changing the registry globally.
$metadata = (& cargo "+$NativeToolchain" metadata --locked --format-version 1 | Out-String | ConvertFrom-Json)
Check-Exit 'Cargo metadata'
$ffi = @($metadata.packages | Where-Object { $_.name -eq 'godot-ffi' -and $_.version -eq '0.5.6' })
if ($ffi.Count -ne 1) { throw 'Expected exactly one locked godot-ffi 0.5.6' }
$patchDir = Join-Path $tools 'godot-ffi-0.5.6-wasm'
$patchFile = Join-Path $root 'tools/godot-ffi-wasm-variant.patch'
if (!(Test-Path (Join-Path $patchDir 'Cargo.toml'))) {
    Copy-Item -LiteralPath (Split-Path -Parent $ffi[0].manifest_path) -Destination $patchDir -Recurse
    & git -C $patchDir apply --ignore-whitespace $patchFile
    Check-Exit 'Prepare Variant alignment patch'
} else {
    & git -C $patchDir apply --reverse --check --ignore-whitespace $patchFile
    Check-Exit 'Verify existing Variant alignment patch'
}

$env:GDRUST_GODOT_BIN = $Godot
$env:RUSTFLAGS = '-C link-args=-sSIDE_MODULE=2 -C llvm-args=-enable-emscripten-cxx-exceptions=0 -Z default-visibility=hidden -Z link-native-libraries=no -C panic=abort'
$lockPath = Join-Path $root 'Cargo.lock'
$lock = [IO.File]::ReadAllBytes($lockPath)
try {
    $config = 'patch.crates-io.godot-ffi.path="' + $patchDir.Replace('\','/') + '"'
    & cargo "+$WasmToolchain" --config $config build -p chemlab-godot --release -Zbuild-std --target wasm32-unknown-emscripten
    Check-Exit 'Web Rust GDExtension'
} finally {
    [IO.File]::WriteAllBytes($lockPath, $lock)
}
Copy-Item -LiteralPath target/wasm32-unknown-emscripten/release/chemlab_godot.wasm -Destination game/bin/chemlab_godot.wasm -Force

# Use a clean export directory; do not delete any user-owned files.
# Fresh CI checkout has no target/web. A local existing output is intentionally
# rejected to avoid accidentally including stale assets in the Pages artifact.
if (Test-Path 'target/web') { throw 'target/web already exists. Use a fresh worktree or move the old export aside before publishing.' }
New-Item -ItemType Directory target/web | Out-Null
& $Godot --headless --path game --editor --import --quit
Check-Exit 'Godot import'
& $Godot --headless --path game --export-release 'Web CPU' '../target/web/index.html'
Check-Exit 'Godot Web export'

if (!(Test-Path 'target/web/index.html')) { throw 'Web export did not create index.html' }
$html = Get-Content 'target/web/index.html' -Raw
if ($html -notmatch 'GODOT_THREADS_ENABLED\s*=\s*false') { throw 'Web export must be single-threaded for Pages' }
if (Get-ChildItem -LiteralPath target/web -Filter '*service*worker*') { throw 'Unexpected service worker in Web export' }
# Current Chrome installability requires a web manifest/icons, not a service
# worker. Copy immutable shell support files next to index.html at the repo path.
foreach ($name in @('manifest.webmanifest','chemlab-install.js','chemlab-icon-192.png','chemlab-icon-512.png')) {
    Copy-Item -LiteralPath (Join-Path 'tools/web_install' $name) -Destination (Join-Path 'target/web' $name)
}
$metadataPath = Join-Path $tools 'cargo-metadata.json'
$metadata | ConvertTo-Json -Depth 100 | Set-Content -Encoding utf8 $metadataPath
& python tools/stage_web_notices.py target/web $metadataPath $patchDir
Check-Exit 'Stage third-party license notices'
# Public immutable source/version marker, verified against the running WASM below.
$v = [regex]::Match((Get-Content 'crates/godot_bridge/Cargo.toml' -Raw),'(?m)^version\s*=\s*"([^"]+)"\s*$').Groups[1].Value
if (!$v) { throw 'Web version unavailable from Cargo' }
if ($env:GITHUB_REF_TYPE -eq 'tag' -and $env:GITHUB_REF_NAME -ne "v$v") { throw 'Web release tag/version mismatch' }
$revision = (& git rev-parse HEAD | Out-String).Trim()
Check-Exit 'Web source revision'
@{version=$v;commit=$revision;engine=$version;renderer='stock Godot Compatibility WebGL 2'} | ConvertTo-Json | Set-Content -Encoding utf8 'target/web/build.json'
Write-Host 'Pages export ready at target/web; verify with python tools/smoke_pages.py target/web'
