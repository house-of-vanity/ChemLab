//! Reusable ideal-gas composition reservoir for closed educational gas scenes.
//! Reference dry-air fractions are fixed by the model, not live atmospheric data.
pub const IDEAL_GAS_R_J_MOL_K: f64 = 8.314462618;
pub const AIR_REFERENCE_TEMP_C: f64 = 25.;
pub const AIR_REFERENCE_PRESSURE_PA: f64 = 101325.;
/// Fixed room humidity reference, about 50% RH at 25 C (IAPWS p_sat ~3170 Pa).
/// This is an illustrative external reservoir, not current local weather.
pub const AIR_REFERENCE_WATER_VAPOR_PA: f64 = 1580.;
pub const AIR_COMPONENT_NAMES: [&str; 4] = ["Oxygen", "Nitrogen", "Argon", "Carbon dioxide"];
pub const AIR_COMPONENT_IDS: [&str; 4] = ["oxygen", "nitrogen", "argon", "carbon-dioxide"];
pub const AIR_HUMIDITY_REFERENCE: &str = "https://iapws.org/faqs/faq1";

/// NIST dry reference air, CO2 fixed at 400 ppm for this educational model.
pub const DRY_AIR_MOLE_FRACTIONS: [f64; 4] = [0.2095, 0.7808, 0.0093, 0.0004];
pub const AIR_COMPOSITION_REFERENCE: &str =
    "https://tsapps.nist.gov/publication/get_pdf.cfm?pub_id=921756";
#[derive(nanoserde::SerJson)]
struct AmbientComponent {
    substance: &'static str,
    name: &'static str,
    dry_mole_fraction: Option<f64>,
    humid_mole_fraction: f64,
    partial_pressure_pa: f64,
}
#[derive(nanoserde::SerJson)]
struct AmbientReference {
    reference_temperature_k: f64,
    reference_pressure_pa: f64,
    water_vapor_partial_pressure_pa: f64,
    approximate_relative_humidity: f64,
    components: Vec<AmbientComponent>,
    source: [String; 2],
    notes: &'static str,
}
/// Explorer projection of the real solver boundary constants. The dry-air
/// fractions are normalized for the four modeled species, with water vapor
/// taking its own partial pressure; trace constituents are not invented.
pub fn ambient_reference_json() -> String {
    use nanoserde::SerJson;
    let water = AIR_REFERENCE_WATER_VAPOR_PA / AIR_REFERENCE_PRESSURE_PA;
    let mut components = Vec::with_capacity(5);
    for i in 0..4 {
        let dry = DRY_AIR_MOLE_FRACTIONS[i];
        let humid = dry * (1. - water);
        components.push(AmbientComponent {
            substance: AIR_COMPONENT_IDS[i], name: AIR_COMPONENT_NAMES[i],
            dry_mole_fraction: Some(dry), humid_mole_fraction: humid,
            partial_pressure_pa: humid * AIR_REFERENCE_PRESSURE_PA,
        });
    }
    components.push(AmbientComponent {
        substance: "water", name: "Water vapor", dry_mole_fraction: None,
        humid_mole_fraction: water, partial_pressure_pa: AIR_REFERENCE_WATER_VAPOR_PA,
    });
    AmbientReference {
        reference_temperature_k: AIR_REFERENCE_TEMP_C+273.15,
        reference_pressure_pa: AIR_REFERENCE_PRESSURE_PA,
        water_vapor_partial_pressure_pa: AIR_REFERENCE_WATER_VAPOR_PA,
        approximate_relative_humidity: AIR_REFERENCE_WATER_VAPOR_PA / 3170.,
        components, source: [AIR_COMPOSITION_REFERENCE.into(), AIR_HUMIDITY_REFERENCE.into()],
        notes: "Fixed educational room-air reservoir. NIST reference dry air normalized to four species and 400 ppm CO2; humidity chosen near 50% RH at 25 C, not live atmospheric data. Open vents exchange real gas inventory; existing Henry-law/aqueous equilibrium models govern supported water contacts.",
    }.serialize_json()
}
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
