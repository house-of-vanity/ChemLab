# Finite CO2-water exchange, reference range 15-35 C

This is a dilute, well-mixed, two-reservoir educational model. The gas reservoir
is fixed at ordinary dry reference-air composition, initially 400 ppm CO2, at
25 C and 101325 Pa. The liquid is modeled as pure water. The only controls are
bounded temperature, time and three virtual starting inventories (absorption,
desorption, pre-equilibrium); there is no pressurization control. The reference
air is a model composition, not current atmospheric measurements.

## Physical quantities and validation

Use molality, not molarity. The NIST Chemistry WebBook SRD 69 [CO2 Henry data](https://webbook.nist.gov/cgi/cbook.cgi?ID=C124389&Mask=10)
provides the reference solubility coefficient `0.034 mol/(kg bar)` and
temperature parameter `2400 K`. The code converts bar to Pa and evaluates the
van't Hoff-style temperature dependence in absolute kelvin. It rejects values
outside the verified 15-35 C range and the virtual thermostat clamps to that
range. Partial pressure is obtained by the ideal-gas relation for each gas
constituent; total dry pressure is their sum, using the same gas constant and
reference atmospheric fractions as the other ChemLab modules.

Independent tests compare the reference curve to original measurements:

* Postigo & Katz, J. Solution Chem. **16**, 1015-1024 (1987),
  [IUPAC-NIST SRD 106 dataset](https://srdata.nist.gov/solubility/sol_detail.aspx?sysID=62_59).
  The measured Henry volatility coefficients at 15, 20, 25, 30 and 35 C are
  123.7, 143.3, 165.5, 188.8 and 211.7 MPa. These are converted to infinite-dilution
  molality/Pa using water molar mass. Allowed difference from the independent
  measurements: 2.5%; original solubility uncertainty is about 1%.
* Curry & Hazelton, JACS **60**, 2271-2273 (1938),
  [IUPAC-NIST SRD 106 dataset](https://srdata.nist.gov/solubility/sol_detail.aspx?sysID=62_29).
  The researchers report 0.0337 mol/kg at 25 C and 101325 Pa CO2 partial pressure.
  The reference value comparison is confined to the unit test, and accepts 2.5%
  difference to allow independent measurements and the idealized coefficient.
  It is not a setup recommendation or a simulated high-CO2 preset.

## Conservative exchange and computational cost

Let `N` denote the fixed total exchangeable CO2 amount, `n_l` the dissolved
amount, `b` the coefficient relating dissolved equilibrium inventory to gas
inventory (from water mass, Henry coefficient and ideal dry gas law). The
finite-reservoir equilibrium is `n_eq=N*b/(1+b)`; transfer relaxes towards it.
The linear ODE is integrated analytically: the bounded extent is proportional
to `-expm1(-k*(1+b)*dt)`. Each advancement therefore remains positive and
conserves exchangeable CO2, and steps of different durations follow the same
trajectory at fixed temperature. The cost is O(1), without iterative substeps.
Transfer rate `k` is deliberately illustrative, because no interfacial area,
flow or measured mass-transfer coefficient is included. The time display is
model seconds, not a calibrated real-vessel kinetic prediction.

CO2* is physical neutral dissolved CO2 (including the small hydrated fraction),
not dissolved inorganic carbon. Dissociation into bicarbonate/carbonate, pH,
water vapor, real-gas fugacity, salinity and heat of absorption are not modeled.
The temperature is externally imposed, not calculated from heat. The Henry fit
is a reference model for dilute freshwater near ambient temperature and gas
pressure, not a process design or pressure safety predictor.
