# Organic Lab: molecular equilibrium and structural inspector

## Scope and scientific references

The model evaluates molecular-family speciation in a **buffered aqueous sample** at a fixed reference temperature, with pH imposed by the UI. Concentrations are illustrative dissolved inventories; no real reagent quantity or preparation protocol is inferred. This is not a self-consistent pH titration, kinetic reaction simulator, dissolution model, or a spatial transport calculation. Activity coefficients, competing reactions, hydrolysis, metal chelation and physical partitioning are not solved. pH above about 12 is an ideal extrapolation. These limitations are shown in the scene.

For a family of forms the engine stores an affine base-10 log weight per form, w_i = a_i pH + b_i; the normalized fraction is 10^(w_i - max(w))/sum_j 10^(w_j - max(w)). This supports sequential macro-protonation and simultaneous tautomer/ion forms. Charges are explicit; the average charge follows from the same fractions. Rust f64 and GPU f32 consume the **same packed molecular coefficients**, with one compute invocation per family / supplied pH point. UI requests 258 pH values per batch (257 curve points plus the current sample), 1,548 independent family equilibria. There is no per-frame CPU chemistry in GPU mode; CPU receives the requested snapshot for rendering. The interface deliberately has no physical timestep, as this is an equilibrium reference.

Sources, reference conditions and fixtures:

- Phenol bulk aqueous pKa 9.99, including experimental spectroscopy of the forms: Richter et al., PCCP 26 (2024), 27292–27300, https://doi.org/10.1039/D4CP02212B . The paper reports deviations at the **interface**; this model uses the bulk, not a surface equilibrium.
- EDTA: NECTAR potentiometric guideline, Table 1 NIST database column (I=0.1 M, 25 C): pKa 2.00, 2.69, 6.13, 10.19; approximate fifth protonation constant 1.5. H6 omitted in the displayed pH 2.5–14 range. The macrostates do not identify a unique proton placement. https://www.cost-nectar.eu/docs/guidelines/WG2_Guidelines_for_potentiometric_determination_of_equilibrium_constants_of_polydentate_ligands_and_their_metal_ion_complexes.pdf (Table 1, EDTA). Glycine constants 2.42, 9.65 are rounded values consistent with its nickel-glycine intercalibration table (log K1 9.63–9.67, log beta2 12.02–12.12).
- Acetone in aqueous solution: pKE=8.33, keto pKa=19.27; IUPAC review of measured equilibria Table 1, 25 C, I=.1 M: https://publications.iupac.org/publications/pac/1991/pdf/6302x0213.pdf ; original paper https://doi.org/10.1021/ja00314a055 .
- Ethyl acetoacetate: Bunting & Kanter, JACS 115 (1993), 11705–11715: K_enol=.087, enol pKa=9.51, compared with independently reported HPLC ratio .055. Literature disagreement is substantial; the test's .04 absolute tolerance for that comparison is intentional. https://pubs.acs.org/jacsat/article/115/25/11705/720261/Acidity-and-tautomerism-of-beta-keto-esters-and . Other degrees of freedom are excluded.
- Benzaldehyde has no alpha H. No enolate is introduced simply because a carbonyl group exists. The existing Aldol scene is separately a formal, uncalibrated model.

Fixtures check normalized nonnegative fractions, reversible phenol ionization, EDTA step ratios and charge, acetone trace forms and measured ester enol ratio, glycine, and structural absence of alpha H. These are **equilibrium** checks, not independent validation of physical reaction kinetics. GPU parity covers 1,548 cases with max absolute error below 2e-5.

## Molecular graphics architecture

tools/build_molecule_catalog.py uses RDKit to validate input SMILES, preserve isomeric stereochemistry, identify SMARTS group matches, estimate neutral organic cLogP (not water solubility), and create small structural illustrations. Runtime loads the committed catalog and lazily caches textures. No RDKit dependency is needed inside the live simulation. Unknown/mixture/formal ledgers intentionally say that a discrete structure is not registered; a compound with unspecified stereo is never assigned an invented stereoisomer.

All experiment scenes expose molecule_snapshots() (or the single-sample snapshot), with names, optional depiction keys, comparable nonnegative quantities, and explicit percentage basis. The common Molecules button (M) opens the structural inspector, selectable by compartment. Hover cards reuse the same catalog; percentages refer to the displayed scope, not necessarily all molecules of a phase. Existing spatial/physical solver outputs are not changed and GPU snapshots are not force-read by the inspector. Organic Lab's EDTA states show a parent skeleton rather than a fabricated microstate.

Regenerate: install RDKit in a separate Python environment, then run python tools/build_molecule_catalog.py. The generator verifies specified opposite chirality, unspecified stereo, phenol/phenolate charge, and alpha-H recognition for acetone vs benzaldehyde.

Validation: cargo test -p chemlab-sim --release; Godot Forward+ res://organic_lab.tscn -- --organic-gpu-smoke; --molecule-inspector-smoke (all 13 scenes); --organic-preview.

## Interactive mixture (second stage)

Organic Lab now starts with water, and selecting a molecular structure does not add it to the vessel. The user enters a virtual mmol quantity and adds or removes a family. The aqueous volume control changes concentration (preserves entered solute amounts); the 350 mL vessel has nominal 50–250 mL water. An input event is visualized by a short drop marker; the actual model is instantaneous well-mixed equilibrium, not a dissolution or transport animation. The indicator is a trace BTB family with an acid-reference counterion convention; visible tint is qualitative. Strong acid and base buttons record separate chloride and sodium equivalents, not physical stocks.

Two pH modes: fixed pH uses an external buffer, so net internal charge need not be zero; free equilibrium solves electroneutrality with water autoionization, each family mean charge, the indicator and carbonate species. The finite-range pH root is bracketed by 2.5 and 14; a boundary result is explicitly marked outside the model. The temperature-dependent water Kw uses the same local van't Hoff slope as the aqueous module. Organic dissociation constants retain their 25 C reference values; no unknown reaction enthalpies are invented. The 20–35 C headspace/aqueous window follows the validated CO2 Henry correlation. Carbonate pKa values are interpolated approximately from IAPWS TGD9-18 table 2 (25/50 C, small extrapolation down to 20 C); this is not a high-ionic-strength activity model.

Reference air can be added/removed. The dry pressure setting is a virtual gas charge at 25 C. Each setting represents a recharged finite headspace volume (350 mL less water). At selected temperature the finite CO2 inventory partitions between gas and liquid, HCO3− and CO3²−, via Henry's law and acid-base equilibria; total carbon is conserved within that equilibrium. Other dry gas species are inert ideal gas constituents; water vapor is saturated according to IAPWS and contributes to total pressure. Removing air removes the entire external dry gas charge and carbon inventory, not the water vapor. The external volume and temperature controls impose conditions rather than conserving energy during adjustment; small vapor water mass is not subtracted from nominal water volume. No solvent volatility, kinetics, precipitation or general organic reactions are inferred.

References:
- https://iapws.org/public/documents/KuswX/AIL.pdf Table 2, water and carbonate equilibrium constants.
- https://iapws.org/public/documents/6dGkr/Supp-sat.pdf, Eq. 1 saturation pressure; check 25 C 3.17 kPa.
- https://webbook.nist.gov/cgi/cbook.cgi?ID=C124389&Mask=10, CO2 Henry coefficient (reuse existing gas_exchange constants and temperature slope).
- https://iapws.org/technical-guidance/release/Ionization and existing aqueous water Kw approximation.
- https://tsapps.nist.gov/publication/get_pdf.cfm?pub_id=921756, existing reference dry air.

CPU/GPU share the packed constants, family coefficients and full charge/pressure model. GPU performs charge balance, phase distribution and speciation in one dispatch, with readout for rendering only. Test --organic-mix-smoke exercises virtual addition, no phantom phenol, air removal, acid/base response, and CPU/GPU parity over twelve varied samples. The observed max absolute errors in that test were 1.91e-6 pH, 7.15e-7 for fractions/charge, and 1.53e-5 kPa.

