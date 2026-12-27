//! Thermophysical material-property models in SI units. No Godot dependency.
//! Explicit phase and temperature domains prevent accidental extrapolation.
//! Sources: IAPWS SR6-08(2011), Cheng 2008, Volk & Kahler 2018 (see docs/materials.md).

#[derive(Debug, Clone, Copy, PartialEq)]
pub struct LiquidProperties {
    pub density_kg_m3: f64,
    pub dynamic_viscosity_pa_s: f64,
    pub specific_heat_j_kg_k: f64,
    pub thermal_conductivity_w_m_k: Option<f64>,
}
impl LiquidProperties {
    #[inline]
    pub fn kinematic_viscosity_m2_s(self) -> f64 {
        self.dynamic_viscosity_pa_s / self.density_kg_m3
    }
    /// Newtonian shear stress for an externally supplied local velocity gradient.
    #[inline]
    pub fn shear_stress_pa(self, shear_rate_s_inv: f64) -> Option<f64> {
        shear_rate_s_inv
            .is_finite()
            .then_some(self.dynamic_viscosity_pa_s * shear_rate_s_inv)
    }
    /// Volume occupied by the liquid, given its mass and the evaluated density.
    #[inline]
    pub fn volume_m3(self, mass_kg: f64) -> Option<f64> {
        if mass_kg.is_finite() && mass_kg >= 0. {
            Some(mass_kg / self.density_kg_m3)
        } else {
            None
        }
    }
}
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Rheology {
    NewtonianLiquid(LiquidProperties),
    /// Rigid material: no Newtonian viscosity. Future elastic/viscoelastic models
    /// must specify stress/strain and a constitutive law instead of inventing one.
    RigidSolid,
    /// Phase/material mechanics are not yet identified or calibrated.
    Unmodeled,
}
impl Rheology {
    pub fn dynamic_viscosity_pa_s(self) -> Option<f64> {
        match self {
            Self::NewtonianLiquid(p) => Some(p.dynamic_viscosity_pa_s),
            _ => None,
        }
    }
}
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Material {
    WaterLiquid,
    GlycerolWaterLiquid { glycerol_mass_fraction: f64 },
    RigidSolid,
}
impl Material {
    pub fn rheology(self, temperature_k: f64) -> Option<Rheology> {
        match self {
            Self::WaterLiquid => {
                water_liquid_properties(temperature_k).map(Rheology::NewtonianLiquid)
            }
            Self::GlycerolWaterLiquid {
                glycerol_mass_fraction,
            } => glycerol_water_properties(temperature_k, glycerol_mass_fraction)
                .map(Rheology::NewtonianLiquid),
            Self::RigidSolid => {
                (temperature_k.is_finite() && temperature_k > 0.).then_some(Rheology::RigidSolid)
            }
        }
    }
}
const WATER_R: f64 = 461.51805;
const WATER_TR: f64 = 10.;
const WATER_P: f64 = 100_000.;
const WATER_GA: [(f64, i32); 3] = [(-1.661470539e5, 4), (2.708781640e6, 5), (-1.557191544e8, 7)];
const WATER_GB: [(f64, i32); 4] = [
    (-8.237426256e-1, 2),
    (1.908956353, 3),
    (-2.017597384, 4),
    (8.546361348e-1, 5),
];
const WATER_VA: [(f64, i32); 5] = [
    (6.74458446e3, 4),
    (-2.22521604e5, 5),
    (1.00231247e8, 7),
    (-1.63552118e9, 8),
    (8.32299658e9, 9),
];
const WATER_VB: [(f64, i32); 6] = [
    (5.78545292e-3, 1),
    (-1.53195665e-2, 2),
    (3.11337859e-2, 3),
    (-4.23546241e-2, 4),
    (3.38713507e-2, 5),
    (-1.19946761e-2, 6),
];
fn in_range(t: f64, lo: f64, hi: f64) -> bool {
    t.is_finite() && (lo..=hi).contains(&t)
}
/// IAPWS liquid-branch correlation at 0.1 MPa. 253.15-383.15 K, including
/// explicitly metastable liquid below freezing and above saturation. It does
/// NOT determine phase; caller chooses the liquid branch. K, kg/m^3, Pa s.
pub fn water_liquid_properties(temperature_k: f64) -> Option<LiquidProperties> {
    let t = temperature_k;
    if !in_range(t, 253.15, 383.15) {
        return None;
    }
    let a = WATER_TR / (593. - t);
    let b = WATER_TR / (t - 232.);
    let tau = t / WATER_TR;
    let cp = -WATER_R
        * (-8.983025854
            + tau
                * (WATER_GA
                    .iter()
                    .map(|(c, n)| c * (*n as f64) * ((*n + 1) as f64) * a.powi(*n + 2))
                    .sum::<f64>()
                    + WATER_GB
                        .iter()
                        .map(|(c, n)| c * (*n as f64) * ((*n + 1) as f64) * b.powi(*n + 2))
                        .sum::<f64>()));
    let x = t / 300.;
    let thermal = 1.6630 * x.powf(-1.15) - 1.7781 * x.powf(-3.4) + 1.1567 * x.powi(-6)
        - 0.432115 * x.powf(-7.6);
    Some(LiquidProperties {
        density_kg_m3: water_density_kg_m3(t)?,
        dynamic_viscosity_pa_s: water_viscosity_pa_s(t)?,
        specific_heat_j_kg_k: cp,
        thermal_conductivity_w_m_k: Some(thermal),
    })
}
/// Efficient density readback, evaluated only when requested; same liquid branch.
pub fn water_density_kg_m3(temperature_k: f64) -> Option<f64> {
    let t = temperature_k;
    if !in_range(t, 253.15, 383.15) {
        return None;
    }
    let a = WATER_TR / (593. - t);
    let b = WATER_TR / (t - 232.);
    let v = WATER_R * WATER_TR / WATER_P
        * (1.93763157e-2
            + WATER_VA.iter().map(|(c, n)| c * a.powi(*n)).sum::<f64>()
            + WATER_VB.iter().map(|(c, n)| c * b.powi(*n)).sum::<f64>());
    Some(1. / v)
}
pub fn water_viscosity_pa_s(temperature_k: f64) -> Option<f64> {
    if !in_range(temperature_k, 253.15, 383.15) {
        return None;
    }
    let x = temperature_k / 300.;
    let mu = 1e-6
        * (280.68 * x.powf(-1.9)
            + 511.45 * x.powf(-7.7)
            + 61.131 * x.powf(-19.6)
            + 0.45903 * x.powi(-40));
    Some(mu)
}
/// Cheng (2008) viscosity for liquid glycerol/water binary mixtures (0-100 C).
/// Composition is mass fraction, not volume or mole fraction. This function
/// intentionally accepts the liquid branch even when a pure component freezes.
pub fn glycerol_water_viscosity_pa_s(
    temperature_k: f64,
    glycerol_mass_fraction: f64,
) -> Option<f64> {
    let t = temperature_k - 273.15;
    let x = glycerol_mass_fraction;
    if !in_range(temperature_k, 273.15, 373.15) || !in_range(x, 0., 1.) {
        return None;
    }
    const MILLI_PA_S_TO_PA_S: f64 = 0.001;
    let mu_w = 1.790 * ((-1230. - t) * t / (36100. + 360. * t)).exp();
    let mu_g = 12100. * ((-1233. + t) * t / (9900. + 70. * t)).exp();
    let a = 0.705 - 0.0017 * t;
    let b = (4.9 + 0.036 * t) * a.powf(2.5);
    let alpha = 1. - x + a * b * x * (1. - x) / (a * x + b * (1. - x));
    // Log interpolation avoids a large/small intermediate product.
    Some((alpha * mu_w.ln() + (1. - alpha) * mu_g.ln()).exp() * MILLI_PA_S_TO_PA_S)
}
/// Volk & Kahler (2018), density including volume contraction at 15-30 C.
/// Evaluated only in that published calibration interval. No ternary assumption.
pub fn glycerol_water_density_kg_m3(
    temperature_k: f64,
    glycerol_mass_fraction: f64,
) -> Option<f64> {
    let t = temperature_k - 273.15;
    let w = glycerol_mass_fraction;
    if !in_range(temperature_k, 288.15, 303.15) || !in_range(w, 0., 1.) {
        return None;
    }
    let rw = 1000. * (1. - ((t - 3.98) / 615.).abs().powf(1.71));
    let rg = 1273. - 0.612 * t;
    let coeff = 1.78e-6 * t * t - 1.82e-4 * t + 1.41e-2;
    let contraction = if w == 0. || w == 1. {
        1.
    } else {
        1. + coeff
            * (w.powf(1.31) * std::f64::consts::PI)
                .sin()
                .max(0.)
                .powf(0.81)
    };
    // Algebraic equivalent of Eq. 5, stable for w=0.
    Some(contraction / (w / rg + (1. - w) / rw))
}
/// Combined binary property state on the overlapping validation domain 15-30 C.
/// Heat capacity uses a mass-weighted ideal estimate (glycerol evaluated at
/// 298.15 K); conductivity is intentionally unavailable for the mixture.
pub fn glycerol_water_properties(
    temperature_k: f64,
    glycerol_mass_fraction: f64,
) -> Option<LiquidProperties> {
    if glycerol_mass_fraction == 0. {
        return water_liquid_properties(temperature_k);
    }
    let density = glycerol_water_density_kg_m3(temperature_k, glycerol_mass_fraction)?;
    let viscosity = glycerol_water_viscosity_pa_s(temperature_k, glycerol_mass_fraction)?;
    let water = water_liquid_properties(temperature_k)?;
    const GLYCEROL_CP_25C: f64 = 218.9 / 0.092094;
    Some(LiquidProperties {
        density_kg_m3: density,
        dynamic_viscosity_pa_s: viscosity,
        specific_heat_j_kg_k: (1. - glycerol_mass_fraction) * water.specific_heat_j_kg_k
            + glycerol_mass_fraction * GLYCEROL_CP_25C,
        thermal_conductivity_w_m_k: None,
    })
}
