param()
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')
$godot = Get-ChildItem "$env:LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine*/Godot*console.exe" | Select-Object -First 1 -ExpandProperty FullName
if (!$godot) { throw "Install Godot 4.8 via WinGet first." }
$emsdk = Join-Path (Get-Location) 'target/web-tools/emsdk'
if (!(Test-Path "$emsdk/emsdk_env.ps1")) { throw "Install and activate emsdk 6.0.12 in target/web-tools/emsdk." }
. "$emsdk/emsdk_env.ps1"
$env:GDRUST_GODOT_BIN = $godot
$env:RUSTFLAGS = '-C link-args=-sSIDE_MODULE=2 -C llvm-args=-enable-emscripten-cxx-exceptions=0 -Z default-visibility=hidden -Z link-native-libraries=no -C panic=abort'
$patch = (Join-Path (Get-Location) 'target/web-tools/godot-ffi-0.5.6-wasm').Replace('\','/')
if (!(Test-Path $patch)) { throw "Prepare the wasm Variant alignment patch first (see docs/web.md)." }
$lock = [IO.File]::ReadAllBytes((Join-Path (Get-Location) 'Cargo.lock'))
try {
    $config = 'patch.crates-io.godot-ffi.path="' + $patch + '"'
    cargo +nightly --config $config build -p chemlab-godot --release -Zbuild-std --target wasm32-unknown-emscripten
    if ($LASTEXITCODE -ne 0) { throw "WASM cargo build failed" }
} finally {
    [IO.File]::WriteAllBytes((Join-Path (Get-Location) 'Cargo.lock'), $lock)
}
Copy-Item target/wasm32-unknown-emscripten/release/chemlab_godot.wasm game/bin/chemlab_godot.wasm -Force
New-Item -Type Directory -Force target/web | Out-Null
& $godot --headless --path game --editor --import --quit
if ($LASTEXITCODE -ne 0) { throw "Godot import failed" }
& $godot --headless --path game --export-release 'Web CPU' '../target/web/index.html'
if ($LASTEXITCODE -ne 0) { throw "Godot export failed" }
