# ChemLab Sandbox

## Interaction contract
A single workbench, categorized/searchable material palette and contextual
inspector. Click grid to place, drag to reposition, click two matching ports to
connect; Escape/right click cancels. Two top gas ports and two side liquid
ports per vessel. A tube owns two distinct compatible ports and can be
removed; liquid pumps have an explicitly signed rate. Open pour and sealed
transfer are different actions; choose mL, All, or Fit and preview the accepted
volume and remainder. A 10% nominal headspace is reserved by the reduced
model. Closed vessel gas is conserved; open gas exchanges with a tracked
ambient boundary. Evacuating removes gas from the ledger, not dissolved
species, which can subsequently desorb. No pressure failure or hazard gameplay.

Design references: [game UI/UX workflow](https://github.com/parodyband/game-ui-ux/blob/main/skills/game-ui-ux/SKILL.md),
[Godot Control input](https://docs.godotengine.org/en/stable/classes/class_control.html).
The scene is the focus, actions are contextual, invalid ports are rejected by
the same graph that executes them, and the persistent inspector consumes
snapshots. No website-style dashboard or tutorial paragraphs in the game UI.

## Model scope
One graph of vessels, phase inventories in mmol, and typed gas/liquid links.
Phase transfers conserve species; explicit boundary entries account for additions,
removals and air exchange. Closed transfer sweeps an approximate donor-headspace
gas aliquot proportional to transferred liquid volume (not a model of a syringe
or pump). Open pour changes both closures to open. Gas pressure is an ideal-gas
approximation. Dissolved O2, N2, Ar and CO2 in water use rounded Henry references;
other solvents do not get invented gas-solubility parameters. Open water vapor
exchanges at an illustrative room humidity; liquid water is conserved except
recorded exchange. Water compression uses a small linear response near ambient,
not an extreme-pressure equation of state. Transfer is capacity bounded.

The common Fick stencil carries species amounts in an 8^3 coarse cylindrical
liquid mask for each vessel. Addition and transfer deposit into a local source
cell; the existing phenomenological circulation amplitude increases transport.
The tracer grid follows accepted bulk reaction/phase inventories; it is not a
resolved free surface, local reaction mechanism or 3D velocity field. Unknown
solute diffusivities use an explicitly approximate aqueous tracer value.
Individual vessel pH is computed from supported aqueous charge-balance families;
local diagnostic pH uses the same rule. Crystal masses use the existing
NaCl solubility/representative population. Thermostats are prescribed thermal
reservoirs, not calibrated energy-coupled heaters. All graph kernels run on CPU
in this first version; existing spatial demo GPU solvers are retained, not yet
ported into the multi-vessel graph. The overlay reports actual backend.

Existing idealized ester and aldol ledgers are reused; virtual organomagnesium
formation/carbonyl addition/proton-donor bookkeeping uses the existing
stoichiometric family and user-controlled compartments. No real lab rates,
conditions, purification or yields are predicted. User actions, not a timed
autoplay sequence, move material between nodes. Academic context:
[Wisconsin organic chemistry](https://www2.chem.wisc.edu/deptfiles/OrgLab/grignard/CHEM%20344%20Chapter%2014%20Grignard%20Reaction.pdf)
and [UNI organic lab](https://faculty.chas.uni.edu/~manfredi/860-121/ORG%20LAB%20MAN%20S08.pdf).
The educational graph is not a laboratory protocol. Unsupported substances
remain inventory; not all mechanisms or all 13 spatial demos are reproduced.
Keep the old scenes until coverage is verified.

## Regression basis
[NaCl IUPAC evaluation](https://srdata.nist.gov/solubility/IUPAC/SDS-47/SDS-47.pdf);
[NIST oxygen](https://webbook.nist.gov/cgi/cbook.cgi?ID=C7782447&Mask=10),
[NIST argon](https://webbook.nist.gov/cgi/cbook.cgi?ID=C7440371&Mask=10),
[NIST nitrogen](https://webbook.nist.gov/cgi/cbook.cgi?ID=C7727379&Mask=10),
CO2 reference in gas_exchange.rs, existing aqueous/organic and diffraction
references in their own docs. Tests verify finite pressure and gas conservation,
capacity, local transport, salt equilibrium, pure water pH, dissolved oxygen,
and small water compression. Numerical predictions outside calibrated domains
are explicitly estimates; symbolic reaction rates are illustrative only.
