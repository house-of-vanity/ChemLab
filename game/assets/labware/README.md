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
