# Experimental NVIDIA Godot path tracing

This **optional isolated desktop experiment** keeps the ordinary Godot build and ChemLab RTX/Web releases unchanged. The source branch is `local/nvidia-pt-prototype`, based on `312626e`.

## Reproducible upstream

- Official [NVIDIA-RTX/godot](https://github.com/NVIDIA-RTX/godot) branch `nvidia-pt-dlss-dev`, pinned commit `1dd330f7a56c2106ddbed10b6f7fa7e39e177572`. Its `version.py` says Godot 4.8 beta; this is **not** our stable 4.8 binary.
- Matching [NVIDIA Streamline v2.10.0](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0) SDK zip SHA-256 `b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0` (matches GitHub release digest). All 16 release x64 DLLs were verified with valid NVIDIA Authenticode signatures. Do not copy SDK DLLs into the stock engine directory or redistribute without reviewing the included licenses.
- MSVC 14.3, Windows SDK 10.0.26100.0, Python 3.13 (isolated venv), SCons 4.11.1, zstandard. Build on Windows from the fork root:

```powershell
scons platform=windows target=template_debug arch=x86_64 use_streamline=yes use_aftermath=no accesskit=no d3d12=no angle=no sdl=no debug_symbols=no optimize=speed -j6
```

This produces a standalone Vulkan debug game template (no editor). Use installed stock 4.8 to import the isolated project first and copy the matching ChemLab native Rust bridge into `game/bin`. Copy the official Streamline SDK `bin/x64` release DLLs/licenses beside the fork executable. Preserve both upstream source and SDK hashes. No NVIDIA driver or system Godot replacement is needed.

## Launch

```powershell
# Explicitly pass the isolated NVIDIA fork executable; preserve stock executable.
.\tools\launch_nvidia_pt.ps1 -Engine 'C:\path\to\NVIDIA\godot.windows.template_debug.x86_64.exe'
```

The launcher starts the thin-film experiment and uses an isolated `user://` directory. Add `-Foam` or `-Soap` to select the corresponding scene. In Settings, swap between ordinary hardware RTX and native Path Tracing. Existing quality presets select 1/2/4/8 spp and 3/4/6/8 bounces for native PT. DLSS offers Native/Quality/Balanced/Performance using conventional render ratios (the engine maps to valid Streamline modes); Ray Reconstruction is optional only with DLSS selected and supported. No frame generation mode is enabled. In project code all NVIDIA-only methods/enums are resolved dynamically, and Streamline's own `get_capability` gates each feature. Stock Godot cannot accidentally enable PT or DLSS. Native PT restores original camera layers and disables our compositor before activation; switching off restores the original RTX renderer.

## What the experiment means

The fork provides multi-bounce path-traced lighting, material evaluation, explicit transparent surface peeling and built-in DLSS. **It does not automatically reproduce the custom ChemLab dielectric and liquid optics.** The pinned fork's `scene_raytracing_raygen.glsl` explicitly documents that transparency peels do not refract. Our existing custom engine models glass/foam/film refraction separately; the native PT mode therefore remains experimental rather than replacing it. The complex screen-texture shaders and custom metadata (water volume, iridescence, foam cell field) need material-by-material visual validation. Do not call this mode visually equivalent or a full physically exact glass path tracer.

`LAB_PT_CAPABILITIES` reports fork API, RT device, Streamline SR and RR support independently. `LAB_PT_CONFIG` logs requested settings, not proof the upscaler has executed; `LAB_PT_STATS` reports native engine TLAS geometry count and FPS, and only calls PT geometry submitted when TLAS count > 0. Inspect Streamline runtime errors and actual images before claiming DLSS/RR active or improved quality.

## Verification

Stock Godot 4.8 import plus headless `--nvidia-pt-preview --thin-film-preview` smoke passed, with API=false, SR/RR=false, no engine exception. Native fork build/runtime status is separate; don't mistake stock smoke for native graphics validation. Compare identical scene and settings at native resolution in the current RTX implementation and optional path tracer while observing reflections, liquid transmission, glass, foam, readable controls and dynamic animation. Report FPS and the exact device only from real rendering runs.
