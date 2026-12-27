# Verification architecture

## Run

From the repository root, run `cargo test -p chemlab-sim --release`. No Godot, GPU, network, or graphics window is needed. The simulation crate is independently testable. Keep the suite runnable on Windows, Linux, and macOS. `--release` accelerates numerical loops; CI may also use the default debug build.

- `crates/sim/src/lib.rs` contains the existing private-unit tests for direct phase math and internal properties.
- `crates/sim/tests/common/mod.rs` centralizes scenario setup, SI units, f64 aggregate mass/energy budgets, per-cell state validation, phase center-of-mass, thermal backend contract, and a diagnostic mixed-tolerance assertion.
- `crates/sim/tests/physics.rs` contains analytical checks (dimensions, sensible/latent heat, one conductive face, heater watts times seconds), properties (conservation, closed boundaries, no temperature overshoot, capacity, valid values) and small qualitative checks for reduced-order transport and phase change. It is not a validation of full Navier-Stokes CFD or predictive reaction chemistry.
- `crates/sim/tests/backend.rs` contains stable software contracts: deterministic replay on the same executable, packed data layout and units, staged-vs-monolithic CPU parity, atomic rejection of invalid thermal readbacks, control clamping, and a zero-time room-temperature step.

## Pattern for new science

1. Use a tiny controlled fixture (`empty`, `cell`, `Totals::of`), not a prerecorded value from the production solver as an expected answer. Name the test for one behavior. Express parameters and assertions in SI; explicitly label conversions to UI units. State any independent analytical reference and assumptions near the assertion.
2. Record pre-conditions, execute the relevant pass/scenario, then check an analytical result or bounded trend plus `assert_valid` / `assert_budget` as appropriate. Prefer directional checks for deliberately heuristic approximations, not purported exact physical solutions.
3. For each new species or reaction class verify stoichiometric atom/charge balance, nonnegative amounts, phase conditions, energy balance, equilibrium/kinetics limits (as applicable), and independent reference cases. Use approved ordinary educational reactions/measurements with documented sources and conditions; only claim quantitative validity inside the tested range. No tests of arbitrary reaction prediction or hypothetical dangerous compounds are part of this prototype.
4. Regression cases may assert exact deterministic repeatability within one CPU build, but do not promise bitwise equality on different GPU/CPU architectures. Do not encode a known numerical defect as expected physics. Add failing test and fix separately when a new scientific invariant is established.

## Tolerances and units

`Cell.water` and `Cell.vapor`: kg (two fields of the same H2O species). `Cell.energy`: J; `temp`: degrees Celsius; `capacity`: J/K; `conductivity`: W/m/K; timestep: s; heater: W. Model sums use f32 fields, but test aggregate sums deliberately use f64. `World.external_energy` records heater/cooling and injected sensible energy; `added_mass` records accepted injected mass. Check delta mass = accepted added mass and delta energy = accounted boundary energy, not that a heated/cooled world has constant energy. Per-cell liquid may not exceed its volumetric capacity; vapor is not a second chemical species. The model's `stats` uses grams for liquid/vapor, while `packed` stays in SI.

Default mass budget is 1 mg (1e-6 kg) for aggregate f32 sums; a local-pass energy budget is 0.05 J. Long-cycle energy tolerance is 2 J plus 2e-4 of metered energy, because sums of many rounded updates accumulate; these are prototype guardrails, not measured instrument uncertainties. For analytic local calculations use materially tighter case-specific bounds (e.g. 1e-8 J for the single-face small-step flux). A test failure must be investigated, not silenced by arbitrary tolerance increases. Add numerical convergence studies when timestep/grid become externally configurable.

## Shared CPU/GPU contract

The thermal executor is a pure pass: same prepared state, finite dt clamped to 0..1 s, immutable packed input (cell order indexed by `ix`, stride four floats `[water kg, vapor kg, energy J, padding]`), N finite output energies in J. Liquid transport, phase update and accounting currently remain CPU passes. All backends must match the same face flux, harmonic conductivity and explicit limiter. The CPU result establishes the reference implementation; independent thermal analytic tests establish its correctness. Test input must be **nonuniform** (a corner hot/cold impulse and mixed water/air cells), not only the default uniform-temperature tank. Compare individual readback energies to reference by mixed tolerance (starting guardrail 2e-5 J absolute + 2e-6 relative, tighten using measured data) and the aggregate passive heat budget (0.05 J absolute + 2e-7 relative of stored energy). Reject nonfinite/wrong shape readback atomically; fall back to CPU without partially applying it. Then run representative complete cycles with both backends from the same initial states/commands and compare total liquid/vapor/energy, not GPU tick timings or bitwise equality. Local GPU smoke is a separate Godot entry point; the pure Rust tests exercise the staged pipeline contract without graphics.

## Model limitations and follow-up validation

- Fixed 5 mm grid and ambient pressure approximation; the solver does not calculate pressure, momentum, compressible flow, capillarity, turbulence, rigid-body motion, ice or multi-component phase equilibria. The liquid-leveling and vapor-lift checks confirm only intended directions, not physical flow rates. The saturation expression and latent energy model are approximations. Add documented benchmark/reference curves before claiming physical predictions.
- Phase change and transport are coupled by the public `finish` pass. Boiling can equilibrate instantly even with dt=0 when a cell is superheated; the zero-time regression deliberately covers only normal unsuperheated initial state. Clarify physics semantics before making arbitrary dt=0 generally a no-op.
- Controls are considered finite and in-range (Godot supplies finite values and clamps coordinates); the core tests do not yet define behavior for arbitrary invalid public input coordinates or NaN controls. GPU readback rejects bad shape/nonfinite values, not all finite but physically impossible values. Add validation API as input sources expand.
- Test drift across long runs and across grid/timestep refinement, phase equilibrium and partial-pressure references, then reaction-specific experimental cases. Keep rendering/instrument readback tests separate from conservation tests.
