# Common molecular transport

The coarse-grained Brownian limit is Fick's law, not random displacement of a
voxel or arbitrary visual jitter. Uniform-media mean squared displacement
is 2 D t per axis (3-D radial MSD 6 D t).
[NIST diffusion theory](https://www.ctcms.nist.gov/potentials/iprPy/calculation/point_defect_diffusion/theory.html)
and [NIST diffusion equation](https://www.ncnr.nist.gov/summerschool/ss07/NSE_2007_for_printing.pdf).

The shared diffusion module centralizes the dimensionless face coefficient,
signed flux and exact symmetric pair exchange. Liquid solute, miscible
layers, passive gas and CPU vapor transport reuse it. Each solver retains its
measured or explicitly approximate material coefficient, geometry and
conservation rules. Immiscible phases do not become miscible by Brownian
motion, and closed walls remain impermeable. The GPU vapor implementation
uses the same explicit Fick coefficient in GLSL. Lumped well-mixed experiments
have no resolved spatial field yet.

The aqueous solver uses a reference effective dilute-solute D=1e-9 m²/s
with a relative water T/viscosity correction. This is a reduced model,
not independent ionic diffusivities. At 60 s the reference one-axis RMS
is 0.346 mm (3-D radial RMS 0.6 mm). Neither the shader nor the clock changes D.
The 48×40×48 aqueous mesh resolves 2.5 mm rather than 5 mm while retaining
the physical chamber size. Distillation/gas grids remain at 5 mm for now.
An optional still-liquid wait advances actual model time, with two-second
stable thermal and molecular steps only when granules are dissolved and the
free surface is settled; otherwise it runs normal small steps.


## Residual liquid motion and buoyancy

Two stateful amplitudes supply existing tangential rings and vertical return plaquettes.
Their interval-average response to magnetic drive uses an exact exponential approach/decay.
Spin-up constants 0.28 and 0.85 model seconds; shutoff constants 4 and 2.5 s at 25 C,
scaled by the water mobility approximation. These are deliberately illustrative time
constants, not a fitted velocity field. CPU and GPU use the same two scalars per tick,
while GPU processes all spatial cell exchanges in its existing batch. No additional
field readback is required. Pause, reset and backend switching preserve or reset
the same drive state as appropriate.

Natural convection is a reduced conservative exchange across the existing vertical
neighbor pairs, active only for an unstable density inversion. A linear density
contrast around room temperature uses representative coefficients (0.044 per mol/kg
analytical sodium, 0.060 per mol/kg analytical sulfate, 0.00025 per K; dilute
approximations, not a full mixed-electrolyte density model). See [Clegg & Wexler,
2011](https://doi.org/10.1021/jp108992a), [IS 4016 density tables](https://law.resource.org/pub/in/bis/S02/is.4016.2002.pdf),
and [IAPWS water properties](https://mail.iapws.org/relguide/fundam.pdf).
Free-fall and viscous speed estimates bound equal-volume exchanges; a stable dense
bottom layer is not artificially stirred. The physical mechanism is documented in
[Solutal convection induced by dissolution](https://doi.org/10.1103/PhysRevFluids.4.103801)
and [Turbulent solutal convection and surface patterning in solid dissolution](https://doi.org/10.1103/PhysRevE.54.486).
This is not a Navier-Stokes or double-diffusive convection solver and has no
experimentally calibrated flow rate. Energy and species are exchanged conservatively;
separate Brownian/Fickian diffusion continues in stable still liquid.
