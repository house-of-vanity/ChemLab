# CC0 labware models

Original assets: Tevy, CC0 1.0 Universal (https://creativecommons.org/publicdomain/zero/1.0/).

- Beaker: https://tevy.dev/models/beaker-250-ml/v1/lod0.glb
- Round-bottom flask: https://tevy.dev/models/round-bottom-flask/v1/lod0.glb
- Test tube: one glass tube extracted from https://tevy.dev/models/test-tube-rack/v1/lod0.glb
- Receiver: https://tevy.dev/models/conical-flask-100-ml/v1/lod0.glb

Adaptations: decompressed meshopt/quantized geometry, discarded authored liquid and
texture atlases, extracted one complete tube, normalized each object's body
radius and height, retained glass wall and rim geometry. Runtime glass optics
are supplied by ChemLab. This is rendering geometry, not certified real
glassware; the modeled capacities are defined by the simulation. The integral
liquid profile follows the measured inner-wall rings with a 3% safety inset.

Triangles after conversion: 614 (beaker), 2232 (flask including cork), 448
(individual test tube), 1176 (receiver). Total GLB footprint about 116 KB.

## Port mounting contract

`game/lab_ports.gd` defines every external mating plane as a local pose
(+Y outward, normalized), radius, and actual seat at the connected glass.
For imported glass, side mounting uses measured **outer-wall** rings from the
GLB, while the seat extends through the conservative inner profile. Cap
nozzles seat in the actual cap; the beaker cap descends to its ordinary rim,
not the high point of its spout. The condensate nozzles branch from the
sloping process core beyond the jacket, separate from decorative coolant
nozzles. Both gas sockets are exactly the core ends.

When adding a model, provide its actual scaled interior, outer mounting
profile, and four nonoverlapping `Mount`s. Generate the physical connector
from its seat to mating plane, not from another hand-tuned offset. Register
all physical model/equipment meshes as hose obstacles, excluding diagnostic
geometry and labels. The editor refuses malformed mounting data. Run
`godot --headless --path game res://sandbox.tscn -- --sandbox-port-smoke`
to verify all types, port/mesh/hose alignment, transforms, clearance, routing
around moved equipment, cache stability and explicit blocked-path handling.

The routing is a deterministic rendering approximation, not soft-body
physics: expanded mesh AABBs conservatively bound the glass and equipment;
short port-axis corridors permit only the fitting-neck overlap. A rounded
visibility-graph detour is selected when the original curved hose collides.
If no compact, smooth, clear route exists, the physical hose is hidden and
the existing simulation connection is explicitly marked as route blocked.
Hose and flow sleeve share identical path positions and UV length.
