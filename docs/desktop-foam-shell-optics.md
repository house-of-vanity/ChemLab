# Desktop foam shell optics

The existing reduced gas-retention/foam-height model remains authoritative.
The desktop mesh is one closed envelope; it is not another liquid, a
population of overlapping spheres, or an additional chemical phase. The
existing open caps and wall film instances retain their own lifetimes,
population and liquid-cap suppression. Web and mobile keep the existing
low-cost geometry and material.

* A reduced bore clearance of 0.006 + 0.10 cell diameter places the shell
  near the wet vessel wall but avoids coincident dielectric surfaces.
  Existing wall film caps use the actual smaller clearance for their depth.
  The underside follows the existing liquid meniscus rise (bounded by
  0.018 scene units and 20% of reference height), with a smooth peripheral
  blend and matching closed side ring. This is a display boundary only.
* The underside has a stationary smooth negative relief, bounded to
  0.00008 scene units and 0.8% of reference height; no liquid bubble
  transport under the shell is simulated by this relief. The top has
  rounded broad lobes plus existing growing/popping explicit hemispheres.
  The broad lobes are bounded to 0.005 scene units, 19% cell diameter and
  12% reference height. Both perimeter rings are sealed; the 48-sided
  mesh has 16 upper and 8 lower cap rings, and rebuilds only on existing
  quantized extent/cell changes or a material meniscus change.
* Legacy RTX keeps its existing dielectric medium and diffuse/transmitted
  split, but shades the underside with a finer stationary field and small
  bend. The upper field moves and retains the optical film response.
  Native PT uses a non-emissive, lit, two-sided premultiplied alpha
  material using the same solver wetness, tint, cell size and optical
  clear fraction. It adds a bounded 3x3 nearest-cell field at each visible
  material hit, with weak underside slope and larger top curvature.
  This is transparent interface shading, **not** verified native
  participating-medium scattering or refractive caustics. Hardware PT/RR
  transport and frame cost require visual A/B on the NVIDIA fork.

Headless foam_shell_smoke.gd checks microscopic underside relief,
top relief, wet contact height, bore containment, mesh index/vertex
budget, sealed two-triangle edge incidence and unchanged mesh on a
stable state. The preexisting optical continuity and polish smoke tests
also pass with the new geometry. Actual GPU rendering and shader cost
were not measured in this isolated worktree.
