# Condensation and wetting display model

The wall renderer uses the solver’s available vapor inventory, positive net condensate flux, and eight wall-temperature bands. It evaluates supported pure-component saturation references from the shared phase registry; no unregistered mixture saturation law is inferred. An 8×8 cumulative film proxy is quantized identically for WebGL and RTX. Larger drops transfer volume out of the film, coalesce in adjacent bounded cells, drain under gravity and clear the local film. This visual allocation does not create or debit a second solver inventory. Liquid wall-feed demonstrations use the quantity accepted by the normal solver.

Water, silicone oil and glycerol use sourced bulk properties, and available registered wetting pairs determine their cap footprint. The reduced mobility follows material density, viscosity, surface tension, and contact-angle/pinning dependence; absent interface evidence uses a neutral bounded display assumption. Geometry, drainage and film clearing are not calibrated contact-line CFD or time-accurate condensation kinetics. No claim of boiling silicone oil is made.

## Scientific references
- Breath Figures: https://doi.org/10.1103/PhysRevLett.57.1433
- Dropwise condensation nucleation, growth and coalescence: https://pmc.ncbi.nlm.nih.gov/articles/PMC2631394/
- Kinetic drop friction: https://www.nature.com/articles/s41467-023-40289-8
- Inclined viscous drops and boundary contact angles: https://labo.msc.u-paris.fr/~daerr/reprints/Rio-et-al_boundary-contact-angle-drop_PRL2005.pdf
- Aqueous binary surface tension models: https://pmc.ncbi.nlm.nih.gov/articles/PMC10132450/
- NIST ThermoML surface tension references: https://trc.nist.gov/ThermoML/10.1021/je049955d.html

## Visual reference list
Links are selected descriptions for inspection; not a claim that recordings were watched or quantitatively measured. The shader/geometry implementation is original and does not reproduce source footage.
1. Drop/film laboratory setup: https://www.youtube.com/watch?v=HxScSg7JdYw
2. Slow-motion steam behavior: https://www.youtube.com/watch?v=npkBC4GYodg
3. Slow-motion boiling: https://www.youtube.com/watch?v=0xcxumccf8Q
4. 3D imaging of condensing drops: https://www.youtube.com/watch?v=lNi9tlSQwTc
5. Condensation time lapse: https://www.youtube.com/watch?v=YKv6jPRCTQk
6. Dropwise versus filmwise condensation: https://www.youtube.com/watch?v=9PBOt4kkCfU
7. Laboratory condensation: https://www.youtube.com/watch?v=SIxvEyT8s8Y
8. Superhydrophobic special-case coalescence (not ordinary glass): https://www.youtube.com/watch?v=ZObsVP13xpE
9. Running drops on glass: https://www.youtube.com/watch?v=gDXAhs4KGDQ
10. Boiling nucleation: https://www.youtube.com/watch?v=nBpWmPdWJzc
11. Water/oil viscosity comparison: https://www.youtube.com/watch?v=_WaMi0_O-Os
