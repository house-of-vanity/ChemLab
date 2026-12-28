# Phase and crystal visualization (desktop RTX preview)

The renderer uses a shared scalar derived from accepted phase exchange, the bottom slab saturation pressure, and vessel mechanical pressure. Below saturation it depicts surface evaporation, not bulk vapor bubbles. The visual superheat and bubble population curves are reduced approximations, not measured nucleation rates; room-temperature vacuum flashing and latent-heat feedback are not yet modeled. Open boundaries use an atmospheric pressure floor for the cue. The pure-fluid thermal extension remains within 110 °C; higher normal boiling references are metadata only.

- Pure-component reference temperatures and Antoine pressure fits: NIST Chemistry WebBook SRD 69, per-substance URLs in the registry. Glycerol and triacetin do not have a supported saturation curve in this temperature domain; unspecified silicone oil and sulfuric acid solutions have no single modeled normal boiling point. The ideal water/ethanol pair does not represent the azeotrope or activity coefficients.
- Boiling is a volume phenomenon governed by saturation versus mechanical pressure: https://openstax.org/books/chemistry/pages/10-3-phase-transitions . The illustrative onset margin is not a universal material constant.
- NaCl solubility: IUPAC Solubility Data Series 47. Sucrose: USDA AIB 48 table 9 (NBS C440 table 134), 20–50 °C.
- K2SO4: Potter and Clynne, USGS 1978, table 1 calculated mass percentages, interpolated only 25.84–92.55 °C: https://pubs.usgs.gov/publication/70162702 . Density and molar mass: https://pubchem.ncbi.nlm.nih.gov/compound/24507 .
- Crystal populations follow actual accepted solid mass and constituent shape/density. Prism/plate proportions, sizes of representative nuclei and growth speed are illustrative; no microscopic kinetic calibration. The visualizer never adds inventory.

RTX surface-temperature rendering reproduces the same fixed eight-band palette as the raster diagnostic. Crystal meshes are traced as dielectric solids with approximate optical indices. The raster fallback retains the corresponding shapes and source temperatures.

## Stirred boiling bubbles

Visual Lagrangian markers follow a Rankine-like azimuthal profile (solid-body core, declining angular rate outside it) plus the existing upward buoyancy cue. Use the already calculated swirl, vertically delayed surface/mid-layer response, and integrate particle angles over time, including surface dome/ripple advection. No additional chemical mass, CFD mesh or physical velocity calibration is implied. See [Steiros et al., stirred tank flow](https://www.imperial.ac.uk/media/imperial-college/research-centres-and-groups/turbulence-mixing-and-flow-control-group/STEIROSJFM17.pdf) and [small bubble force balance](https://link.springer.com/article/10.1007/s11696-023-02758-8). RTX geometry and raster shader use the same particle angles and similar wall clearance; at most 48 particles per vessel, with visible RTX geometry capped at 24.

Bubble rise also uses evaluated water and glycerol-water dynamic viscosity (Cheng correlation within its domain). A bounded viscous/inertial drag balance sets relative rise speed; a modest size increase models longer visual growth before detachment and is not a measured nucleation model. Unknown viscosity remains neutral visually; no unsupported boiling or mixture model is enabled by this cue.
