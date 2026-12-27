# Web loading and responsive controls

`LabShell` owns persistent navigation and schedules `LabAssets` scene prefetch across frames. PackedScenes retain dependencies; mesh constructors use a bounded cache of 96 immutable geometries. Shared studio lighting is reused across scenes. Never put mutable scene materials, solver state, dynamic geometry or live nodes into the shared mesh cache. The sandbox builds a complete preset first and refreshes once; the gas mesh is generated only when a diagnostic layer requires it. This keeps scene transitions independent of physics and avoids retaining old experimental state.

Legacy scenes use `LabPanelLayout`: a small dock with one scrollable control/readings drawer open at a time; portrait uses a bottom sheet, landscape a side drawer. The shared `MoleculeHover` / `MoleculeInspector` widgets use solver snapshots, not a second composition ledger. Tap selects/pins the compact summary on touch-sized layouts; Details opens the full structural inspector. Keep new composition providers based on the same contract.

## Local performance check

In instrumented Chrome headless with SwiftShader on Windows (1280×800), measured largest requestAnimationFrame gap in the first 100 callbacks after clicking a real navigation control. This is a relative comparison of two builds on the same machine, not a claim about device FPS:

| Cold switch | Before | Cached build |
| --- | ---: | ---: |
| Distill legacy | 3794 ms | 152 ms |
| Acid/base legacy | 346 ms | 164 ms |
| Crystals legacy | 1915 ms | 115 ms |
| Sandbox legacy return | 91 ms | 42 ms |
| Sandbox Water distillation preset | 1879 ms | 67 ms |

Warm legacy switches were ~36–139 ms on cached build. `LAB_SWITCH` / `LAB_PRESET` logs provide native scene/preset construction timings separately from browser frame gaps. Verified responsive layouts in actual Chrome touch emulation at 390×844 portrait and 844×390 landscape, not physical iOS hardware. Native and WASM simulation remain separate builds of the same solver.
