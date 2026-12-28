# Chemistry engine roadmap

Status: proposed next stage after v0.1.0-rc3. This is a plan, not implemented functionality.

## Goal

Turn ChemLab into a composable educational chemistry sandbox, not a collection of scripted experiments. A mission defines a target product, amount, purity and resource limits; the same physical and chemical models run in both missions and Free Lab. Prioritize a broad range of scientifically grounded behaviors at practical real-time accuracy on desktop and browser CPU, rather than a full molecular or CFD simulation.

## 1. Shared physical and chemical primitives

- Couple evaporation and condensation to sensible and latent energy accounting; represent solvent composition in vapor-liquid equilibrium within validated domains, and track heater energy and material losses.
- Generalize aqueous equilibrium and speciation: mass/charge balance, acid/base equilibria, buffers, ionic strength/activity approximations where needed, and explicit validity limits.
- Add a general solubility-product/precipitation model (Ksp), reversible solid-liquid transfer, phase-selective filtration, retained cake/filtrate mass accounting, and drying. Reuse shared thermal and transport models.
- Add an outcome evaluator that measures product amount, purity, elapsed model time, energy and starting-material consumption; recipes are not embedded into missions.

## 2. Versioned substance and reaction registry

Use stable substance identifiers shared by Rust, presets, saves, and UI. Store formula, charge, phase, molar mass, validated physical/chemical properties, units, reference conditions, source citation, uncertainty, applicable range and evidence status. Missing values are unknown, not invented defaults.

Use a sparse, data-driven registry of safe educational reaction families and specific validated reactions. Each entry declares participants and stoichiometry, phase/contact requirements, applicable concentration/pH/temperature range, equilibrium or kinetic law, available thermodynamic/transport data and source. Candidate reactions are indexed by the species present; do not loop through every possible pair or recreate each mission as code. Known reactions can run whenever their inputs occur, even as products of earlier steps. Unmodeled interactions, inhibitors or competing pathways may limit predictions: do not claim that absence of a modeled reaction establishes real-world inertness.

Coverage records should distinguish:
- validated/supported with source and domain;
- a documented approximation with explicit limits;
- known but not modeled;
- unknown/unverified.

When adding an educational substance, audit its relevant properties and supported interactions against the current catalog and reaction families. Seek primary measurements, evaluated data (e.g. NIST/IUPAC) and documented mathematical models. Reuse an existing general rule when valid, extend the shared registry or physical primitive when needed, and log gaps rather than fabricating rates or claiming exhaustive chemistry. Do not curate actionable hazardous reaction procedures, dangerous synthesis, or destructive real-world material effects. Do not require an exhaustive all-pairs list; prioritize meaningful safe classroom interactions and clear coverage.

## 3. Validation and performance gates

- Validate element/charge balance where appropriate, nonnegative inventories, mass/energy accounting, phase constraints and numerical stability.
- Test individual reactions against documented reference cases, then test multi-step chains, dilution, mixtures, competing supported rules, and unsupported-domain reporting. Verify the same behavior in Free Lab, not just a specific preset.
- Keep fixed time-stepping, sparse candidate selection, finite coarse spatial fields, and bounded work per frame. Profile CPU/browser before architectural rewrites or GPU migration.
- Keep sources, unit conversions, test cases and limitations alongside each model. Do not skip tests for implemented functionality; decline or simplify disproportionate features before implementing.

## First playable orders

1. Recover clean water: phase transfer, heat budget, separation and purity.
2. Achieve a target pH: acid/base equilibrium, buffering, dilution and measurement.
3. Recover a benign precipitate (e.g. calcium carbonate in a virtual classroom model): precipitation, filtration and drying.

Start with these shared primitives and a small set of validated safe reactions; expand to 20–30 linked operations only after they can be independently tested and composed.
