# Compute scheduling and benchmark

CPU remains the reference for conservation, scene control, small reaction
inventories and tightly coupled transport/speciation. Existing distillation
offloads the heat kernel, not all transport. The common scalar stencil has
a masked CPU reference and a GPU implementation: one invocation per cell,
128-wide groups, double-buffered fields, a barrier between steps and just one
upload/readback per batch. Masked faces are impermeable and the same
dimensionless Fick coefficient is passed by the CPU integrator.

In the existing sealed scalar-tracer scene, the startup calibration compares
the complete upload/dispatch/readback/application cost at 1,4,8,16,20 steps.
GPU is chosen only beyond a measured 10% benefit; high time multipliers
accumulate short batches (at most about 25 ms wall time). Compatibility mode
runs CPU, and incorrect GPU amounts are rejected transactionally. A normalized
pure-solvent fast path avoids unnecessary CPU equilibrium solves while
preserving temperature-dependent pH.

## RTX 4070 Ti benchmark

Godot Forward+ / Vulkan; Rust optimized CPU reference, f32 scalar, fixed mask.
Five independent batches of 256 steps each (1,280 steps total per row), elapsed
wall time including input upload and result readback, not setup or rendering.

| Dimensions | Cells | CPU ms | GPU ms | Speedup | max abs field error | relative mass error |
|---|---:|---:|---:|---:|---:|---:|
| 24×20×24 | 11,520 | 45.368 | 7.842 | 5.79× | 1.49e-8 | 1.42e-8 |
| 36×30×36 | 38,880 | 149.197 | 7.522 | 19.83× | 1.49e-8 | 2.21e-8 |
| 48×40×48 | 92,160 | 359.088 | 9.260 | 38.78× | 2.98e-8 | 2.57e-8 |
| 72×60×72 | 311,040 | 1221.246 | 21.699 | 56.28× | 2.98e-8 | 3.01e-8 |

Live integration's second calibration measured 49.1 us CPU vs 181.3 us GPU
for one tick, 599.4 vs 256.1 us for 20 ticks; cutoff 20. The cutoff varies by
hardware/load. Real GPU/CPU trace parity max absolute 2.38e-7 ppm.
Synthetic internal wall test: no transfer across mask, mass 1.000000037.

These benchmarks use the same coefficient per cell step and do not compare
the same physical elapsed time at different resolutions: explicit diffusion
requires dt proportional to dx² for a fixed coefficient. 48×40×48 (2.5 mm in
the original fixed-size domain) is a reasonable next resolution to evaluate,
not a blanket 39× speedup for coupled aqueous chemistry or all scenes.
Aqueous transport now shares a conservative face-colored CPU/GPU schedule. See the following live integration results.

Run grid benchmark with Godot Forward+ and `res://grid_bench.tscn`.


## Aqueous liquid field integration

48x40x48 cells (92,160; 2.5 mm), unchanged physical vessel dimensions.
CPU/GPU share disjoint face colors for vertical gravity, lateral leveling,
solute exchange and heat conduction. In-place compute has no overlapping
writers per color; barriers separate dependent colors. The non-stirred
50-ms coupling interval batches four 12.5-ms field substeps and 48 compute
dispatches in one upload/readback. Local dissolution and thermochemical
equilibrium remain CPU. The moving stirrer and settled long time-lapse
still use CPU (same transport rules; not yet GPU ring kernels).

Only occupied vertical layers are packed; this is valid because gravity and
lateral leveling cannot move material above the highest occupied layer.
User pours are independent CPU source events before the next field batch.
CPU accepts GPU results transactionally only when all six extensive ledgers,
geometry mask, capacity and nonnegativity agree. Roundoff-size differences
are corrected before CPU equilibrium; otherwise CPU fallback runs.

RTX 4070 Ti / Forward+ measured 240 frames of 50 ms model time with dilute
aqueous chemistry, 12 s modeled time: CPU 1454.144 ms, GPU + CPU chemistry
1287.681 ms (1.13x full-solver speedup, ~11.4% less compute time).
Volume difference 0.0 mL; mixed pH equal at float32 output.
Max fill-fraction error 4.17e-7; concentration 1.05e-6 mol/L,
temperature 3.82e-6 C. The live GPU scene completed 120 batches in 3 s
at requested 2x, achieved 1.988x, measured 165 FPS and 5.812 ms/tick.
145 Rust tests green, CPU Compatibility color smoke and GPU parity passed.
These are measured end-to-end hybrid timings on this PC, not a 39x
whole-scene claim. Selection is exposed explicitly for A/B measurement.

Visual weighted voxel fields are packed in Rust rather than in script
loops; shaders raymarch 96 samples for the finer geometry.
