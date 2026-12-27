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


## GPU-resident aqueous equilibrium

For nonstirred liquid with no solid pellet remaining, the GPU now also solves
the dilute sulfate/sodium charge equation and temperature/enthalpy equilibrium
per cell after the four transport substeps. The same reference constants are
uploaded from Rust, with bracketed Newton and algebraically stable residual.
The device buffer remains resident across model ticks. CPU receives a snapshot
only on visual refresh or before external input, mode changes, or CPU-only
work. CPU validates elemental and enthalpy ledgers, reconstructed pH and
speciation bounds; it does not advance physics in this path. Unacceptable
snapshots trigger reference replay from the last accepted checkpoint.

On RTX 4070 Ti, 240 batches / 12 simulated seconds with 1 upload and 30
validated readbacks:
- dilute acid: CPU 1379.496 ms, GPU resident 138.959 ms (9.93x);
  max local pH error 0.0001295; concentration 2.55e-6 M; temperature 1.91e-6 C.
- dissolved base plus localized dilute acid: CPU 1233.107 ms, GPU resident
  103.760 ms (11.88x); maximum local pH error 0.002221, temperature
  1.34e-5 C, concentration 5.89e-7 M.
- volume error 0.0 mL for both; live 120 ticks in 3 s, 28 readbacks,
  0.69 ms/tick dispatch, 1.988x model rate, 165 FPS.

CPU/GPU still synchronize once per compute submission; the global renderer
readback has not been eliminated. Solid pellet dissolution retains the
previous GPU-transport/CPU-chemistry path until the solid disappears, and
the stirrer and special settled-time-lapse remain CPU. GPU resident mode is
not a general organic kinetics model. The isolated benchmarks are not
blanket speedup estimates for every scene.


## Complete aqueous GPU backend: stirring and solid phase

Color and Acid/base now run the entire resolved aqueous simulation on the
GPU when compute is enabled: gravity, leveling, ring circulation, vertical
circulation plaquettes, solute and heat diffusion, particle movement,
dissolution, and local chemical equilibrium. The CPU reference uses the same
nonoverlapping turn colors. Each ring/plaquette owns a disjoint closed path;
the equal parcel exchange is conservative. A small ordered device particle
kernel handles shared destination cells without races. Fixed particle slots
stay device-resident; snapshots contain the solid and dissolved sodium
ledgers, which are validated together. The signed reference enthalpy check
accounts for cancellation of positive and negative local sensible/chemical
energy, with a 1 pJ absolute floor for pure numerical roundoff.

The CPU no longer takes over during mixing, dissolution or time-lapse when
GPU mode is enabled. Input events, validation/readout, UI and rendering are
CPU control only. Backend failure replays pending ticks from the last
accepted checkpoint using the CPU reference and disables GPU, rather than
silently alternating solvers within a tick. The preceding section's hybrid
limitations are superseded for the two aqueous scenes.

RTX 4070 Ti, 240 batches / 12 simulated seconds with two pellets, dilute
acid and 75% stirring: CPU 4550.383 ms vs GPU 355.391 ms (12.80x).
Volume and total sodium errors 0.0 mL and 0.0 mmol; local max pH error
0.0001476, concentration 3.40e-7 M, temperature 0.000103 C.
Live integrated stress test with stirring and dissolution at target 16x:
933 model ticks / 28 readbacks in 3 s, measured 15.98x and 186 FPS,
~0.747 ms/tick. The 2x run measured 189 FPS and 1.998x.
Transition test validates addition, GPU movement and manual CPU fallback.

### Backend architecture rule

New spatial simulation components should have independent CPU-reference
and device-resident GPU implementations of the same physical rules, with
explicit capability/quality and conservation checks. GPU mode should not
perform per-step CPU physics or bounce fields through the host. A GPU
failure must select CPU reference for the whole affected simulation and
make the fallback visible. Quality profiles may differ in resolution, but
not silently change physical constants. Other existing scenes are not all
ported yet (distillation is still hybrid, some lumped reaction demos CPU);
they need the same migration and verification before being labeled fully
GPU-supported.
