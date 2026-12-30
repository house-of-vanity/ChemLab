# Native PT measured performance audit: RTX 4070 Ti

Controlled benchmark command (Windows export, Foams, fixed camera):

```
ChemLab-PT.exe --rendering-method forward_plus --rendering-driver vulkan --resolution 2160x1348 --disable-vsync -- --foam-preview --nvidia-pt-preview --pt-benchmark --pt-benchmark-quit
```

Fixture: 120 × 0.1s model steps, four actual vessels, camera pivot (0,1.15,0), zoom12, yaw .04, pitch .12; simulation then frozen for rendering-only A/B. 2 spp, 4 maximum bounces, DLSS SR Quality and RR actually evaluated (mode 3) in each test. Four-vessel foam held volumes 33.9146, 179.8851, 3.6650, 16.7169 mL. TLAS 414, zero pending material surfaces during measurement. Measure after 30 clean frames and 20 postdraw frames; 30 seconds wall clock, median and p95 frame time. Actual output dimension differs marginally from requested large client window because engine output is 2156×1348. GPU timestamps from engine render-pass capture; frame time includes present/renderer overhead.

| Build | Actual output | Actual input | Samples | Frame p50 | Frame p95 | FPS median | Pathtracer p50 | DLSS RR p50 | Dropped pending |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| V11 | 1280×800 | 854×534 | 1009 | 29.682 ms | 32.585 ms | 33.69 | 27.944 ms | 1.089 ms | 0 |
| V11 | 2156×1348 | 1439×900 | 428 | 70.834 ms | 71.214 ms | 14.12 | 67.006 ms | 2.823 ms | 0 |
| V12 | 2156×1348 | 1439×900 | 964 | 31.836 ms | 32.185 ms | 31.41 | 27.968 ms | 2.840 ms | 0 |
| V12 | 1280×800 | 854×534 | 2095 | 14.045 ms | 16.859 ms | 71.20 | 12.315 ms | 1.093 ms | 0 |

V12 exact optimizations: use SER to regroup transparent peel material shading (retains all 8/6/2 layer caps), avoid zero-contribution visibility rays, avoid fully masked condensate computations and volume sample positions known to be outside the vertical liquid interval. Native 2 spp/4 bounce budget unchanged. No new UI or content shortcuts. Visual A/B at large resolution inspected; both screenshots show all vessels, liquid, foam, readable neon. Matching scene crop 66,900 sparse RGB values: MAE 0.86 and RMSE 1.64 (8-bit, stochastic screenshots not identical). Not proof for every dynamic scene. V12 large FPS +122.5% vs V11; pathtracer time -58.3%. Target 60 achieved at 1280×800 median, not large resolution.

Cold start V11 2-spp warmup 35.282s, V12 changed-program cold 43.789s, V12 repeat using bounded persistent SPIR-V cache 3.850s. Cache observed 42 stage files, 7.67 MB. The existing engine Vulkan PSO cache alone was ineffective to prevent repeated glslang stage compilation; the fork ignored p_allow_cache for GLSL custom shader source. V12 opt-in cache keys include complete expanded GLSL, engine source hash, stage and compiler target versions; checks SPIR-V size and magic, atomic commit; max 256 files, ≤4 MiB each. Engine/source updates invalidate prior stage keys.

Measurements and screenshot paths are local in target/nvidia-pt-v11 and target/nvidia-pt-v12. Respect other user programs; WDDM external GPU workload varies. No public release. Freeze isolates renderer; active-simulation follow-up needed. Sources: [NVIDIA RTX Best Practices](https://developer.nvidia.com/blog/rtx-best-practices/), [NVIDIA PT performance paper](https://github.com/NVIDIA-RTX/Whitepapers/blob/main/pt_performance_whitepaper/README.md), [Khronos SER specification](https://github.com/KhronosGroup/GLSL/blob/main/extensions/ext/GLSL_EXT_shader_invocation_reorder.txt).

V13 experimental exact shadow preflight + fused SER was **rejected**, not shipped as preferred. User maximized during warm-up, then fixed state: output2161×1351, input1442×902, 749 frames, pending0, frame median41.461ms =24.12fps, p95 41.820, Pathtracer37.617ms. Comparable near-size output, worse than V12; engine commit reverted. This illustrates why shadow queries are not automatically faster. V14 candidate preserves V12 and tests unbiased higher Russian roulette threshold only after diffuse scattering, not singular glass/specular paths. It preserves 2 primary samples and4 maximum bounces, but can change variance: require screenshot validation before adoption.
-V14 2156×1348 input1439×900, 2 spp/4 bounce Quality RR, 1073 frames, zero pending, frame p50 28.051ms =35.65 FPS, p95 29.438ms, Pathtracer24.134ms, DLSS2.843ms. Relative V12 +13.5% FPS, matching scene crop MAE0.89/255 RMSE1.63/255; screenshot remained visually equivalent. Keep this higher diffuse-path roulette threshold with unbiased weighting; singular optical paths retain old thresholds.

## True fullscreen 2560×1440 preset matrix (V15, V14 engine)

Physical monitor/window and actual SDK output all 2560×1440, aspect EXPAND. Same fixed four-vessel foam snapshot, 4 bounces, independently evaluated RR true, no frame generation. 30 seconds per case, no pending frames:

| Samples | DLSS SR | Internal pixels | Frames | Median FPS | Frame p95 ms |
|---:|---|---:|---:|---:|---:|
|2|Quality|1708×961|894|29.62|34.262|
|2|Balanced|1485×836|1150|37.70|26.834|
|2|Performance|1280×720|1448|49.25|21.625|
|1|Quality|1708×961|1626|55.69|19.373|
|1|Balanced|1485×836|2077|71.09|15.528|
|1|Performance|1280×720|2580|88.99|13.026|

**Recommendation: 1 spp / 4 bounces, DLSS Balanced + RR.** Highest detail qualifying both median and p95 ≤16.667ms in this matrix. Screenshot inspected at `target/nvidia-pt-v15-matrix/benchmark-1spp-Balanced-2560x1440.png`. Full comparison screenshots and log in the same folder. True output resolution, no frame generation; static simulation fixture isolated GPU render. Active-simulation follow-up must be labeled separately and other scenes may vary. Legacy RTX + DLSS and all native PT tiers remain selectable.

## V17–V25 actual 2K active scene and cinematic

RTX 4070 Ti, Vulkan, NVIDIA Streamline 2.10, fullscreen 2560×1440, native hardware path tracing; no frame generation. All reported FPS are real median frame times; p95 is frame time, not a guarantee of minimum FPS. Material pending surfaces were zero during measured frames. The original 12s four-vessel fixture is reset identically before each case. Cinematic is a 50-second deterministic spline with restrained roll and actual short camera immersion into vessel 3. Readbacks are excluded and their elapsed duration extends the measurement. Physics/chemistry solver remains authoritative on CPU.

| build / workload | actual profile | median FPS | p95 ms |
|---|---|---:|---:|
| V17 fixed active | 1 spp, 4b, UP RR 853×480 | 98.61 | 20.86 |
| V18 fixed active | same | 100.54 | 19.75 |
| V19 fixed active | same | 103.98 | 19.81 |
| V20 fixed active | same, staggered detailed Fast cap submission at 60Hz, actual solver unchanged | 133.19 | 17.74 |
| V22b moving | Fast UP 1 spp 4b RR | 103.93 | 13.40 |
| V22b moving | 1 spp 4b Balanced RR | 43.84 | 29.10 |
| V22b moving | 2 spp 8b Balanced RR | 24.02 | 51.62 |
| V22b moving | 16 spp 8b DLAA RR 2560×1440 | 1.23 | 1237.96 |
| V23 moving | 1 spp 4b Performance RR 1280×720 | 57.41 | 24.04 |
| V23 moving | 2 spp 8b Performance RR 1280×720 | 31.39 | 39.34 |
| V24 moving | 1 spp 4b UP | 105.11 | 13.63 |
| V24 moving | 1 spp 3b UP | 106.84 | 13.00 |
| V24 moving | 1 spp 3b Performance | 57.57 | 23.22 |
| V25 moving, daylight transition | 1 spp 4b UP RR | 101.41 | 13.93 |
| V25 moving, daylight transition | 1 spp 4b Performance RR | 56.36 | 23.94 |

V18/19 CPU timings fixed scene: main visual 7.617→7.112ms median, cap transforms 5.397→4.950ms, physical solver .003ms median/.3ms p95, prior periodic refresh p95 ~10ms. Cached prefix maximum + lower bound returns the **exact** first-segment interpolation on 27,404 checks incl nonmonotone authored profiles; bulk transforms exactly match existing layout. Fast-only cap upload is staggered (60Hz while chemistry and visual foam envelope keep original cadence). V20 median main 5.0ms/caps2.74ms. V22 periodic Fast visual refresh is split per vessel (same snapshots and solver cadence); cinematic hover inspection suppressed. V22b moving p95 13.4ms vs V21 26.95ms; two-pass motion genuine. V24 showed 3b negligible gain, retain 4 for glass.

V23 engine commit a6eedc3 exposes atomic actual unique hit-group compile jobs, separate from pending scene surfaces and link stage. Actual screenshot `target/nvidia-pt-v23-target/warmup-real-2-of-12.png`: 2/12 complete, 5.6s, 143 scene surfaces pending; log 2→12, link, published, pending0. Version-specific bounded SPIRV cache: V18 cold39.5s, V19 warm4.07s. V25 cold48.48s includes actual pipeline link, next mode3.44s warm. No fake percentage. SDK mode query at actual 2K: UP853×480, Performance1280×720, Balanced1485×836 (aligned), Quality1707×960, DLAA 2560×1440; Ultra Quality not actually supported. RR replaces SR pass when requested/evaluated, not stacking two upscalers.

Shared open hemisphere mesh: 432→240 triangles (192 flat-base removed), min y0, max y .5, zero flat disk triangles. Submerged ellipsoid final support checked against actual local liquid surface, surface caps tangent to vortex surface and rejected in foam footprint. Dense foam wall cells have stable vertical strata with weak drift, no liquid-like upward transit. Native PT sheet remains alpha-peeling, **not true dielectric refracted transmission**, while legacy custom RTX retains actual refraction; camera-medium approximation dispatched only inside real liquid. No claim of full native volumetric ray transport.

Material audit: native paper and heater labels physically shaded; only LCD segments, real LEDs, fluorescent phosphor, intentional actual fluorescence, warm lamp/neon emit. Painted bodies/ink nonmetallic; dry glass physical n=1.473 (SCHOTT), F0=(n−1)^2/(n+1)^2≈0.0366; very weak seeded smooth wall slope. No bright emissive outline, no paper glints painted as rays. V25 glossy light proposal (engine 931f512) chooses real in-range lights with exact positive-probability categorical PDF on smooth clear dielectrics, one actual visibility ray; ordinary small-light sets exact uniform enumeration. Separate RR specular guide uses near-geometric normal coherence, no invented hit distance. V25 actual checkpoint `target/nvidia-pt-v25-daylight/cinematic-1spp-Ultra-Performance-4b-RR-03.png` fluorescent stable on shows clear paired white/amber glass sides, physical compact white spot on blue side socket; off `...-05.png` warm lamp port/base glints and dark room. Tube seeded starter at 11.5s, stable 13.449s, off17.005s, actual RR history reset on abrupt genuine brightness changes. Physical lamp proportions and source references in `docs/fluorescent-daylight-fixture.md`. Camera path screenshots reveal native alpha-peel limitations under water; active real emissive tube helps glass silhouette but no extra fake light or arbitrary diffuse paint.

Primary references: [Streamline 2.10 DLSS RR integration guide](https://github.com/NVIDIA-RTX/Streamline/blob/v2.10.0/docs/ProgrammingGuideDLSS_RR.md), [DLSS SR integration](https://github.com/NVIDIA-RTX/Streamline/blob/main/docs/ProgrammingGuideDLSS.md), [NVIDIA RTX best practices](https://developer.nvidia.com/blog/rtx-best-practices/), [SCHOTT DURAN borosilicate](https://www.schott.com/en-gb/products/duran-p1000368), [RTXPT design](https://github.com/NVIDIA-RTX/RTXPT/blob/main/Docs/Design.md). Cinematic establishing/tracking composition: [Adobe camera tracking shot](https://www.adobe.com/creativecloud/video/production/cinematography/camera-shots-and-angles/tracking-shot.html). Actual SDK mode queries and eval telemetry gate all claims above.

## V26/V27 secure offline runtime and foam fidelity gate

V26 secured the exact executable-local Streamline runtime with cached offline Authenticode verification plus the SDK embedded NVIDIA signature check. No OTA/downloaded plugins or unrelated features requested. The six required signed DLLs loaded from the executable directory and actual DLSS SR/RR evaluated; frame generation is not requested or shipped. V26 bad transparent foam intermediate is rejected for material fidelity. V27 keeps the sealed rounded microscopic-relief shell, adds a shared native cellular shader, and selects optically dense opaque or clear premultiplied transparent material with hysteresis from solver-derived optical clarity. Measured real 50s 2K orbit: 109.50 median FPS, p95 13.243 ms, 5218 frames, 12 excluded captures, actual 853x480 input, 1 spp and 4 bounces with RR Ultra Performance; primary peel 8, mirror 4, indirect 1 for Fast, max peel bounce 2. Path tracing median 6.612 ms, RR 1.135 ms, actual pending surfaces 0. Fast target 120 is not achieved on this moving scene. The checkpoint `target/nvidia-pt-v27-foam-fidelity/cinematic-1spp-Ultra-Performance-4b-RR-03.png` restores readable green cell cavities and rims versus V26 smooth block, visible curved contact, warm/cool glass glints; no false extra illumination. Native camera immersion remains limited straight-through transparent/Beer-Lambert transport, unlike actual legacy dielectric RT refraction.

Reproduction: NVIDIA-RTX/godot upstream pin `1dd330f7a56c2106ddbed10b6f7fa7e39e177572`, exact tested engine `4cf8b2a48bbc3130c5336e81c0ac40856abf5524` tree `d65b0ddb52e0464db1a6b4a2f763d183ca9a4fb3`. Ordered source-only `tools/nvidia-engine-patches/*.patch`; original verified SDK Streamline 2.10.0 ZIP SHA256 `b0cc810c86b0335d4fd76a02d35fff53e528d2fb66c29860565130f76c9383b0`. Production DLL allowlist `sl.interposer.dll`, `sl.common.dll`, `sl.dlss.dll`, `sl.dlss_d.dll`, `nvngx_dlss.dll`, `nvngx_dlssd.dll`; original SDK required notices. Public proprietary distribution remains gated on licensing/marks approval; no commercial binary redistribution or publication from this prototype.

## Production release verification V28–V34

Actual `template_release` (optimized speed, no debug symbols) compiled with pinned engine 4cf8b2a and Streamline 2.10.0. Standalone template SHA256 `A88E390EE4707077E86CA083F5908D0B7F82E5B2BBAAFA476B24B95B0EC0ACB0`, internal exact binary `target/godot-4cf8b2a-template_release.x86_64.exe`. The V29 candidate SER no-op peel-miss shortcut regressed real Fast moving performance 112.41→104.37 median FPS; rejected, original engine retained. All figures below are actual 50s cinematic benchmark median, not a minimum or FG. The benchmark excludes 12 capture frames and reports measured frame times. Fullscreen physical output 2560×1440, RTX 4070 Ti, Vulkan, actual RR evaluated and zero unresolved material surfaces in measured frames.

| Preset / candidate | actual input | spp/bounces | median FPS | p95 ms |
|---|---:|---:|---:|---:|
| Fast selected, V30 | 853×480 | 1/4 | 112.11 | 11.83 |
| Responsive full-secondary control, V31 | 1280×720 | 1/4 | 56.62 | 27.00 |
| Responsive selected, V31 | 1280×720 | 1/4 | 62.04 | 23.87 |
| Quality candidate 2spp Performance V30 | 1280×720 | 2/6 | 30.21 | 49.95 |
| Quality selected, V31 | 1707×961 | 1/6 | 35.01 | 45.81 |
| Maximum stable V31 DLAA | 2560×1440 | 8/8 | 2.36 | 831.29 |

Fast and Responsive preserve 8 primary transparent peels, with mirror 4/indirect 1 vs full mirror6/indirect2 (all max peel bounce2). Actual Responsive A/B GPU Pathtracer median14.38→12.85ms; screenshots `target/nvidia-pt-v31-release/responsive-peel-comparison-thumb.png` show equivalent primary optics, glass/foam and source glints. Fast 120 target not achieved across moving scene; earlier fixed scene 133.19 median does not establish a moving minimum. Quality full-secondary and higher actual input preserves crisper optical detail than 2spp Performance; comparison `quality-resolution-comparison-thumb.png`. Max8 completes all 12 checkpoints incl camera immersion with no device loss; actual physical simulation slows heavily (world time28.9 vs ~63.6 in real-time presets). Intended cinematic beauty/screenshots, not interactive speed. Production Max16 DLAA caused actual Vulkan device lost during immersion; rejected as default; manual experimental 16 requires explicit warning confirmation. No Windows TDR setting changes. Native under-liquid view remains limited straight-through transparent/Beer-Lambert transport, dark final screenshot `target/nvidia-pt-v31-release/cinematic-8spp-DLAA-8b-RR-peels-full-08.png`; classic true dielectric custom RT available.

Native→classic restart actual process replaced PID9932→2472 (V33), resumed same four vessel graph, `paused=true`, `rate=3.0`, consumed resume snapshot. Caught legacy GLSL reserved `centroid` keyword in new aerosol optical shader; changed only identifier and retested V34: actual custom hardware TLAS802, GPU4.447ms, ~63FPS at actual 1102×689→2204×1378 output, DLSS Performance via SR evaluated, no Vulkan or shader error. This is a separate legacy fixed-camera sample, not comparable to native 2K orbit. Actual foreground image `target/nvidia-pt-v34-final/legacy-visible.png`. User's real simulation state/pause/rate/camera saved across restart; default new native profile remains Responsive, not experimental maximum. No frame generation/FG shipped/requested. Public proprietary marks/SDK distribution remains blocked pending licensing approval; source-only verification and internal local installer permitted.
