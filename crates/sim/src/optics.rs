//! Spectral absorption and areal phase reflectance. No rendering dependency.
//! Each channel is one caller-specified narrow wavelength band, not an RGB color.

/// Thermodynamic acid dissociation pKa of dilute aqueous bromothymol blue (BTB).
/// Shimada & Hasegawa, Spectrochim. Acta A 185 (2017), 104-110.
pub const BROMOTHYMOL_BLUE_PKA: f64 = 7.5;
pub const BROMOTHYMOL_BLUE_PEAKS_NM: [f64; 2] = [433., 615.5];
pub const BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL: f64 = 0.62440;

/// A measured *solution* reference point at a specified pH, not the extinction
/// coefficient of an isolated protonation state. A1%/1cm is the specific
/// absorbance normalized to 1 g/100 mL and a path length of 1 cm.
#[derive(Clone, Copy, Debug)]
pub struct AbsorptionReference {
    pub ph: f64,
    pub wavelength_nm: f64,
    pub specific_absorbance_1pct_1cm: f64,
}
impl AbsorptionReference {
    /// Effective molar decadic coefficient at this condition, in m^2/mol.
    pub fn epsilon_m2_mol(self, molar_mass_kg_mol: f64) -> Option<f64> {
        if !self.ph.is_finite()
            || !self.wavelength_nm.is_finite()
            || self.wavelength_nm <= 0.
            || !self.specific_absorbance_1pct_1cm.is_finite()
            || self.specific_absorbance_1pct_1cm < 0.
            || !molar_mass_kg_mol.is_finite()
            || molar_mass_kg_mol <= 0.
        {
            return None;
        }
        // 1 g/100 mL = 10 kg/m^3; 1 cm = 0.01 m.
        let epsilon = self.specific_absorbance_1pct_1cm * molar_mass_kg_mol / 0.1;
        epsilon.is_finite().then_some(epsilon)
    }
}
/// Batch measurements, Scharlab AZ0130 lot 18648401, lab release 2018-01-24.
/// Do not interpolate these two measurements across pH or wavelength or infer
/// an RGB triplet. Cross-band absorption coefficients are not available.
pub const BTB_ABSORPTION_REFERENCE: [AbsorptionReference; 2] = [
    AbsorptionReference {
        ph: 5.8,
        wavelength_nm: 433.,
        specific_absorbance_1pct_1cm: 291.,
    },
    AbsorptionReference {
        ph: 7.6,
        wavelength_nm: 616.,
        specific_absorbance_1pct_1cm: 510.,
    },
];

/// Ideal two-state indicator fractions [acid form, base form]. This assumes
/// pH and pKa refer to a consistent activity convention and ignores aggregation.
/// Bounded evaluation also handles extreme finite pH without overflow.
pub fn indicator_fractions(ph: f64, pka: f64) -> Option<[f64; 2]> {
    if !ph.is_finite() || !pka.is_finite() {
        return None;
    }
    let delta = ph - pka;
    if delta >= 0. {
        let r = 10_f64.powf(-delta);
        Some([r / (1. + r), 1. / (1. + r)])
    } else {
        let r = 10_f64.powf(delta);
        Some([1. / (1. + r), r / (1. + r)])
    }
}
/// A dilute aqueous two-species BTB reference. Ionic strength, temperature,
/// solvents and aggregation can shift the effective pKa and optical spectra.
pub fn btb_fractions(ph: f64) -> Option<[f64; 2]> {
    indicator_fractions(ph, BROMOTHYMOL_BLUE_PKA)
}

/// Sum of absorbances A(lambda) = path * sum_i(c_i epsilon_i(lambda)).
/// Path in m, amount concentration mol/m^3, decadic molar absorption
/// coefficient in m^2/mol. All arrays must describe the same ordered bands.
/// Homogeneous non-scattering mixture of noninteracting absorbing species.
pub fn solution_absorbance<const N: usize>(
    path_m: f64,
    species: &[(f64, [f64; N])],
) -> Option<[f64; N]> {
    if N == 0 || !path_m.is_finite() || path_m < 0. {
        return None;
    }
    let mut result = [0.; N];
    for (concentration, coefficients) in species {
        if !concentration.is_finite() || *concentration < 0. {
            return None;
        }
        for (sum, epsilon) in result.iter_mut().zip(coefficients) {
            if !epsilon.is_finite() || *epsilon < 0. {
                return None;
            }
            if path_m == 0. || *concentration == 0. || *epsilon == 0. {
                continue;
            }
            *sum += path_m * *concentration * *epsilon;
            if !sum.is_finite() {
                return None;
            }
        }
    }
    Some(result)
}
/// Transmitted radiant-power fraction per narrow band (0..1). Optical paths
/// in series multiply their transmittances; RGB/sRGB colors do not add here.
pub fn solution_transmittance<const N: usize>(
    path_m: f64,
    species: &[(f64, [f64; N])],
) -> Option<[f64; N]> {
    Some(solution_absorbance(path_m, species)?.map(|a| 10_f64.powf(-a)))
}

/// Area-weighted reflectance of a resolved patchwork of surface phases,
/// under identical illumination/observation geometry. Fractions must cover the
/// whole area and reflectance values be linear radiant-power ratios (0..1).
/// Not valid for intimate pigment mixtures, coatings in series, interference,
/// scattering or multilayer rust without a more detailed optical model.
pub fn surface_reflectance<const N: usize>(phases: &[(f64, [f64; N])]) -> Option<[f64; N]> {
    if N == 0 || phases.is_empty() {
        return None;
    }
    let mut total = 0.;
    let mut result = [0.; N];
    for (coverage, reflectance) in phases {
        if !coverage.is_finite() || !(0. ..=1.).contains(coverage) {
            return None;
        }
        total += coverage;
        for (sum, band) in result.iter_mut().zip(reflectance) {
            if !band.is_finite() || !(0. ..=1.).contains(band) {
                return None;
            }
            *sum += coverage * band;
        }
    }
    if (total - 1.).abs() > 1e-9 {
        return None;
    }
    // Normalization here only corrects tiny summation error, never missing area.
    Some(result.map(|v| (v / total).clamp(0., 1.)))
}
