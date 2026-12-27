# ChemLab Sandbox

## Interaction contract
A single workbench, categorized/searchable material palette and contextual
inspector. Click grid to place, drag to reposition, click two matching ports to
connect; Escape/right click cancels. Two top gas ports and two side liquid
ports per vessel. A tube owns two distinct compatible ports and can be
removed; liquid pumps have an explicitly signed rate. New vessels and condenser begin evacuated and sealed, not open. Admit room
air, seal without removing gas, or evacuate explicitly. Open pour and sealed
transfer are different actions; choose mL, All, or Fit and preview the accepted
volume and remainder. A 10% nominal headspace is reserved by the reduced
model; known gas and condensed-phase additions and closed transfer previews are
also limited by an illustrative 1000 kPa input domain (not a strength rating). Closed vessel gas is conserved; open gas exchanges with a tracked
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


## Workbench UI and direct manipulation

The scene uses a perspective orbit camera and common lathe profiles; the
horizontal liquid level is the inverse of the integrated interior volume,
not a height-proportional cylinder. Diagnostics stay inside the same profile.
A Reset confirmation clears the whole virtual workbench. The selected vessel
has a distinct ring, name and actual temperature. The Vessel, Contents and
Transfer inspector tabs keep detailed data out of the primary interaction view.
Pour mode picks source and destination visually; compatible port markers
distinguish gas and liquid. A liquid pump is not offered for gas connections.

Condenser is an evacuated glass-jacket component with a prescribed cooling
reservoir. Its outlet drains collected condensate through a connected liquid
tube; the gas port uses the existing finite gas exchange. A safe water-only
test checks cooling, collection in a receiving vessel and total water balance.
This is a reduced well-mixed transfer model, not a calibrated distillation rate
or a heat-exchanger CFD model.

Raw screen touch and screen drag feed the reusable lab_gestures recognizer.
One finger orbits empty space, or moves an already-selected vessel; a tap
selects/places/connects. Two fingers pan and pinch about their centroid; a
multitouch release never commits a tap. Native pan/magnify gestures and
precision wheel factors are handled separately. Synthetic mouse events from
touch are ignored only in world interaction, leaving ordinary GUI buttons
accessible. Mobile layout uses CSS logical viewport dimensions on Web and
collapsible Parts/Materials/Vessel drawers, plus a common compact scene menu.
Desktop retains its full inspector layout. Browser emulation is not a physical
iOS/Android device test.

References: [OpenAI game UI frontend skill](https://github.com/openai/plugins/blob/main/plugins/game-studio/skills/game-ui-frontend/SKILL.md),
[Xbox accessibility guideline 114](https://learn.microsoft.com/en-us/xbox/accessibility/xbox-accessibility-guidelines/114),
[Godot touch](https://docs.godotengine.org/en/stable/classes/class_inputeventscreentouch.html),
[drag](https://docs.godotengine.org/en/stable/classes/class_inputeventscreendrag.html),
[gesture](https://docs.godotengine.org/en/4.8/classes/class_inputeventgesture.html).

## Prepared interactive experiments and flow overlays

The 13 selectable workbenches (including Free lab) are declarative arrangements
of the same vessels, ports, equipment, and material ledger. Their prepared
liquids are initialized uniformly; all later doses enter locally and remain
subject to transport. Reset reconstructs the selected arrangement. Physical
world-space notes have editable, named actions and turn Done only when the
requested operation has accepted material or changed the apparatus. Clicking a
vessel opens its compact action menu; Pour targets another vessel and clamps
the requested millilitres by the chosen open/sealed mode and destination
capacity. A sealed transfer requires a matching liquid connection.

The opening boundary and air–water mass transfer are distinct finite processes.
Henry equilibrium uses measured solubility reference data; the reduced
surface-transfer coefficient, effective surface geometry and mixing multiplier
are explicitly illustrative, not calibrated kinetics. No random mass changes.
Gas-pressure overlay is based on a fixed logarithmic absolute-kPa scale.
Red arrows depict actual signed net flows and the existing reduced swirl/turnover
amplitudes, not a resolved 3D vector field. Blue condensate arrows and occasional
wall drip markers appear only while net water vapor condensation is positive;
wall deposition direction is illustrative, not resolved CFD.

The bounded liquid renderer uses each vessel's measured inner profile from the
CC0 Tevy models, with a procedural fallback and a separate condenser geometry.
Optical tint derives from trilinearly sampled local pH; numerical bulk pH is
shown separately. See game/assets/labware/README.md for model provenance.
Composition summaries group explicitly indicated phases; unclassified legacy
snapshots retain their original accounting basis instead of fabricating phases.

Native review smoke: `godot --headless --path game res://sandbox.tscn -- --sandbox-review-smoke`.
The compatibility-rendered visual test `--sandbox-review-preview` opens the
3D note action and transfer sheet; it writes before/after screenshots to
Godot user data. The older scene-specific physical models remain available;
the Sandbox reuses its reduced shared kernels, not all of their detailed solvers.


Motion now has three independently rotating low/middle/high streamlines. Their
0–100% readouts are reduced relative activity estimates from the existing
dimensionless swirl and turnover fields: stirred motion is bottom-driven and
a surface transfer impulse is top-weighted. These are visualization profiles,
not resolved local velocity in metres per second. Rotor and arrows share the
same signed rotation; the actual inertial decay controls angular motion and a
smooth opacity ramp down to zero. See `--sandbox-motion-smoke` for drive,
height-profile, direction and stop regression.


Every link has an independent normally-open valve. A closed valve leaves
its ports occupied but prevents all gas transfer, liquid pumping, passive
condenser drainage and manual sealed pouring through it. Reopening retains
the original topology and pump settings. Motion chevrons move on thin inner
tubes made from the same cached curved hose spine, using signed accepted
flows; condensation paths follow the vessel's actual inner radius profile.
The animated masks are shader parameters, not per-frame rebuilt hose meshes.


Connector tooltip records are actual signed per-species net transfers from
each solver step, grouped by phase, including separate opposite species
directions in gas diffusion. Manual transfers use the actual accepted
receiver delta and modeled action interval. No gas volume is inferred unless
state is defined; the displayed gas rate is mmol/s and liquid rate mL/s.
An opened vent exposes its actual per-species IN/OUT flux. Its diagnostic
near-port cube has 5 x 5 x 5 cells in a nominal 10 cm air region, at a fixed
25 C and 101.325 kPa humid-air reference. Only emitted excess species receive
bounded conservative donor-cell outward advection and representative diffusion.
Escaping tracer is recorded separately from the main reservoir ledger
(no feedback/double counting). Cell fractions are normalized reference-air
mixture estimates, not measured local plume pressure or resolved CFD. Amber
diagnostic cells are only shown in Motion; ordinary colorless gases have no
invented fog. Desktop hover and touch can use the same molecule_slot_at API.
