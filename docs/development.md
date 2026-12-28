# Developing ChemLab

The unified Sandbox editor is the entry point on native desktop and web. Choose Free lab to assemble a new environment or an example from the preset menu. Every example is an editable starting state for the same SandboxWorld solver, not a separate experiment scene.

## Run locally

On Windows:

- `./build.ps1` builds the Rust Godot extension.
- `./run.ps1` opens the editor with Forward+ graphics.
- `./run.ps1 -Cpu` selects the Compatibility graphics renderer.
- `Start-ChemLab.cmd` is also available.

The current Sandbox solver is CPU-based on desktop and web; renderer selection is not a simulation backend selection. See [web build instructions](web.md) for the WASM export and local preview and [publishing](pages.md) for version-tagged GitHub Pages builds.

## Source and validation

- `game/sandbox.tscn` and `game/sandbox.gd`: unified editor and visualization.
- `game/sandbox_presets.gd`: declarative starting configurations and actions.
- `crates/sim`: shared Rust computational models and numerical tests (`cargo test -p chemlab-sim`).
- `crates/godot_bridge`: reusable Godot bindings.
- `game/gpu_*.gd`: reusable compute kernels for future integration; the current Sandbox does not run on these backends.

[Sandbox model](sandbox.md) · [Scientific verification](verification.md) · [GPU/CPU validation archive](compute.md) · [Rendering](lab_rendering.md) · [Web/mobile](web-mobile.md)

Earlier standalone scenes have been removed from the application. Their validated numerical models, tests, reusable compute kernels, material/chemical data and documented measurement references remain available for integration into the common engine. Historical documents may discuss the old UI. ChemLab is not a validated general-purpose chemistry or CFD prediction system; reduced-order kinetics and display colors have explicit limitations.
