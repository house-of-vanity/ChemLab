# Connected water-to-carbon-dioxide scene

The new sandbox preset is a single connected graph, not separate scripted demonstrations. Warmed water in the first vessel feeds a vertical water-only staged condenser and final cool glass tube. The stage sump has a real gravity return link to the boiler; the final cooler feeds the downstream receiver. Actual condensed water drains downhill into a vent-open receiver. The dry material inventory is inactive until liquid water arrives. Its symbolic carbon dioxide product can traverse a connected gas port and dissolve into the vent-open indicator vessel. Motion, Temperature, Contents and pH show the same state, rather than a duplicated visual animation.

Sucrose is a benign nonvolatile solute in the boiler; helium is an inert gas tracer in the indicator headspace. Both use the shared registry/mixture models when integrated. The source salts/sugar remain in their inventory instead of being assigned to a made-up volatile stream. The indicator demonstrates the reduced existing Henry exchange and charge balance in the receiving water.

## Model scope

The wet-contact rule is an explicitly illustrative generic inventory reaction in `chemistry/classroom.rs`. Citric acid and calcium carbonate have a balanced formal calcium citrate, water and carbon dioxide product ledger. The rate law is a dimensionless contact relaxation, **not measured kinetics**. The condensed calcium citrate product is symbolic; citrate species, hydration, solubility and reaction energetics are not solved. Dry inventory, absent reactants, disabled chemistry or a closed vessel produce no reaction through this model. The two downstream vessels have open vents. The virtual rate is throttled at the room-air reference headspace occupancy, rather than producing a high-pressure reaction. This is a virtual educational scene, not an experiment recipe, a pressure estimate or laboratory operating advice.

Sources for qualitative chemistry and product identity:

- [21 CFR 184.1195, calcium citrate identity](https://www.ecfr.gov/current/title-21/chapter-I/subchapter-B/part-184/subpart-B/section-184.1195).
- [PubChem, calcium citrate](https://pubchem.ncbi.nlm.nih.gov/compound/Calcium-citrate).
- [Exploratorium, Shell Shifts](https://www.exploratorium.edu/snacks/shell-shifts), classroom carbonate and acid behavior.
- [Purdue chemistry, carbon dioxide and water](https://chemed.chem.purdue.edu/genchem/demosheets/18.2.html).

## Verification

- `cargo test -p chemlab-sim chemistry::classroom`: reaction disabled when dry or closed; bounded accepted extent and C/H/O/Ca conservation.
- `cargo test -p chemlab-sim --test sandbox connected_classroom`: checks actual condensation, liquid drainage, carbon dioxide gas transport and absorption, water/product balance including ambient boundary, and open vessel pressure bounds.
- `Godot --headless --path game res://sandbox.tscn -- --sandbox-connected-smoke`: checks the real preset graph, valid geometry, drainage, gas and product inventory, and indicator pH response. The final five-vessel graph passed native Godot with actual reflux, drainage, gas and product inventory, and minimum modeled pH about 5.82. Chrome desktop and a portrait mobile emulation also loaded the live scene and displayed measured throughputs.

Full multi-volatile rectification requires separate equilibrium data and a coupled staged model. A water-only condenser is not claimed to rectify multiple volatile components.
