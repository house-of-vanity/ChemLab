//! Reusable ideal-gas composition reservoir for closed educational gas scenes.
//! Reference dry-air fractions are fixed by the model, not live atmospheric data.
pub const IDEAL_GAS_R_J_MOL_K: f64 = 8.314462618;
pub const AIR_REFERENCE_TEMP_C: f64 = 25.;
pub const AIR_REFERENCE_PRESSURE_PA: f64 = 101325.;
/// NIST dry reference air, CO2 fixed at 400 ppm for this educational model.
pub const DRY_AIR_MOLE_FRACTIONS: [f64; 4] = [0.2095, 0.7808, 0.0093, 0.0004];
pub const AIR_COMPOSITION_REFERENCE: &str =
    "https://tsapps.nist.gov/publication/get_pdf.cfm?pub_id=921756";
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(usize)]
pub enum GasComponent {
    Oxygen = 0,
    Nitrogen = 1,
    Argon = 2,
    CarbonDioxide = 3,
}

/// Uniform ideal-gas reservoir: volume (m3), isothermal reference T, moles per
/// component. This is a composition/finite-inventory type, not a CFD solver.
#[derive(Clone, Debug)]
pub struct Atmosphere {
    volume_m3: f64,
    temperature_c: f64,
    moles: [f64; 4],
}
impl Atmosphere {
    pub fn ideal_total_moles(volume_m3: f64, pressure_pa: f64, temperature_c: f64) -> f64 {
        assert!(volume_m3.is_finite() && volume_m3 > 0.);
        assert!(pressure_pa.is_finite() && pressure_pa >= 0.);
        assert!(temperature_c.is_finite() && temperature_c > -273.15);
        pressure_pa * volume_m3 / (IDEAL_GAS_R_J_MOL_K * (temperature_c + 273.15))
    }
    pub fn dry_air(volume_m3: f64, temperature_c: f64, pressure_pa: f64) -> Self {
        let total = Self::ideal_total_moles(volume_m3, pressure_pa, temperature_c);
        Self {
            volume_m3,
            temperature_c,
            moles: DRY_AIR_MOLE_FRACTIONS.map(|x| total * x),
        }
    }
    pub fn reference_air(volume_m3: f64) -> Self {
        Self::dry_air(volume_m3, AIR_REFERENCE_TEMP_C, AIR_REFERENCE_PRESSURE_PA)
    }
    pub fn vacuum(volume_m3: f64, temperature_c: f64) -> Self {
        Self::dry_air(volume_m3, temperature_c, 0.)
    }
    pub fn volume_m3(&self) -> f64 {
        self.volume_m3
    }
    pub fn temperature_c(&self) -> f64 {
        self.temperature_c
    }
    pub fn component_moles(&self, component: GasComponent) -> f64 {
        self.moles[component as usize]
    }
    pub fn total_moles(&self) -> f64 {
        self.moles.iter().sum()
    }
    pub fn component_fraction(&self, component: GasComponent) -> f64 {
        let total = self.total_moles();
        if total > 0. {
            self.component_moles(component) / total
        } else {
            0.
        }
    }
    pub fn component_ppm(&self, component: GasComponent) -> f64 {
        self.component_fraction(component) * 1e6
    }
    pub fn pressure_pa(&self) -> f64 {
        self.total_moles() * IDEAL_GAS_R_J_MOL_K * (self.temperature_c + 273.15) / self.volume_m3
    }
    /// Ideal-gas contribution of one constituent (Pa).
    pub fn partial_pressure_pa(&self, component: GasComponent) -> f64 {
        self.component_moles(component) * IDEAL_GAS_R_J_MOL_K * (self.temperature_c + 273.15)
            / self.volume_m3
    }
    /// Remove at most available moles; invalid/negative requests remove zero.
    pub fn consume(&mut self, component: GasComponent, moles: f64) -> f64 {
        if !moles.is_finite() || moles <= 0. {
            return 0.;
        }
        let available = &mut self.moles[component as usize];
        let actual = moles.min(*available);
        *available -= actual;
        actual
    }
}
