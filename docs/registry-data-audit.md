# Substance registry: initial data and coverage audit

The registry at `crates/sim/data/substance_properties.json` is a sparse, sourced reference dataset, not a reaction encyclopedia. The audit includes every prior palette identity (66 RDKit entries plus silicone oil and bromothymol blue) and six additions: propylene glycol and triacetin (liquids), sucrose and calcium carbonate (solids), helium and neon (gases).

## Coverage snapshot

| Item | Count |
|---|---:|
| Original identities retained | 68 / 68 |
| New identities | 6 |
| Total identities | 74 |
| Identities with numerical physical references | 21 / 74 |
| Original identities with numerical references | 15 / 68 |
| Numerical property records | 41 |
| Sourced / approximate property records | 28 / 13 |
| Explicit interaction references | 23 |
| Approximate model links / not modeled links | 8 / 15 |
| Unknown ordinary phase | 30 |
| New condensed-phase pure-volume opt-ins | 4 |

An empty property map means **unknown or unreviewed**, not zero, inert, ideal, or incompatible. An absent pair is also unknown. Formula and mass imported from the original molecular catalog are computed identities, not independently measured thermodynamic data. Some ordinary phase categories are inherited from the palette, not a phase diagram. Ionic and tautomer/enol intermediate identities are not assigned an artificial neat-liquid/solid state; the original sodium entry describes Na+, not elemental sodium. Silicone oil is a material family, with no unique molecular mass or physical density without the grade. Existing simulation constants and the old specialized solvers remain in place, not silently replaced by incomplete property data.

## Source and applicability

Per-property links and units are in the JSON. Principal references: IAPWS liquid-water recommendation SR6-08; NIST Chemistry WebBook SRD 69 condensed phase measurements and evaluated JANAF data; IUPAC-NIST solubility data; GPA glycerine density tables already cited in [materials.md](materials.md); FAO/WHO JECFA material specifications; EN 1018:2021 calcium carbonate for water treatment; manufacturers' material specifications with explicitly noted limitations. The existing model references remain in [materials.md](materials.md), [gas_exchange.md](gas_exchange.md) and [optics.md](optics.md).

Molar heat capacities from NIST are divided by kg/mol to obtain J/(kg K); ideal gas reference points do not imply a constant over all temperatures. Legacy volume arithmetic is separately marked approximate with unknown temperature or pressure. Source evidence ("validated") means an observed or evaluated reference datum, *not* that the game reproduces the underlying physical process with laboratory accuracy. Manufacturer solubility values without a declared solvent/solution volume basis are informational only. Sucrose and rounded NaCl solubility use water-solvent volume; calcite solubility is not reduced to a universal concentration because pH and dissolved carbon dioxide matter. Noble gas Henry coefficients are at the specified reference temperature, with no inferred pressure/temperature range.

The four new condensed substances opt into reference molar volume only, using sourced ambient material density. Crystal density is not loose powder bulk density, and pure-phase volumes are not a general mixture contraction model. New interaction references are deliberately non-executable unless a separate, checked generic model defines its applicability. Integrated models cover bounded dilute water partition of helium and neon, sucrose binary saturation, and a symbolic vent-open carbonate/acid wet-contact classroom ledger. These are approximate, not measured kinetics or universal solution chemistry. The previous binary water/glycerol, NaCl, CO2-water and dilute indicator models are links to specialized approximate model coverage, not assertions about arbitrary mixtures.

## Extending the audit

Add a stable identity; check the existing catalog names; select ordinary physical references with a source and phase, units and measurement conditions; distinguish bounds from a single reference point. For benign mixtures, document independently sourced observations and whether the engine actually runs a model. Test numerical consistency across supported domains. Missing data, out-of-domain conditions and unsupported effects remain explicit. This initial sparse registry does not contain all 2,701 distinct unordered pairs, unknown kinetics, exhaustive chemical compatibility or hazardous reaction recipes. Avoid interpreting absence of a reaction record as real-world chemical safety.

Automated data validation checks unique names/IDs, participant references, finite positive values and the four ambient reference-volume inputs; these are structural checks, not independent chemical experiments.
