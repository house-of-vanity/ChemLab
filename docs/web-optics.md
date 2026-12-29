# Shared optical materials & Compatibility quality

ChemLab uses one simulation and scene. Desktop Forward+/RTX and the current Godot WebGL 2/Compatibility renderer share the same actual vessel meshes, optical data and shader material instances. The latter offers two quality levels:

* **Enhanced optics** (default on Compatibility): single opaque scene-color lookup in each glass/liquid fragment, bounded Snell/Fresnel displacement, Beer-Lambert single-scattering/transmission based on the displayed path, procedural highlights and a cheap bench-only projected transmission footprint (one reusable plane per eligible vessel, updated at 10 Hz). No recursive or hardware rays. No per-frame cubemap capture or second full-scene render.
* **Internal comparison only:** previous transparent composition is accessible via native `-- --web-optics-lite` for developer benchmarks. Public Web always uses Enhanced optics, regardless of earlier preferences; there is no user-facing quality toggle.

## Adding physical material data

`lab_optical_profiles.gd` returns source-linked IOR references, scene-scaled particulate extinction and the existing optical transmission tint (an illustrative RGB approximation, not a measured absorption spectrum). `sandbox.gd` delivers these to material uniforms `liquid_ior`, `optical_tint`, `volume_scattering`, and `liquid_roughness` alongside actual fill/field data. Glass receives `ior`, `optical_glass_tint`, `glass_roughness`, and wall/condensation parameters via `lab_render_room.glass`. RTX reads those same material descriptor uniforms. `base_tint` stays a display/diagnostic parameter; don't add a renderer-specific table of chemical colors or invent optical constants. Diagnostic layer colors remain separate from the ordinary optical evaluation. Static decorative fluids have optical descriptors too and use the same shader family, but they are not simulation vessels.

`lab_glass_common.gdshaderinc` shares surface material parameters and wall/condensation geometry math across desktop, lite and enhanced glass shaders. The liquid include shares its chemistry field and fluorescence contribution, physical meniscus switch, normal and motion calculation across both variants. Hybrid refraction can only sample **opaque** scene color (other transparent objects, recursion and off-screen refractions are absent). Below the actual fill line glass does not cover liquid with the background. The projected footprint is a soft bounded cylinder-chord estimate using actual material extinction, IOR and actual visible lamp/window source, not full multiple scattering, contact-angle physics, or true caustics; occlusion by ordinary geometry remains raster depth/shadows. It is skipped in lite mode and all RTX scenes.

## Local verification (2026-12-29)

Isolated Windows Godot 4.8 Compatibility fixture on the RTX 4070 Ti, paused simulation, 1280×800, same six-station close-up: old baseline 161.0 FPS vs enhanced 162.6 FPS (short samples; effectively within noise, not a guarantee). At 844×390 enhanced 162.7 FPS. Verified screenshots with clearer neutral water and shaded cloudy suspension; the remaining appearance gap reflects raster transparency and tone mapping, not different physical materials. The actual settings control toggled shader resources in-place: unchanged 120 mL liquid inventory and IOR 1.333, without a reload. These are desktop OpenGL Compatibility measurements; do not infer phone GPU or WebGL performance.

The actual WebGL export was also opened in headless Chrome at 1280×800 and Android-emulated 390×844. Both logged `LAB_WEB_READY` with no console/page errors. This isolated fixture used the previously validated WASM solver and the updated rendering assets (turbidity scene), not the final RC9 chemistry build. Full latest WASM export/deployment still belongs to the release CI.

A real browser interaction then clicked Add chalk, opened Settings, toggled Enhanced optics off and on while the two-vessel simulation was paused. Screenshots showed both visual modes; no page/console errors. Short requestAnimationFrame cadence on ANGLE/D3D11 NVIDIA RTX 4070 Ti at 1280×800: 33.8 enhanced → 41.6 lite → 34.3 enhanced FPS (about 18% lower browser cadence for enhanced in this specific fixture). This is not a phone benchmark; the earlier comparison mode is now internal only.

General transparent casts use cached alpha-hashed shadow-only proxies of the shared glass/liquid meshes. This covers empty vessels, condenser jackets, tubes and decorative glass and can land on all raster shadow receivers. Glass uses per-interface Fresnel and tint loss; liquid opacity approximates material extinction over a bounded chord. The original bench projection remains a subtle color/caustic supplement, not the sole shadow mechanism. RTX continues to integrate transmission along actual ray paths.

### Shallow deposits and shared optical thickness

The local shallow-film mesh uses the existing solver volume, current wall-contact
profile and viscosity. Incoming link flow contributes a footprint aligned with
the actual inlet; unresolved azimuthal wall condensation is represented by four
deterministic sectors. There is no separate chemical inventory. Direct additions
without a spatially resolved inlet use the center. A bounded 12-ring/40-sector
mesh combines compact height kernels, normalizes their integrated volume, and
blends to the normal fill/meniscus mesh as the floor wets. The cap-contact-angle
scale and capillary-length film threshold are visual estimates; the weak
capillary/viscous relaxation is Tanner-inspired, not fitted dynamic wetting
kinetics. Unregistered wetting pairs use a generic visual fallback rather than
pretending to have measured contact angles or surface tension.

References: [Chebbi and Selim, capillary spreading](https://doi.org/10.1006/jcis.1997.5136);
[experimental and theoretical wetting review](https://fys.kuleuven.be/itf/groups/joi/papers/wetting-and-spreading.pdf).
For optical shading, see [Khronos glTF transmission and volume](https://github.com/KhronosGroup/glTF-Tutorials/blob/main/AddingMaterialExtensions/AddingMaterialExtensions_003_TransmissionAndVolume.md)
and [Godot demo projects](https://github.com/godotengine/godot-demo-projects).
No external shader is copied: the shared in-project material uses the new mesh
normal, registry refractive index and local thickness, with one opaque-scene
sample in the hybrid path. RTX sees the same surface geometry.

### Visual micro-ripples at a meniscus
Small-amplitude, normal-only ripples use viscosity, surface tension, density,
vessel radius and fill depth already exposed by the simulation. The capillary-
gravity dispersion relation provides a deliberately slowed display frequency;
a contact-line damping envelope reduces slope change near the glass. This is
a graphics approximation for ambient vibration, not an independent flow field.
See: [Meniscus effects on the frequency and damping of capillary-gravity waves
in a brimful circular cylinder](https://www.sciencedirect.com/science/article/abs/pii/S016521250800084X)
and [Experimental investigation of capillarity effects on surface gravity waves](https://arpi.unipi.it/handle/11568/26630).
