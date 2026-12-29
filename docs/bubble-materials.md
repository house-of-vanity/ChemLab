# Bubble material references and optical applicability

The shared substance registry contains room-temperature pure-liquid reference points for the visual bubble and thin-film path, not a new chemical model. The current snapshot has 83 identities, 19 of which have a declared ordinary liquid phase. Eighteen have density, dynamic viscosity, liquid-air surface tension and visible refractive index reference data; sulfuric acid has only representative density and viscosity references (different concentration scopes) and is a solute in the existing reduced volume model, not a separate bulk-liquid experiment. Gas, solid, unknown and dissolved-species identities are not automatically assigned liquid-film properties. New substances with these typed liquid reference fields can use the same resolver, without naming them in the renderer.

## Source, precision and applicability

The canonical entries live in `crates/sim/data/substance_properties.json`. Each property has its own unit, actual reference temperature and pressure when provided, source, evidence and optional provenance. The latter distinguishes directly **measured** values, **derived** values (correlation, conversion, or evaluated model; method in notes), **reference** values (standard tables or specific supplier/grade), and **illustrative_estimate** only for a display proxy. Some primary ThermoML measurements include reported uncertainty, in the property's SI unit. A point is not a temperature range or a validated mixture law; no physical solver extrapolation is enabled by this catalog. Unknown fields are not zero.

| Liquid | Reference viscosity, Pa s | Reference surface tension, N/m | Reference optical index n |
|---|---:|---:|---:|
| Water | 0.00089002 | 0.07197 | 1.333 |
| Acetone | 0.000302 | 0.02401 | 1.35605 |
| Ethyl acetoacetate | 0.001581 | 0.0323 | 1.41658 |
| Benzaldehyde | 0.00141 | 0.04004 | 1.54 |
| Acetic acid | 0.001115 | 0.02708 | 1.36969 |
| Ethanol | 0.001084 | 0.02225 | 1.35924 |
| Ethyl acetate | 0.000426 | 0.0237 | 1.3713 |
| Glycerol | 0.90568 | 0.0634 | 1.472 |
| Benzene | 0.00060301 | 0.02873 | 1.498 |
| Toluene | 0.0005522 | 0.02844 | 1.4942 |
| Bromobenzene | 0.00108 | 0.0365 | 1.5577 |
| Bromoethane | 0.000379 | 0.02345 | 1.421 |
| Allyl bromide | 0.000476 | 0.0269 | 1.47 |
| THF | 0.00047 | 0.02698 | 1.40487 |
| Diethyl ether | 0.000235 | 0.016578 | 1.35 |
| Silicone oil (20 cSt representative grade) | 0.019 | 0.021 | 1.4009 |
| Propylene glycol | 0.0486 | 0.036 | 1.431 |
| Triacetin | 0.0174 | 0.03455 | 1.43 |
| Sulfuric acid (solute; concentration dependent) | 0.0238 (100%) | not established in this scope | not established in this scope |

This summary combines different room-temperature points, generally 293–298 K. Consult the per-property metadata for exact conditions and uncertainty. Principal primary data: [NIST ThermoML ester measurements](https://trc.nist.gov/ThermoML/10.1021/je050170x.html), [acetone/ethanol](https://trc.nist.gov/ThermoML/10.1021/je050010l.html), [acetic acid/ethyl acetate](https://trc.nist.gov/ThermoML/10.1021/je0342825.html), [THF](https://trc.nist.gov/ThermoML/10.1021/je700626v.html), [bromobenzene](https://trc.nist.gov/ThermoML/10.1021/je0201828.html), [diethyl ether](https://trc.nist.gov/ThermoML/10.1016/j.fluid.2008.06.014.html), [Dow glycols](https://www.dow.com/documents/117/117-01682-01-a-guide-to-glycols.pdf), [Eastman triacetin](https://productcatalog.eastman.com/tds/ProdDatasheet.aspx?pn=Triacetin+-+Food+Grade&product=71001162), [20 cSt grade wetting](https://doi.org/10.1017/jfm.2022.248), [20 cSt representative optical data](https://www.dow.com/documents/95/95-0/95-515-xiameter-pmx-200-si-fluid.pdf). The silicone grade's dynamic viscosity is derived from 20×10⁻⁶ m²/s × 950 kg/m³; it neither assigns a unique molecular mass nor changes the existing silicone-oil volume model. Glycerol reference viscosity is the existing [Cheng correlation](https://doi.org/10.1021/ie071349z), not a new measurement.

## One display-model path

- Use the accepted simulated gas/boiling activity and actual nonzero liquid fill, not the catalog identity alone, for spawning.
- Viscosity from the existing temperature/composition-aware solver takes precedence. If the solver lacks a calibrated value, a pure-material registry viscosity is a frozen visual proxy. This does not change transport, thermodynamics or chemical quantities.
- Resolve liquid-air tension and density from an existing wetting pair first, then pure-liquid references, and finally generic display values. Attraction to the vessel wall requires the known liquid/gas/wall interface; unknown contact angle is neutral. No new arbitrary mixture model.
- Use the same refractive index reference for the bulk liquid and bubble optics. Web uses the inexpensive RGB interference approximation; RTX uses the same material's index with actual reflected/refracted rays. Unknown indices retain the explicit render fallback.
- Persistent foam or an oil slick on water is not proved by low surface tension, large viscosity, or a hydrocarbon label. The optional normalized `film_stability` is a presentation-only coefficient that requires independent empirical support or an explicitly labelled educational proxy. Missing stability means ordinary short-lived films, not a measured zero. Phase notes in the Registry Explorer state that fallback. The renderer is not solving film thickness at molecular scales; no accurate foam lifetime is asserted.

## Laboratory video and research references

- [APS Gallery of Fluid Motion: Internal Flow in a Bubble Bursting at an Interface](https://apps3.aps.org/meetings/dfd-2025/692e39e8a7f805227b16fee3), Shabtay & Jacobi (2025): high-speed observation of a cap forming and a thinning sheet tearing in viscous silicone oil. The experimental grade is 1000 cSt, distinct from the simulator's 20 cSt grade.
- [APS: Visualisation of silicone oil droplets](https://gfm.aps.org/meetings/dfd-2019/5d802846199e4c429a9b3179): measured optical interference during spreading and viscosity-dependent fingers. Not evidence of stable gasoline foam.
- [APS: Placing Marangoni instabilities under arrest](https://gfm.aps.org/meetings/dfd-2015/55f5afd469702d060d8e0300): actual soap-film flows and moving iridescent fringes. A stabilized film differs from clean pure oil or water.
- [Compound jetting from bubble bursting at an air-oil-water interface](https://www.nature.com/articles/s41467-021-26382-w) is an actual experiment on oil-covered water; thickness/viscosity affect breakup, so the behavior is interface-specific.
- [Effects of viscosity on bubble coalescence at a free surface](https://doi.org/10.1016/j.ces.2005.04.077): experiments and CFD quantify longer coalescence times in more viscous silicone oil.
- [The Cheerios effect](https://people.maths.ox.ac.uk/~vella/cheerios.html): capillary clustering and wall attraction arise through deformation of the liquid interface, including the familiar accumulation of bubbles near a wettable wall. This is not a guarantee for all wall/liquid pairs.
- [Belcour & Barla (SIGGRAPH 2017)](https://belcour.github.io/blog/research/publication/2017/05/01/brdf-thin-film.html) and [Khronos iridescence specification](https://github.com/KhronosGroup/glTF/tree/main/extensions/2.0/Khronos/KHR_materials_iridescence) motivate angle/thickness-dependent colors. This project's bounded three-band implementation is original and approximate, rather than the full spectral model.

All observations above are references for a virtual educational renderer; no video asset or experimental procedure is shipped.
