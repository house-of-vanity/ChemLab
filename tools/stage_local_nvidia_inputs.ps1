<# Internal evaluation only. Stage a renderer-agent tested local engine binary
   without rebuilding it on the user's GPU benchmark machine. No publication. #>
param(
  [Parameter(Mandatory)][string]$EngineCheckout,
  [Parameter(Mandatory)][string]$StreamlineArchive,
  [Parameter(Mandatory)][string]$VerifiedTemplateSha256,
  [string]$VerifiedTemplatePath = ""
)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$root = (Get-Location).Path
$lock = Get-Content tools/nvidia-engine-lock.json -Raw | ConvertFrom-Json
$engine = (Resolve-Path -LiteralPath $EngineCheckout).Path
$archive = (Resolve-Path -LiteralPath $StreamlineArchive).Path
$sha = (& git -C $engine rev-parse HEAD | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $sha -ne $lock.candidate_commit) { throw 'Renderer agent checkout is not the pinned tested commit' }
$tree = (& git -C $engine rev-parse 'HEAD^{tree}' | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $tree -ne $lock.tree) { throw 'Renderer agent tree differs from lock' }
& git -C $engine diff --quiet HEAD
if ($LASTEXITCODE -ne 0) { throw 'Renderer engine has uncommitted tracked changes' }
$sourceTemplate = if ($VerifiedTemplatePath) { (Resolve-Path -LiteralPath $VerifiedTemplatePath).Path } else { Join-Path $engine "bin/godot.windows.$($lock.target).x86_64.exe" }
$sourceConsole = Join-Path $engine "bin/godot.windows.$($lock.target).x86_64.console.exe"
if ((Get-FileHash -LiteralPath $sourceTemplate -Algorithm SHA256).Hash -ne $VerifiedTemplateSha256) { throw 'Engine bytes differ from renderer agent verified template' }
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $lock.streamline_sha256) { throw 'Official SDK archive digest mismatch' }
$work = Join-Path $root 'target/nvidia-build'
if (Test-Path -LiteralPath $work) { throw 'Use a fresh local internal staging directory' }
$destEngine = Join-Path $work 'engine'
$sdk = Join-Path $work 'sdk'
New-Item -ItemType Directory -Force (Join-Path $destEngine 'bin'),$sdk | Out-Null
foreach ($name in @('LICENSE.txt','COPYRIGHT.txt','AUTHORS.md')) { Copy-Item -LiteralPath (Join-Path $engine $name) -Destination $destEngine }
Copy-Item -LiteralPath $sourceTemplate -Destination (Join-Path $destEngine "bin/godot.windows.$($lock.target).x86_64.exe")
Copy-Item -LiteralPath $sourceConsole -Destination (Join-Path $destEngine 'bin')
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    foreach ($name in @($lock.streamline_runtime) + @('nvngx_dlss.license.txt','license.txt','3rd-party-licenses.md')) {
        if ($name -notmatch '^[A-Za-z0-9_.-]+$') { throw "Invalid runtime name: $name" }
        $entryPath = if ($name -in @('license.txt','3rd-party-licenses.md')) { $name } else { "bin/x64/$name" }
        $entry = @($zip.Entries | Where-Object { $_.FullName.Replace('\','/') -eq $entryPath })
        if ($entry.Count -ne 1) { throw "Unexpected SDK archive entry $entryPath" }
        $dest = Join-Path $sdk $name
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0],$dest,$false)
        if ($name -like '*.dll') {
            $sig = Get-AuthenticodeSignature -LiteralPath $dest
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'NVIDIA Corporation') { throw "Invalid NVIDIA signature: $name" }
        }
    }
} finally { $zip.Dispose() }
$destConsole = Join-Path $destEngine "bin/godot.windows.$($lock.target).x86_64.console.exe"
$version = (& $destConsole --version | Out-String).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Engine version command failed' }
if ($version -notmatch [regex]::Escape($sha.Substring(0,9))) { throw "Engine version does not identify tested local commit: $version" }
@{upstream=$lock.upstream_commit;tree=$lock.tree;patch_sha256=$lock.patch_sha256;template_sha256=$VerifiedTemplateSha256.ToLowerInvariant();engine_version=$version;target=$lock.target;streamline_sha256=$lock.streamline_sha256;sdk_verified=$true;scons=$lock.scons;internal_evaluation_only=$true} | ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $work 'engine-build.json')
Write-Host "Staged exact tested engine $version / $tree for local internal evaluation only."

