<# Rebuild the pinned NVIDIA Godot fork from public upstream plus tracked ChemLab patch.
   Local candidate/preflight builds are permitted; publication requires an approved lock. #>
param([switch]$AllowCandidate, [switch]$EngineOnly)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
$lockPath = Join-Path $PSScriptRoot 'nvidia-engine-lock.json'
$lock = Get-Content -LiteralPath $lockPath -Raw | ConvertFrom-Json
if (!$AllowCandidate -and ($lock.status -ne 'release-approved' -or !$lock.installer_license_approved -or !$lock.approval_reference)) {
    throw 'NVIDIA renderer and license gates not approved'
}
if ($lock.upstream -ne 'https://github.com/NVIDIA-RTX/godot.git' -or $lock.upstream_commit -notmatch '^[a-f0-9]{40}$' -or $lock.tree -notmatch '^[a-f0-9]{40}$' -or $lock.patch_sha256 -notmatch '^[a-f0-9]{64}$') {
    throw 'Incomplete or invalid pinned engine inputs'
}
if ($lock.target -notin @('template_debug','template_release')) { throw 'Invalid engine build profile' }
if ($lock.streamline_url -ne 'https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.10.0/streamline-sdk-v2.10.0.zip' -or $lock.streamline_sha256 -ne 'b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0') {
    throw 'Streamline SDK version/hash unexpectedly changed; audit before release'
}
$patch = Join-Path $PSScriptRoot 'nvidia-engine.patch'
if ((Get-FileHash -LiteralPath $patch -Algorithm SHA256).Hash -ne $lock.patch_sha256) { throw 'Pinned NVIDIA engine patch hash mismatch' }
$work = Join-Path $root 'target/nvidia-build'
$engine = Join-Path $work 'engine'
$sdk = Join-Path $work 'sdk'
$download = Join-Path $work 'streamline-2.10.0.zip'
if ((Test-Path $engine) -or (Test-Path $sdk)) { throw 'Use a fresh NVIDIA build directory' }
New-Item -ItemType Directory -Force $work,$engine,$sdk | Out-Null
function Check-Exit([string]$Action) {
  if ($LASTEXITCODE -ne 0) { throw "$Action failed (exit $LASTEXITCODE)" }
}
& git -C $engine init
Check-Exit 'Initialize public NVIDIA engine checkout'
& git -C $engine config core.autocrlf false
Check-Exit 'Fix engine checkout line endings'
& git -C $engine -c advice.detachedHead=false fetch --depth 1 $lock.upstream $lock.upstream_commit
Check-Exit 'Fetch exact public NVIDIA engine commit'
& git -C $engine -c advice.detachedHead=false checkout --detach FETCH_HEAD
Check-Exit 'Checkout NVIDIA upstream'
$actual = (& git -C $engine rev-parse HEAD | Out-String).Trim()
Check-Exit 'Verify NVIDIA upstream SHA'
if ($actual -ne $lock.upstream_commit) { throw "Unexpected engine source $actual" }
& git -C $engine apply --check $patch
Check-Exit 'Check exact ChemLab patch'
& git -C $engine apply $patch
Check-Exit 'Apply exact ChemLab patch'
& git -C $engine add -A
Check-Exit 'Stage patched engine tree for verification'
$actualTree = (& git -C $engine write-tree | Out-String).Trim()
Check-Exit 'Compute patched engine tree'
if ($actualTree -ne $lock.tree) { throw "Patched engine tree mismatch: $actualTree" }

if (!$EngineOnly) {
if (!(Test-Path $download) -or (Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ne $lock.streamline_sha256) {
    & curl.exe --fail --location --retry 3 --show-error --output $download $lock.streamline_url
    Check-Exit 'Download official Streamline SDK'
}
if ((Get-FileHash -LiteralPath $download -Algorithm SHA256).Hash -ne $lock.streamline_sha256) { throw 'Streamline archive SHA256 mismatch' }
# Only local build/notice files are extracted. Never publish the SDK archive or development binaries.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($download)
try {
    foreach ($filename in @($lock.streamline_runtime) + @('nvngx_dlss.license.txt')) {
        if ($filename -notmatch '^[A-Za-z0-9_.-]+$') { throw "Invalid Streamline runtime filename $filename" }
        $entry = @($zip.Entries | Where-Object { $_.FullName.Replace('\','/') -eq "bin/x64/$filename" })
        if ($entry.Count -ne 1) { throw "Missing unique release SDK entry $filename" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0], (Join-Path $sdk $filename), $false)
        if ($filename -like '*.dll') {
            $sig = Get-AuthenticodeSignature -LiteralPath (Join-Path $sdk $filename)
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'NVIDIA Corporation') { throw "Invalid NVIDIA signature: $filename" }
        }
    }
    foreach ($name in @('license.txt','3rd-party-licenses.md')) {
        $entry = @($zip.Entries | Where-Object { $_.FullName -eq $name })
        if ($entry.Count -ne 1) { throw "Missing unique SDK notice: $name" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0], (Join-Path $sdk $name), $false)
    }
} finally { $zip.Dispose() }
}
# Public pinned source contains its matching Streamline headers; no proprietary SDK libraries are linked in the engine build.
if ($lock.scons -ne '4.11.1' -or $lock.scons_sha256 -notmatch '^[a-f0-9]{64}$') { throw 'Unexpected build tool version/hash' }
$requirements = Join-Path $work 'scons-requirements.txt'
"scons==$($lock.scons) --hash=sha256:$($lock.scons_sha256)" | Set-Content -Encoding ascii $requirements
# Godot's pinned generator requires zstandard before Python 3.14; match the
# locally verified engine toolchain and restrict to audited Windows wheels.
$pyMinor = (& python -c 'import sys; print(sys.version_info.minor)' | Out-String).Trim()
Check-Exit 'Determine Python generator runtime'
if ([int]$pyMinor -lt 14) {
    if ([int]$pyMinor -notin @(12,13) -or $lock.zstandard -ne '0.26.0' -or @($lock.zstandard_sha256).Count -ne 2) { throw 'Require audited Python 3.12/3.13 zstandard wheel, or Python 3.14+' }
    $hashes = ($lock.zstandard_sha256 | ForEach-Object { '--hash=sha256:' + $_ }) -join ' '
    "zstandard==$($lock.zstandard) $hashes" | Add-Content -Encoding ascii $requirements
}
& python -m pip install --disable-pip-version-check --no-deps --force-reinstall --require-hashes -r $requirements
Check-Exit 'Pinned SCons install'
$jobs = [Math]::Max(1,[Math]::Min(6,[int]$env:NUMBER_OF_PROCESSORS))
Push-Location $engine
try {
    & python -m SCons platform=windows "target=$($lock.target)" arch=x86_64 use_streamline=yes use_aftermath=no accesskit=no d3d12=no angle=no sdl=no debug_symbols=no optimize=speed "-j$jobs"
    Check-Exit 'Build NVIDIA fork template from pinned source'
} finally { Pop-Location }
$template = Join-Path $engine "bin/godot.windows.$($lock.target).x86_64.exe"
if (!(Test-Path -LiteralPath $template -PathType Leaf)) { throw 'NVIDIA Windows template missing' }
$console = Join-Path $engine "bin/godot.windows.$($lock.target).x86_64.console.exe"
if (!(Test-Path -LiteralPath $console -PathType Leaf)) { throw 'NVIDIA Windows console template missing' }
$version = (& $console --version | Out-String).Trim()
Check-Exit 'Report built NVIDIA engine version'
@{upstream=$lock.upstream_commit;tree=$lock.tree;patch_sha256=$lock.patch_sha256;template_sha256=(Get-FileHash -LiteralPath $template -Algorithm SHA256).Hash.ToLowerInvariant();engine_version=$version;target=$lock.target;streamline_sha256=$lock.streamline_sha256;sdk_verified=(-not $EngineOnly);scons=$lock.scons} | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $work 'engine-build.json')
Write-Host "Verified fork engine tree $actualTree, built $template"

