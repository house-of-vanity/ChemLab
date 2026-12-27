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
The 36×30×36 aqueous mesh resolves 3.33 mm rather than 5 mm while retaining
the physical chamber size. Distillation/gas grids remain at 5 mm for now.
An optional still-liquid wait advances actual model time, with two-second
stable thermal and molecular steps only when granules are dissolved and the
free surface is settled; otherwise it runs normal small steps.
