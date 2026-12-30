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
