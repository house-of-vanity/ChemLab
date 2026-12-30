param(
    [string]$Engine,
    [switch]$Foam,
    [switch]$Soap,
    [switch]$Smoke
)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
if (-not $Engine) { $Engine=Join-Path $root 'target/nvidia-pt/ChemLab-PT.exe' }
$exe=(Resolve-Path -LiteralPath $Engine).Path
if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Packaged engine executable not found.' }
if ($Foam -and $Soap) { throw 'Choose only one experiment.' }
$dir=Split-Path -Parent $exe
if (-not (Test-Path -LiteralPath (Join-Path $dir 'ChemLab-PT.pck'))) { throw 'Missing exported ChemLab-PT.pck; run export_nvidia_pt.ps1 first.' }
$preset=if ($Foam) {'--foam-preview'} elseif ($Soap) {'--soap-preview'} else {'--thin-film-preview'}
$argsList=@('--rendering-method','forward_plus','--rendering-driver','vulkan','--resolution','1280x800','--',$preset,'--nvidia-pt-preview')
if ($Smoke) { $argsList+='--nvidia-pt-smoke' }
# Export template disables project path overrides deliberately. Run from the
# packaged folder containing the PCK, GDExtension and signed NVIDIA SDK DLLs.
Push-Location -LiteralPath $dir
try { & $exe @argsList; $rc=$LASTEXITCODE } finally { Pop-Location }
exit $rc
