# Grignard: closed inventory runtime

This is an educational, normalized-extent model. The same Rust inventory
type can be reused by other virtual experiments. Play advances the
formal reaction extents continuously; the four compartments include three
visible vessels and an explicit reserve. Mass and element inventories are
conservative throughout, not copied between vessels. Mg and other species
visuals scale from inventory. Real view is neutral; Debug colors encode
formal species fractions, not measured spectroscopy.

## Independently sourced reference data

- [CIAAW standard atomic weights](https://www.ciaaw.org/atomic_weights4.htm)
  supply the formula-mass weights.
- [NIST bromobenzene](https://webbook.nist.gov/cgi/cbook.cgi?ID=C108861):
  157.008 g/mol; [NIST acetone](https://webbook.nist.gov/cgi/cbook.cgi?ID=C67641):
  58.0791 g/mol.
- [NIST THF](https://webbook.nist.gov/cgi/cbook.cgi?ID=C109999): 72.1057 g/mol;
  [NIST diethyl ether](https://webbook.nist.gov/cgi/cbook.cgi?Name=diethyl+ether):
  74.1216 g/mol; [NIST toluene](https://webbook.nist.gov/cgi/cbook.cgi?ID=C108883):
  92.1384 g/mol. Toluene is a catalog identity, not a validated reaction medium.
- [NIST 2-phenylpropan-2-ol](https://webbook.nist.gov/cgi/cbook.cgi?ID=C617947):
  C9H12O, formal identity of default product.

Tests compare five formula masses independently against NIST to 0.01 g/mol;
27 catalog combinations are checked at 600 fractional states each for atom
and mass conservation, nonnegative stocks, and no duplication in transfers.

## Boundaries

The time coordinate is dimensionless, not a calibrated reaction time.
No working quantities, realistic yields, ignition behavior, iodine activation,
air/solvent compatibility, heat generation, vapor pressure, optical spectra,
gas-liquid coupling, isolation, purification or partition efficiency are
predicted. The formal salt ledger is bookkeeping; the last vessel shows an
inventory transfer, not a calculated physical phase. Rendered fill heights
are normalized inventory proxies, not calculated liquid volumes. The common
inventory solver is currently CPU; GPU rendering is not GPU chemistry.
