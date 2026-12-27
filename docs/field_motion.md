# Spatial field and arrows (Sandbox)
- Temperature: eight equal-volume slabs. The scalar inventory model uses the volume-weighted
  mean; the new column exchanges sensible heat through pairwise conservative face fluxes,
  with a bottom contact thermostat bounded by an illustrative 250 W. The source coefficient
  (2 s contact response), effective buoyant transfer and stirring closure are educational
  approximations, not measured heater specifications or CFD. Other liquids use a
  water-equivalent sensible heat capacity. Gas/empty glass and the cooled condenser retain
  their lumped external thermostat. The existing phase and reaction processes do not yet
  solve their latent/reaction enthalpies; this is **not** a total lab energy balance.
- Water reference coefficients at 298.15 K and 0.1 MPa: density about 997 kg/m³,
  `cp = 4181.44618 J/(kg K)`, `k = 0.607198237 W/(m K)`. Source:
  [NIST reference correlations, Table 8](https://www.nist.gov/system/files/documents/srd/jpcrd38200921p.pdf)
  and [IAPWS SR6-08(2011)](https://iapws.org/technical-guidance/release/LiquidWater).
  These are room-temperature constants, not the full temperature-dependent correlation.
- Internal finite-volume diffusion uses bounded explicit substeps; each face contributes
  equal and opposite heat to its adjacent layers. New liquid is mixed into equal-volume slabs
  with the incoming bulk temperature; uniform withdrawal preserves the mean and removes
  corresponding sensible energy. Volume changes caused by bulk reaction/phase processes
  use the bulk-temperature external reservoir approximation.
- pH: local charge balance in the existing diagnostic grid, with temperature from the
  thermal column. Purple arrows denote the dominant **reacting reagent's** net vertical
  flux over actual diffusion steps, explicitly named (not pH being transported).
  Reactions themselves retain bulk closures, and lateral transport is not represented
  by these three arrows.
- Pressure: ideal-gas vessel kPa displayed numerically; logarithmic headspace color.
  Red incoming and blue outgoing vent arrows represent signed net boundary flow.
  On a hose, upstream is blue (leaving source), downstream red (entering target).
  Motion mode retains red arrows and blue liquid condensate. Shaft-and-point silhouettes
  follow the same curved paths; visual speed/length are bounded monotone mappings, not m/s.
- Validation: `cargo test -p chemlab-sim --lib sandbox_thermal`; `cargo test -p chemlab-sim --test sandbox`;
  Godot `--sandbox-field-smoke`, `--sandbox-review-smoke`, `--sandbox-motion-smoke`,
  `--sandbox-valve-smoke`, `--sandbox-transit-smoke`, and `--sandbox-preset-smoke`.
