# ChemLab repository guidance

- ChemLab is an educational, reduced-order chemical-physics sandbox. Work on the common Rust model and the unified Godot Sandbox; presets must use that model, not disconnected demonstration scenes.
- Preserve mass and energy accounting, separate numerical assumptions from presentation, and document model domains, uncertainty, sources and limitations. Do not invent rates or add hazardous real-world procedures.
- Prefer small, reusable, well-tested changes. Keep native and Web CPU behavior compatible; Web uses Godot 4.8 Compatibility/WebGL 2 and a single-threaded WASM Rust extension.
- Run `cargo test -p chemlab-sim` for physics changes; use `./build.ps1` and `./run.ps1` (Windows) for native changes, and see [docs/web.md](docs/web.md) for the web build. Verify the affected preset in the real UI.
- Read [docs/pages.md](docs/pages.md) for Web release instructions. Ordinary commits do not publish; the Pages workflow starts only for a new `v*` tag.
- If the ignored, machine-local `AGENTS.local.md` exists at the repository root, read it as additional collaboration guidance. It is not required for other contributors and must never be committed.
- For new chemical models or substances, follow [the chemistry-engine roadmap](docs/chemistry-roadmap.md): audit relevant safe educational interactions, use sourced properties and general reusable rules, mark unsupported/unknown cases, and validate both isolated and combined behavior.
