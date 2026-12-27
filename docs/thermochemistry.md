# Thermochemistry and temperature-dependent kinetics

## Scope and units

The primitives are in `chemlab_sim::thermochemistry`. Amounts are physical moles, energy J, temperature K, heat capacity J/K (molar data in J/(mol K)). They are **not** a real-life synthesis recipe or a validated kinetic model. The existing esterification scene uses normalized model amounts and dimensionless time; there is no fitted activation energy, experimental rate constant or mixture excess-enthalpy model for that scene. Its reference heat is descriptive, per standard-state reaction mole. Its simulated clock is not laboratory seconds.

The generic Hess-law sum computes ΔrH° = Σ ν_i ΔfH_i° with negative coefficients for reactants, positive for products. Extent multiplied by −ΔrH is sensible heat released (negative for heat absorption). Additive molar Cp is an ideal constant-composition approximation. The adiabatic helper conserves chemical formation plus sensible enthalpy even when Cp changes due to reaction. This assumes ideal mixing, constant pressure, constant per-species Cp near 298 K, no latent heat/external exchange; real mixed states can require excess enthalpy and phase equilibrium. A simulation must reject temperatures outside each actual material's phase/property validity range rather than applying these reference values indiscriminately.

## Data and independent reference checks

Pure-liquid standard-state enthalpies (298.15 K, J/mol) chosen from independent combustion-derived experiments listed by NIST SRD 69; Cp near the same temperature is measured. Four records use the same ordering as the Ester scene:

| Species | Formation enthalpy J/mol | Cp J/(mol K) | Source |
|---|---:|---:|---|
| Acetic acid | −483520 | 123.1 | [NIST](https://webbook.nist.gov/cgi/cbook.cgi?ID=C64197&Mask=2); Steele et al. 1997 combustion; Martin and Andon 1982 calorimetry |
| Ethanol | −277600 | 112.4 | [NIST](https://webbook.nist.gov/cgi/cbook.cgi?ID=C64175&Mask=2); Green 1960 formation revision; Petrov et al. 1989 Cp |
| Ethyl acetate | −478820 | 169.6 | [NIST](https://webbook.nist.gov/cgi/cbook.cgi?ID=C141786&Mask=2); Fenwick et al. 1978 combustion; Costas and Patterson 1985 Cp |
| Water | −285830 | 75.38 | [NIST](https://webbook.nist.gov/cgi/cbook.cgi?ID=C7732185&Mask=2); Cox et al. CODATA 1984; Chase 1998 JANAF |

Reference esterification enthalpy −3.53 kJ/mol by the Hess cycle. Independent reverse reaction data from Wadso (1958), tabulated in the [NIST reaction thermochemistry database](https://webbook.nist.gov/cgi/cbook.cgi?ID=C141786&Mask=A), report liquid hydrolysis +3.7 ± 0.2 kJ/mol. Difference 0.17 kJ/mol is within 1.2 kJ/mol acceptance band (component formation uncertainties approx. 0.9 kJ/mol combined plus hydrolysis uncertainty). No fit to the hydrolysis result was made. Gas-phase reaction data do not apply to this liquid model.

Water formation in vapor phase is −241826 J/mol, [NIST CODATA review](https://webbook.nist.gov/cgi/cbook.cgi?ID=C7732185&Mask=1). Difference to liquid gives 44.004 kJ/mol standard vaporization. Independent historical NBS saturation calorimetry table 2 (Osborne, Stimson and Ginnings, 1939) at 25 C reports 583.2 IT calorie/g, about 43.98 kJ/mol. The test allows 0.1 kJ/mol for rounding, different pressure standard states and vapor nonideality; see [original publication](https://nvlpubs.nist.gov/nistpubs/jres/23/jresv23n2p261_A1b.pdf). This tests reference-state Hess-law bookkeeping, not the full grid phase transport at 100 C. The test suite also compares the listed Cp with independent alternate calorimetry in NIST compilations and verifies reversible energy conservation across a changing composition.

## Temperature-dependent rate model

The helper uses IUPAC's [Arrhenius equation](https://goldbook.iupac.org/terms/view/A00446) in a ratio form: k(T)/k(Tref) = exp[(Ea/R)(1/Tref − 1/T)]. The same experimentally measured apparent activation energy and pre-exponential factor must be valid in the temperature interval. Numerical inputs outside finite positive Kelvin or |log ratio| > 50 return None, never silently change the physics or return infinite rates. The latter bound is a numerical validity choice, not a safety limit. Analytic reciprocal and log-slope tests check the formula; no experimental kinetic validation is claimed for the uncalibrated ester simulation. Signed apparent activation energies can be provided when supported by empirical data.
