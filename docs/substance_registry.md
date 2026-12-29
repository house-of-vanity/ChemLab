# Versioned substance evidence registry (v1)

The immutable JSON in `crates/sim/data/substance_properties.json` is read by Rust
with an already-used JSON parser, validated and indexed once. Godot queries that
same validated JSON via the bridge; molecular diagrams and legacy name-keyed
inventories remain compatible. The registry is **evidence and coverage**, not a
general chemical reaction solver. Unknown cases are not evidence of inertness.

## Substance

Each entry has a stable lowercase slug `id`, exact existing save/display
`name`, nullable `formula` and `molar_mass_g_mol`, reference `phase`
(`solid`, `liquid`, `gas`, `unknown`), identity `source`, and `properties`
object. Null/missing quantities remain unknown. Preserve legacy names, including
charged species; a new name needs a stable identifier.

Recognized properties and units:

| Key | Unit |
| --- | --- |
| density_kg_m3 | kg/m3 |
| heat_capacity_j_kg_k | J/(kg K) |
| vapor_pressure_pa | Pa |
| water_solubility_g_l | g/L |
| melting_point_k | K |
| boiling_point_k | K |
| henry_mol_kg_bar | mol/(kg bar) |
| diffusivity_m2_s | m2/s |

Every property contains a finite value, unit, source and evidence
(`validated` or `approximate`). Reference temperature/pressure and optional
temperature/pressure bounds are in kelvin and pascal. A single measured
reference does not justify extrapolation. Distinguish the physical phase of a
pure substance from dosing options in the simplified model.

Optional `model_volume: true` explicitly enables a near-room-temperature
pure condensed-phase molar volume derived from reference density and molar
mass. This is not a solution partial molar volume. Old solvent/solid volumes
remain as before; do not turn on this flag for aqueous ions or ambiguous
mixtures. Gas pressure retains its existing reduced ideal-gas model.

## Interaction

An interaction has its own stable ID, participant substance IDs, kind,
coverage status and a source (may be empty for unknown). Optional conditions:
participant-to-phase map and temperature/pressure bounds.

`validated` and `approximate` coverage must correspond to an actual supported
model, with its source and limitations; `not_modeled` means documented but
unimplemented; `unknown` marks an unverified case. An entry does not execute
chemistry by itself. Use model-specific, safe educational kernels and tests.

The Rust registry provides name/ID/property access and a sparse participant
index. Candidate search touches the incident entries of present species and
checks that all participants occur; a domain query additionally respects
explicit phase and temperature/pressure bounds. Missing conditions are
reported as unspecified, not assumed universal. The registry is not an
exhaustive list of all possible pairs.

## Validation

Tests reject unsupported schema versions, duplicate IDs/names, malformed
properties/units, invalid numerical domains, bad participant references and
duplicate participants. A separate integrated smoke test checks the six new
catalog entries, automatic phase filters, reference liquid volumes and
virtual individual dosing.

Unknown or out-of-model cases must remain transparent about limitations.
Do not add real-world hazardous reaction procedures or fabricate quantitative
parameters to fill gaps.

## Evidence origin and continuous review

Interaction provenance is stored independently of execution status. `provenance` is `measured` (published experimental dataset), `derived` (calculation, interpolation or fit from reference data), `reference` (evaluated/literature or qualitative evidence), or `illustrative_estimate` (explicit uncalibrated educational approximation). Each authored interaction includes `derivation_method`, `derivation_domain`, `derivation_uncertainty` and `references`. This block is metadata, not an additional reaction mechanism; a fit error is not a measurement uncertainty. The UI exposes these fields in Registry Explorer only.

Review existing gaps continuously. `python tools/audit_physics_coverage.py --check` detects stale evidence and classifies direct modeled links, evidence-only links, scoped nonreactivity references and unknowns separately from multi-participant context. Liquid miscibility or density data do not establish a VLE fit. Search primary sources for the exact participants/phase/domain; retain evidence-only records if the shared solver is not capable of using the data. Never treat missing/unknown as nonreactivity or assume arbitrary pairs react. See AGENTS.md for the standing gate.

The dissolved-family speciation links for glycine, EDTA, phenol, acetone and ethyl acetoacetate point to the **existing** aqueous equilibrium implementation (docs/organic.md); they do not assert dissolution or execute synthesis. Four independent ThermoML binary datasets (water/acetone volumetry, glycerol/propylene glycol volumetry, water/propylene glycol transport, ethanol/glycerol volumetry) are indexed as measured evidence only.
