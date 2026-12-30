param([Parameter(Mandatory)][string]$Version, [switch]$VerifyInstall, [switch]$VerifyInstallLocal, [switch]$VerifyDenialOnly, [switch]$OwnerConsentConfirmed)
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
$nvidiaLicense = Join-Path $stage 'licenses/NVIDIA-SDK-License.txt'
$hasNvidia = Test-Path -LiteralPath $nvidiaLicense -PathType Leaf
$extraDefines = @()
if ($hasNvidia) {
    # Inno recognizes Unicode license text reliably with UTF-8 BOM; preserve the
    # original audited file verbatim inside the installed package.
    $displayLicense = Join-Path $tools 'NVIDIA-license-display.txt'
    [IO.File]::WriteAllText($displayLicense,[IO.File]::ReadAllText($nvidiaLicense,[Text.UTF8Encoding]::new($false)) ,[Text.UTF8Encoding]::new($true))
    $extraDefines += "/DNvidiaLicenseFile=$displayLicense"
}
& (Join-Path $compiler 'ISCC.exe') @extraDefines "/DAppVersion=$Version" "/DSourceDir=$stage" "/O$dist" (Join-Path $PSScriptRoot 'chemlab.iss')
if ($LASTEXITCODE -ne 0) { throw 'Installer compilation failed' }
$installer = Join-Path $dist "chemlab-setup-$Version-x86_64.exe"
if (!(Test-Path $installer)) { throw 'Missing installer' }
if ($VerifyDenialOnly) {
    if (!$hasNvidia) { throw 'Denial-only check requires the NVIDIA license fixture' }
    $denyPath = Join-Path $tools 'denial-test'
    $denyKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{AA3A7758-B7EA-468C-BCBB-2BFCB05D7D57}_is1'
    if ((Test-Path -LiteralPath $denyPath) -or (Test-Path -LiteralPath $denyKey)) { throw 'Existing product or denial target, refusal to test' }
    $denyArgs = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR="{0}"' -f $denyPath
    $proc = Start-Process $installer -ArgumentList $denyArgs -Wait -PassThru -WindowStyle Hidden
    if ($proc.ExitCode -eq 0 -or (Test-Path -LiteralPath $denyPath) -or (Test-Path -LiteralPath $denyKey)) {
        throw 'NVIDIA silent setup unexpectedly accepted without explicit agreement'
    }
    Write-Host "Verified silent setup denial without license consent; exit=$($proc.ExitCode), no install."
}
# Isolated installation check: no existing product may be overwritten.
# Local invocation is explicitly opt-in, and never launches a visible application.
if ($VerifyInstall -or $VerifyInstallLocal) {
    if ($hasNvidia -and $VerifyInstallLocal -and !$OwnerConsentConfirmed) { throw "Actual local NVIDIA installation requires the owners explicit license acceptance. Use VerifyDenialOnly." }
    if ($VerifyInstall -and $env:GITHUB_ACTIONS -ne 'true') { throw 'Use VerifyInstallLocal for an authorized, isolated local test' }
    $productKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{AA3A7758-B7EA-468C-BCBB-2BFCB05D7D57}_is1'
    if (Test-Path -LiteralPath $productKey) { throw 'Existing ChemLab installation detected: refusing to alter it for test' }
    $installTest = Join-Path $tools 'installer-test'
    if (Test-Path -LiteralPath $installTest) { throw 'Installer test target already exists' }
    $silentArgs = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /NOICONS /DIR="{0}"' -f $installTest
    try {
        if ($hasNvidia) {
            # Verify denial when license is not explicitly accepted.
            $proc = Start-Process $installer -ArgumentList $silentArgs -Wait -PassThru -WindowStyle Hidden
            if ($proc.ExitCode -eq 0 -or (Test-Path -LiteralPath $productKey)) { throw 'Silent NVIDIA setup accepted without explicit agreement' }
            # Previous verified public release, exact immutable bytes.
            $old = Join-Path $tools 'chemlab-setup-0.1.0-rc15-x86_64.exe'
            $oldHash = '220e2e5bd59ef67c3fcc2ac174e0d0d82b9a36accb3604e406d1e8a355041bfe'
            if (!(Test-Path -LiteralPath $old) -or (Get-FileHash -LiteralPath $old -Algorithm SHA256).Hash -ne $oldHash) {
                & curl.exe --fail --location --retry 3 --output $old "https://github.com/house-of-vanity/ChemLab/releases/download/v0.1.0-rc15/chemlab-setup-0.1.0-rc15-x86_64.exe"
                if ($LASTEXITCODE -ne 0) { throw 'Download verified RC15 installer failed' }
            }
            if ((Get-FileHash -LiteralPath $old -Algorithm SHA256).Hash -ne $oldHash) { throw 'RC15 upgrade test installer hash mismatch' }
            $proc = Start-Process $old -ArgumentList $silentArgs -Wait -PassThru -WindowStyle Hidden
            if ($proc.ExitCode -ne 0 -or (Get-ItemProperty -LiteralPath $productKey).DisplayVersion -ne '0.1.0-rc15') { throw 'RC15 fixture install failed' }
            $previousLocation = (Get-ItemProperty -LiteralPath $productKey).InstallLocation
            # Synthetic test only. Actual WinGet deployment asks consent through package agreement
            # and supplies this custom switch; never add it to ordinary user shortcuts.
            $silentArgs += ' /ACCEPTNVIDIAEULA'
        }
        $proc = Start-Process $installer -ArgumentList $silentArgs -Wait -PassThru -WindowStyle Hidden
        if ($proc.ExitCode -ne 0) { throw "Silent install failed: $($proc.ExitCode)" }
        $entry = Get-ItemProperty -LiteralPath $productKey
        if ($entry.DisplayVersion -ne $Version) { throw 'Installed product version mismatch' }
        if ($hasNvidia -and $entry.InstallLocation -ne $previousLocation) { throw 'Upgrade changed install location' }
        $matching = @(Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall' -ErrorAction Stop | Where-Object { $_.PSChildName -eq '{AA3A7758-B7EA-468C-BCBB-2BFCB05D7D57}_is1' })
        if ($matching.Count -ne 1) { throw 'Expected one ChemLab uninstall entry' }
        foreach ($f in (Get-ChildItem -LiteralPath $stage -File -Recurse)) {
            $relative = $f.FullName.Substring($stage.Length + 1)
            $installed = Join-Path $installTest $relative
            if (!(Test-Path -LiteralPath $installed) -or (Get-FileHash -LiteralPath $installed).Hash -ne (Get-FileHash -LiteralPath $f.FullName).Hash) {
                throw "Installer payload mismatch: $relative"
            }
        }
        Write-Host "Verified installed ChemLab $Version bytes and single product entry; NVIDIA upgrade fixture=$hasNvidia"
    } finally {
        $uninstaller = Join-Path $installTest 'unins000.exe'
        if (Test-Path -LiteralPath $uninstaller) {
            $proc = Start-Process $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru -WindowStyle Hidden
            if ($proc.ExitCode -ne 0) { throw "Uninstall check failed: $($proc.ExitCode)" }
        }
        if (Test-Path -LiteralPath $productKey) { throw 'ChemLab test product entry remains after uninstall' }
    }
}
$assets = @(Get-ChildItem -LiteralPath $dist -File | Where-Object Name -ne 'SHA256SUMS' | Sort-Object Name)
$lines = $assets | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant() + '  ' + $_.Name }
# Explicit LF for sha256sum on Linux.
[IO.File]::WriteAllText((Join-Path $dist 'SHA256SUMS'), (($lines -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))
