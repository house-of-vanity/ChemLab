param([Parameter(Mandatory)][string]$Version, [switch]$VerifyInstall)
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
if ($Version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[A-Za-z][A-Za-z0-9]*(\.[A-Za-z0-9]+)*)?$') { throw 'Invalid version' }
$stage = (Resolve-Path target/windows-stage).Path
$dist = (Resolve-Path target/windows-release).Path
$tools = (Resolve-Path target/windows-tools).Path
$compiler = Join-Path $tools 'inno-portable'
$download = Join-Path $tools 'inno-7.1.1.exe'
$expected = '8a5a6711c3766a6e5fb74f280ba0e3551e719ce94538d901fdbd1f8f9920b3f0'
if (!(Test-Path $download) -or (Get-FileHash $download -Algorithm SHA256).Hash -ne $expected) {
    Invoke-WebRequest -Uri 'https://github.com/jrsoftware/issrc/releases/download/is-7_1_1/innosetup-7.1.1-x64.exe' -OutFile $download
}
if ((Get-FileHash $download -Algorithm SHA256).Hash -ne $expected) { throw 'Inno compiler checksum mismatch' }
$proc = Start-Process $download -ArgumentList "/PORTABLE=1 /CURRENTUSER /VERYSILENT /NOICONS /SUPPRESSMSGBOXES /NORESTART /DIR=`"$compiler`"" -Wait -PassThru -WindowStyle Hidden
if ($proc.ExitCode -ne 0) { throw "Cannot prepare Inno compiler: $($proc.ExitCode)" }
& (Join-Path $compiler 'ISCC.exe') "/DAppVersion=$Version" "/DSourceDir=$stage" "/O$dist" (Join-Path $PSScriptRoot 'chemlab.iss')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed' }
$installer = Join-Path $dist "chemlab-setup-$Version-x86_64.exe"
if (!(Test-Path $installer)) { throw 'Missing installer' }
# On fresh CI runner, exercise silent install/uninstall and compare payload bytes.
if ($VerifyInstall) {
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Installer smoke test is restricted to disposable GitHub runner' }
$installTest = Join-Path $tools 'installer-test'
if (Test-Path $installTest) { throw 'Installer test target already exists' }
$proc = Start-Process $installer -ArgumentList "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR=`"$installTest`"" -Wait -PassThru -WindowStyle Hidden
if ($proc.ExitCode -ne 0) { throw "Silent install failed: $($proc.ExitCode)" }
try {
    foreach ($f in (Get-ChildItem -LiteralPath $stage -File -Recurse)) {
        $relative = $f.FullName.Substring($stage.Length + 1)
        $installed = Join-Path $installTest $relative
        if (!(Test-Path -LiteralPath $installed) -or (Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath $f.FullName).Hash) {
            throw "Installer payload mismatch: $relative"
        }
    }
} finally {
    $uninstaller = Join-Path $installTest 'unins000.exe'
    if (Test-Path $uninstaller) {
        $proc = Start-Process $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru -WindowStyle Hidden
        if ($proc.ExitCode -ne 0) { throw "Uninstall check failed: $($proc.ExitCode)" }
    }
}
}
$assets = @(Get-ChildItem -LiteralPath $dist -File | Where-Object Name -ne 'SHA256SUMS' | Sort-Object Name)
$lines = $assets | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + $_.Name }
# Explicit LF for sha256sum on Linux.
[IO.File]::WriteAllText((Join-Path $dist 'SHA256SUMS'), (($lines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
