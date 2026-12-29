# Sandbox layered liquids and emulsions

The ordinary SandboxWorld now owns a 16-bin conservative liquid column when a
tall mixing vessel or the supported immiscible liquid system is present. It is
not a separate scene-specific simulation. The current liquid inventory stays
authoritative, including additions, removal, transfers and scenario saves;
this model only distributes the accepted reference solvent volumes vertically.
Gas, solids and chemical reactions continue to use their existing sandbox
ledgers. No second mass ledger or molecular reaction is introduced.

## Model domain and provenance

* Current enabled system: water / glycerol (miscible aqueous phase) and the
  canonical representative 20 cSt silicone oil (immiscible separate phase),
  20–30 °C. The producer compatibility table identifies PDMS/water and
  PDMS/glycerin as immiscible. See
  <https://www.shinetsusilicone-global.com/catalog/pdf/kf96_e.pdf>.
  Real systems have finite mutual solubility; this reduced model treats it as
  negligible, not a universal law for other solvents.
* The new tall cylindrical glassware has 350 mL reference capacity and 20 mm
  effective inner radius in the transport model; 32 mL height increment is
  approximately 25 mm. The display mesh preserves this height/radius aspect
  ratio (the rounded floor and mouth remain graphical details).
* Water/glycerol density and viscosity use the existing evaluated correlations
  in `docs/materials.md`; mutual diffusivity is the existing water/glycerol
  approximation in `docs/layers.md`. Oil density, viscosity, and the three
  reference refractive indices use the canonical Registry (not the former
  separate spherical 100 cSt demonstration).
* The registry water/PDMS interaction includes the 0.038 N/m interfacial
  reference estimate discussed in Peters & Arabali,
  <https://doi.org/10.1016/j.colsurfa.2013.03.010>. Their actual measurements
  on 20 cSt PDMS span 18–35 °C; this model does not digitize or claim their
  measured curve. The same reference is an illustrative breakup scale for
  aqueous glycerol; no ternary interfacial tension correlation inferred.
* New additions to the reference system are placed in order at the top of the
  current column. Aqueous density inversion overturns by equal-volume
  parcel exchanges. Stable stratification is not sorted as individual
  molecules; diffusion and locally propagated agitation mix the two aqueous
  species. Oil always remains distinct and may be locally dispersed or cream
  upwards. Removal is proportional to the inventory, not a specific port
  composition model. Additional unsupported liquid systems do not trigger
  invented miscibility; they fall back to existing bulk presentation.
* The agitation field is driven only by the simulated stir command from the
  bottom and propagated to adjacent cells with viscous damping; a
  Richardson-style stable-density penalty lowers exchange. Halász et al.,
  <https://doi.org/10.1119/1.2772287>, measured cylindrical stirred-vessel
  circulation and inefficient mixing in the vortex core. Experimental
  stratified stirred-tank mixing work
  <https://doi.org/10.1021/acs.iecr.7b04618> shows long blend times when
  buoyancy dominates. Neither apparatus matches our virtual stir bar,
  geometry or composition exactly. The model deliberately uses a bounded
  illustrative velocity/dissipation scale rather than claiming a calibrated
  frequency or exact impeller power.
* A Hinze-type breakup diameter scales as
  (interfacial tension / continuous-phase density)^(3/5) *
  dissipation^(-2/5), with bounded 50–1800 µm teaching radius-distribution
  proxy. Reference: <https://doi.org/10.1002/aic.690010303>.
  The model uses cell-level breakup/coalescence relaxation and low-Re
  Stokes creaming speed capped at Re = 0.5. These are mobility scales,
  not a population-balance/CFD prediction. Shear-induced transport exchanges
  equal volumes; after stirring stops larger droplets cream and segregate
  progressively in simulated seconds. Optional registry emulsion stability
  factors retard coalescence and settling; no such parameter is invented
  for these unstabilized liquids.
* Scattering for a dispersed cell is a bounded independent optical transport
  proxy 3 phi Q / (2 d), where phi is the local minority-phase volume fraction,
  d the droplet diameter proxy, and Q an illustrative contrast/activity
  efficiency. This is distinct from solid-particle turbidity. Pure layers and
  sharp interfaces do not automatically become milky. The explicit material
  refractive index combination uses Lorentz–Lorenz volume mixing; the
  renderer follows actual parcel fractions. Web uses the same shader's
  inexpensive attenuation; RTX traces the medium segments and explicit
  oriented internal boundaries. Internal interface refraction uses the
  actual local index ratio instead of treating two coincident caps as
  liquid/air interfaces. Existing glass/air approximations and finite
  reflection depth remain.

## Reproducible metrics

Run `cargo test -p chemlab-sim --release --offline --locked layered_liquid -- --nocapture`.
The runtime state records volume-weighted normalized aqueous composition
variance (0–100% mixing), oil-separation inversion index (0–100%),
minority-phase dispersion index, and first time its aqueous index >=95%.
This index is not the exact point-tracer criterion in the experimental
blend-time paper. A staged unstable fixture naturally overturns quickly;
stable density gradients and highly viscous regions can be much slower.
Equal integrated solver time (0.2 s steps vs 2 s batches, internally the
same 0.2 s substeps) yields equal results, so accelerated display speed does
not alter chemical/phase outcomes. Tests cover volume conservation,
dispersion under shear, post-stir creaming, decreasing scattering,
registry gates and strict state round-trip.
