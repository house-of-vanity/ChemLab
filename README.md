# ChemLab

ChemLab is a reduced-order educational chemical-physics sandbox. The same unified editor is the entry point on native desktop and web. Choose Free lab to assemble a new environment or an example from the preset menu. Every example is an editable starting state for the same `SandboxWorld` solver, not a separate experiment scene.

## Run

On Windows, `./build.ps1` builds the Rust Godot extension; `./run.ps1` opens the editor with Forward+ graphics. `./run.ps1 -Cpu` selects the Compatibility graphics renderer. `Start-ChemLab.cmd` is also available. The current Sandbox solver is CPU-based on both desktop and web; renderer selection is not a simulation backend selection. See [web build instructions](docs/web.md) for the WASM export and local preview.

## Publishing

For version-tagged GitHub Pages builds and setup, see [Publishing ChemLab Web](docs/pages.md).

## Architecture and validation

- `game/sandbox.tscn` and `game/sandbox.gd`: unified editor and visualization.
- `game/sandbox_presets.gd`: declarative starting configurations and actions.
- `crates/sim`: shared Rust computational models and independent numerical tests (`cargo test -p chemlab-sim`).
- `crates/godot_bridge`: reusable Godot bindings, including the Sandbox solver.
- `game/gpu_*.gd`: reusable compute kernels for future integration, not a claim that the current Sandbox runs on these backends.
- [Sandbox model and scientific limitations](docs/sandbox.md), [verification](docs/verification.md), [GPU/CPU validation archive](docs/compute.md), [rendering](docs/lab_rendering.md), [web/mobile](docs/web-mobile.md).

The earlier standalone experimental scenes and navigation have been removed from the application. Their validated numerical models, tests, reusable compute kernels, material/chemical data and documented measurement references remain available for integration into the common engine. Historical documents may discuss the old UI, without implying those scenes remain runnable. This is not a validated general-purpose chemistry or CFD prediction system; reduced-order kinetics and display colors have explicit limitations.
