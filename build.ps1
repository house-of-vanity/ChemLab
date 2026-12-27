$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
cargo build -p chemlab-godot --release
if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}
Copy-Item target/release/chemlab_godot.dll game/bin/chemlab_godot.dll -Force
