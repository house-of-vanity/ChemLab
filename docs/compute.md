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
Aqueous transport currently remains CPU; its solute/heat/flow coupling needs
a common conservative field engine before migration. No per-demo GPU fork.

Run grid benchmark with Godot Forward+ and `res://grid_bench.tscn`.
