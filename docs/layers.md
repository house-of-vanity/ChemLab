# Stratified liquid column

## Godot bridge API
LayerWorld.reset(), reset_empty(), add_liquid(species:int,model_ml:float)->float (accepted model reference mL), set_temperature(celsius:float)->bool (20–30 C), advance(dt:float,stir:float) (seconds; stir 0..1), stats()->PackedFloat32Array, fields()->PackedFloat32Array.
Species 0 water, 1 glycerol, 2 silicone oil. Initial 150 mL each; volume capacity ~905 mL. 40 equal-height spherical slices, bottom to top. Fields stride 6: [water fraction of filled liquid, glycerol fraction of filled liquid, oil fraction of filled liquid, fill fraction of slice capacity (0..1), density kg/m3, effective dynamic viscosity Pa s].
Stats [water reference mL,glycerol reference mL,oil reference mL,T C,time s,total model mL,capacity model mL,water density kg/m3,glycerol density kg/m3,oil density kg/m3,water viscosity Pa s,glycerol viscosity Pa s,oil viscosity Pa s,aqueous mixing index 0..1,oil separation index 0..1].
Physical flask radius 0.06 m; cell interface heights are equally spaced. Render the fill fraction as a spherical-cap-volume fraction within each slice, or linear interpolation as a display approximation.
## Scientific references and scope
- Shin-Etsu KF-96 silicone fluid performance data, pp. 2, 8, 13, 25: https://www.shinetsusilicone-global.com/catalog/pdf/kf96_e.pdf . Grade KF-96-100cs: 965 kg/m3 and 100 cSt at 25 C; manufacturer tables for viscosity ratio 1.71 at 0 C and 0.646 at 50 C, density ratio 1.023 and 0.978. Interpolate viscosity logarithmically and density linearly only over 20–30 C; not measured at every intermediate point. Table 15 lists water/glycerin immiscibility.
- Independent comparison grade Dow XIAMETER PMX-200 100 cSt technical sheet: https://www.dow.com/en-us/pdp.xiameter-pmx-200-silicone-fluid-100-cst.01013190z.html (density ~964 kg/m3, viscosity 100 cSt). Cross-grade proxy is not a claim of exact identity.
- Water and glycerol aqueous density/viscosity use the already benchmarked IAPWS/Cheng/Volk & Kahler thermophysical correlations in docs/materials.md.
- Primary water–glycerol measured mutual diffusion endpoints at 25 C: https://pubs.acs.org/doi/pdf/10.1021/je9501705 (9.28e-10 m2/s at 2 wt%, 1.63e-10 at 80 wt%). Log interpolate between those two; clamp beyond (not calibrated pure glycerol limit), approximately scale by T / water viscosity. Additional measured system study https://pubs.acs.org/jceaax/article/49/6/1665/3709887/Diffusion-Coefficients-for-the-Binary-System .
- Fixed-volume conservative reference parcels: reference mL are pure volumes at 25 C, hence mass conserved with fixed species reference densities. Local aqueous density includes evaluated contraction in the property correlation, but physical geometrical contraction/expansion is not modeled. Model starts as three distinct layers, not a three-phase equilibrium; diffusion only mixes the aqueous species. Aqueous density inversions overturn by exchange of whole parcels, not sorting molecular species. Oil rises only by exchanging volume with aqueous liquid above. No artificial reverse segregation of water/glycerol.
- Low Reynolds transport scale: rigid-sphere Stokes terminal velocity (2/9)g Delta-rho r^2 / mu with assumed radius 0.15 mm and Re <= 0.5. This is an effective mobility scale, not a prediction of droplet-size distribution, coalescence, emulsification, actual settling time or turbulent CFD. The bottom stirrer now drives an upstream, local activity field with viscosity-dependent mobility and damping. Activity is transported from the previous neighboring layer; pairwise exchange is conservative, red/black, and equal-volume. Under fixed virtual drive, high viscosity suppresses the upper active region. This is a reduced-order closure, not measured impeller hydraulics or a vector velocity field. Experimental evidence of isolated zones in viscous Newtonian stirred tanks: https://www.sciencedirect.com/science/article/abs/pii/S0009250903005451 and https://www.jstage.jst.go.jp/article/jcej/34/5/34_5_574/_article . The qualitative trend is supported, not quantitative calibration to this flask. Density overturning and molecular diffusion remain active even outside the stir field. The visual flow overlay is calculated local activity and phase, not literal fluid trajectory. The game clock is useful for comparison but kinetics are not experimentally calibrated.
- The color visualization describes volume-averaged composition; no molecule/particle dynamics. Mixed-cell effective viscosity is a logarithmic phase-weighted diagnostic only (not emulsion rheology), local aqueous viscosity used by transport. The aqueous mixing index uses normalized composition variance and oil separation index uses vertical inversion pairs; these are diagnostic quantities, not physical kinetic constants.


## GPU backend

The Viscosity scene accepts the global CPU/GPU solver preference. The GPU
backend stores all 40 layer inventories, stirring activity, rotation phase
and sweep parity in one persistent device buffer. The same ordered reduced
model is used: propagation from the prior agitation state, red/black equal
parcel exchange, alternating face sweep, low-Reynolds settling, and molecular
diffusion. One GPU invocation owns the column; ordered dependencies preclude
a parallel face pass without changing the existing discretization. This small
model therefore does not promise a GPU speedup. It does avoid host simulation
between ticks.

The temperature-dependent reference constants are evaluated at input time on
the CPU; the GPU evaluates local mixture density, viscosity and flux functions.
The stable small-argument exponential difference prevents Fick transport from
rounding to zero in float32. At display refresh or an input/backend transition,
the CPU checks each slice volume, total species inventories, agitation and
phase; only roundoff-sized residuals are repaired in the host checkpoint
without changing slice volumes. Failed checkpoints replay the pending ticks
on the CPU reference and show explicit fallback. The host checkpoint is not
uploaded between normal GPU ticks.

GPU parity/switch integration entrypoint:
`res://layers.tscn -- --layers-gpu-smoke` (Forward+). CPU fallback:
`res://layers.tscn -- --layers-smoke` (Compatibility). The GPU test exercises
three temperatures, stirring/rest, inventory input and live solver switches.
