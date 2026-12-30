# Experimental NVIDIA Godot path tracing

This **optional isolated desktop experiment** keeps the ordinary Godot build and ChemLab RTX/Web releases unchanged. The source branch is `local/nvidia-pt-prototype`, based on `312626e`.

## Reproducible upstream

- Official [NVIDIA-RTX/godot](https://github.com/NVIDIA-RTX/godot) branch `nvidia-pt-dlss-dev`, pinned commit `1dd330f7a56c2106ddbed10b6f7fa7e39e177572`. Its `version.py` says Godot 4.8 beta; this is **not** our stable 4.8 binary.
- Matching [NVIDIA Streamline v2.10.0](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.10.0) SDK zip SHA-256 `b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0` (matches GitHub release digest). All 16 release x64 DLLs were verified with valid NVIDIA Authenticode signatures. Do not copy SDK DLLs into the stock engine directory or redistribute without reviewing the included licenses.
- MSVC 14.3, Windows SDK 10.0.26100.0, Python 3.13 (isolated venv), SCons 4.11.1, zstandard. Build on Windows from the fork root:

```powershell
scons platform=windows target=template_debug arch=x86_64 use_streamline=yes use_aftermath=no accesskit=no d3d12=no angle=no sdl=no debug_symbols=no optimize=speed -j6
```

This build succeeded in 8m34s, producing `godot.windows.template_debug.x86_64.exe` (67.5 MB). The template disallows `--path`, so export a separate Windows PCK + executable instead, using stock Godot 4.8 editor and the compiled fork as custom debug template. Copy the matching ChemLab native Rust bridge into `game/bin`. The export helper validates official SDK release DLL signatures before staging them beside the packed executable and restores project/export config after packaging. Preserve upstream and SDK hashes. No driver or system Godot replacement is needed.

## Launch

```powershell
'# First export in the isolated worktree; preserve the stock executable.'
.\tools\export_nvidia_pt.ps1 -StockEditor 'C:\path\to\stock\godot_win64_console.exe' -ForkTemplate 'C:\path\to\NVIDIA\godot.windows.template_debug.x86_64.exe' -StreamlineReleaseBin 'C:\path\to\sdk\bin\x64'
.\tools\launch_nvidia_pt.ps1
```

The launcher starts the thin-film experiment and uses an isolated `user://` directory. Add `-Foam` or `-Soap` to select the corresponding scene. In Settings, swap between ordinary hardware RTX and native Path Tracing. Existing quality presets select 1/2/4/8 spp and 3/4/6/8 bounces for native PT. DLSS offers Native/Quality/Balanced/Performance using conventional render ratios (the engine maps to valid Streamline modes); Ray Reconstruction is optional only with DLSS selected and supported. No frame generation mode is enabled. In project code all NVIDIA-only methods/enums are resolved dynamically, and Streamline's own `get_capability` gates each feature. Stock Godot cannot accidentally enable PT or DLSS. Native PT restores original camera layers and disables our compositor before activation; switching off restores the original RTX renderer.

## What the experiment means

The fork provides multi-bounce path-traced lighting, material evaluation, explicit transparent surface peeling and built-in DLSS. **It does not automatically reproduce the custom ChemLab dielectric and liquid optics.** The pinned fork's `scene_raytracing_raygen.glsl` explicitly documents that transparency peels do not refract. Our existing custom engine models glass/foam/film refraction separately; the native PT mode therefore remains experimental rather than replacing it. The complex screen-texture shaders and custom metadata (water volume, iridescence, foam cell field) need material-by-material visual validation. Do not call this mode visually equivalent or a full physically exact glass path tracer.

`LAB_PT_CAPABILITIES` reports fork API, RT device, Streamline SR and RR support independently. `LAB_PT_CONFIG` logs requested settings, not proof the upscaler has executed; `LAB_PT_STATS` reports native engine TLAS geometry count and FPS, and only calls PT geometry submitted when TLAS count > 0. Inspect Streamline runtime errors and actual images before claiming DLSS/RR active or improved quality.

## Verification

Stock Godot 4.8 import plus headless `--nvidia-pt-preview --thin-film-preview` smoke passed, with API=false, SR/RR=false, no engine exception. The isolated fork build and packed headless startup also passed: native API=true, hardware/SR/RR=false because no rendering device exists headlessly. The pack contains the matching GDExtension, official signed SDK DLLs, and separate `user://ChemLab-NVIDIA-PT-Prototype` directory. Do not mistake either headless test for native graphics validation. Compare identical scene and settings at native resolution in the current RTX implementation and optional path tracer while observing reflections, liquid transmission, glass, foam, readable controls and dynamic animation. Report FPS and the exact device only from real rendering runs.



## Native compatibility revisions

V1 actual GPU output was invalid: upstream closest-hit shaders mapped 3D material samplers onto a 2D-only bindless table; our stock custom compositor's pipeline library also failed under this fork. V2 replaces only the fork's sandbox texture fields with a 2D sliced atlas (preserving all voxel values, explicit Z interpolation), and prevents the incompatible legacy compositor from initializing at all. The mode selector is now Raster / NVIDIA Path Tracing, not a second fake legacy RTX switch. The stock desktop executable and web branch retain the original renderer and data. A real RTX4070Ti run reported 162 native TLAS instances and no bindless, texture-type, missing-uniform or pipeline errors. The isolated fork still prints a non-fatal shader tooling warning `OpTypeForwardPointer is not supported yet.`

V3 real task-light fixtures above the bench and native premultiplied-alpha glass established visible glass/foam boundaries and bright illumination on the actual RTX4070Ti. True dielectric refraction is not yet possible in the upstream transparent peel; the compatible lit material keeps Fresnel opacity, glass specular, roughness and wet-film parameters without pretending screen pixels are transmitted rays. V4 moderates task lights (9.8 vs 12), existing lamp/fill and exposure based on the V3 rendered image.

V4 additionally uses a minimal local engine patch, `tools/nvidia-dlss-telemetry.patch` (local commit `b42b240750fda2d4ff2448df036c3d63ffb31454`, directly on pinned `1dd330f7a`); apply via `git am` on the isolated fork and rebuild with the same SCons arguments. It adds `Streamline.get_runtime_dlss_status()` / `reset_runtime_dlss_status()` and records the last successfully returned `slEvaluateFeature` mode and SR/RR state, expiring after 3s. The app describes capability, request, pending and actual evaluated mode separately. This proves an SDK evaluation returned success, not denoiser image quality, and telemetry is not included in the stock engine.

## V5 interactive quality and local non-RR fallback

The upstream renderer specializes sample/bounce flags; changing quality may temporarily rebuild material pipelines. The display reports the native pending-surface counter instead of treating shader warm-up as a completed low-quality image. All presets retain at least four bounces (Interactive 1 spp/4, Balanced 2/4, High 3/6, Ultra 4/8). Auto DLSS uses output-pixel bands to choose Quality (<1.45 M), Balanced (<2.6 M) or Performance (larger); it updates only when crossing a band, not on arbitrary FPS jitter, and actual effective SDK mode is still reported. Reduced native PT cap/rim budgets retain the existing procedural envelope and solver-driven capillary state; no change to physical chemistry or stock rendering.

The local engine patch `tools/nvidia-dlss-history-reset.patch` (051ff26 on b42b240) resets Streamline history on SR/RR/scale changes and explicit app reset requests. This addresses the upstream hardcoded reset=false path. With RR disabled, a PT-only compositor runs a genuine non-RR GPU filter after native traced color and before DLSS SR: depth-aware 5x5 filter, motion-reprojected previous filtered color/depth, disocclusion rejection, neighborhood clamp and bounded 16-frame history. It is not NRD and transparency depth carries the native dominant-peel limitation; motion artifacts and actual cleanliness require visible validation. Both compute shaders compile to SPIR-V, but dispatch/log and actual image must be checked before promising clean output. No RR label is shown when local mode is used.

Lighting is calibrated only in native PT: existing warm lamp base sits on the existing fixed 1.55-high riser, its adjustable head unchanged; local task-lights and pendant are softer, visible pink/white tube emissive values and bloom reduced separately from existing local neon wash lights. Raster/stock/Web preserve earlier materials and all lamp state is restored when native PT is disabled.
