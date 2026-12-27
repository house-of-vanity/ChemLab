//! Reference-rate virtual steel weathering scene. Not a corrosion prediction
//! for arbitrary environments or a real-world experimental recipe.
use crate::atmosphere::{AIR_REFERENCE_TEMP_C, Atmosphere, GasComponent};

pub const YEAR_S: f64 = 365. * 24. * 3600.;
/// Published first-year mean for a rural Fukui exposure site (2010):
/// 0.022 mm/year. Single reference result; not universal, not extrapolated.
pub const FIRST_YEAR_REFERENCE_PENETRATION_M: f64 = 0.022e-3;
pub const RATE_REFERENCE: &str =
    "https://www.jstage.jst.go.jp/article/jcorr/62/11/62_426/_article/-char/en";
pub const CHEMISTRY_REFERENCE: &str =
    "https://openstax.org/books/chemistry-2e/pages/17-6-corrosion";
const STEEL_DENSITY_KG_M3: f64 = 7850.; // representative carbon-steel density
const FE_KG_MOL: f64 = 0.055845;
const FEOOH_KG_MOL: f64 = 0.088851;
const WATER_KG_MOL: f64 = 0.018015;
/// Fixed virtual geometry and inventory; not user-adjustable reaction controls.
const COUPON_AREA_M2: f64 = 1e-4;
const COUPON_THICKNESS_M: f64 = 0.0005;
const RESERVOIR_VOLUME_M3: f64 = 0.001;
const AVAILABLE_MOISTURE_MOL: f64 = 5e-6 / WATER_KG_MOL;

/// Representative hydrated ferric oxyhydroxide reaction accounting:
/// 4Fe + 3O2 + 2H2O -> 4FeOOH. Rust is not a single real phase; FeOOH is a
/// bookkeeping proxy. Chemistry requires both moisture and oxygen; otherwise
/// reference rate is zero. No electrochemistry/film kinetics or heat release
/// is predicted by this scene.
#[derive(Clone, Debug)]
pub struct CorrosionModel {
    pub atmosphere: Atmosphere,
    initial_atmosphere: Atmosphere,
    pub elapsed_s: f64,
    pub iron_remaining_mol: f64,
    pub moisture_remaining_mol: f64,
    pub oxide_mol: f64,
    initial_iron_mol: f64,
    initial_moisture_mol: f64,
}
impl Default for CorrosionModel {
    fn default() -> Self {
        Self::new(false)
    }
}
impl CorrosionModel {
    pub fn new(vacuum: bool) -> Self {
        Self::with_moisture(vacuum, true)
    }
    pub fn with_moisture(vacuum: bool, moist: bool) -> Self {
        let atmosphere = if vacuum {
            Atmosphere::vacuum(RESERVOIR_VOLUME_M3, AIR_REFERENCE_TEMP_C)
        } else {
            Atmosphere::reference_air(RESERVOIR_VOLUME_M3)
        };
        Self::with_inventory(atmosphere, if moist { AVAILABLE_MOISTURE_MOL } else { 0. })
    }
    fn with_inventory(atmosphere: Atmosphere, moisture_mol: f64) -> Self {
        let fe = STEEL_DENSITY_KG_M3 * COUPON_AREA_M2 * COUPON_THICKNESS_M / FE_KG_MOL;
        Self {
            initial_atmosphere: atmosphere.clone(),
            atmosphere,
            elapsed_s: 0.,
            iron_remaining_mol: fe,
            moisture_remaining_mol: moisture_mol,
            oxide_mol: 0.,
            initial_iron_mol: fe,
            initial_moisture_mol: moisture_mol,
        }
    }
    pub fn reset(&mut self, vacuum: bool) {
        *self = Self::new(vacuum);
    }
    pub fn iron_initial_mol(&self) -> f64 {
        self.initial_iron_mol
    }
    pub fn moisture_initial_mol(&self) -> f64 {
        self.initial_moisture_mol
    }
    pub fn oxygen_initial_mol(&self) -> f64 {
        self.initial_atmosphere
            .component_moles(GasComponent::Oxygen)
    }
    pub fn penetration_um(&self) -> f64 {
        self.oxide_mol * FE_KG_MOL / (STEEL_DENSITY_KG_M3 * COUPON_AREA_M2) * 1e6
    }
    /// Analytic cumulative extent under fixed first-year reference conditions.
    /// Recompute from the initial inventories so a single multi-day step and
    /// partitioned short steps have the same bounded reaction extent.
    pub fn advance(&mut self, seconds: f64) {
        if !seconds.is_finite() || seconds <= 0. {
            return;
        }
        self.elapsed_s = (self.elapsed_s + seconds.min(YEAR_S)).min(YEAR_S);
        let annual_fe_moles =
            FIRST_YEAR_REFERENCE_PENETRATION_M * COUPON_AREA_M2 * STEEL_DENSITY_KG_M3 / FE_KG_MOL;
        let extent = (annual_fe_moles * (self.elapsed_s / YEAR_S))
            .min(self.initial_iron_mol)
            .min(self.oxygen_initial_mol() / 0.75)
            .min(self.initial_moisture_mol / 0.5)
            .max(0.);
        self.oxide_mol = extent;
        self.iron_remaining_mol = (self.initial_iron_mol - extent).max(0.);
        self.moisture_remaining_mol = (self.initial_moisture_mol - 0.5 * extent).max(0.);
        self.atmosphere = self.initial_atmosphere.clone();
        self.atmosphere.consume(GasComponent::Oxygen, 0.75 * extent);
    }
    /// GPU cumulative reaction extent in micromoles, preserving the fixed
    /// first-year reference inventory and the measured-rate boundary.
    pub fn gpu_state(&self)->[f32;16] {
        let annual=FIRST_YEAR_REFERENCE_PENETRATION_M*COUPON_AREA_M2*STEEL_DENSITY_KG_M3/FE_KG_MOL;
        [self.elapsed_s as f32,(self.oxide_mol*1e6) as f32,
         (self.initial_iron_mol*1e6) as f32,(self.oxygen_initial_mol()*1e6) as f32,
         (self.initial_moisture_mol*1e6) as f32,(annual*1e6) as f32,YEAR_S as f32,
         0.,0.,0.,0.,0.,0.,0.,0.,0.]
    }
    pub fn accept_gpu_state(&mut self,snapshot:&[f32])->bool {
        if snapshot.len()!=16 || snapshot.iter().any(|x|!x.is_finite()){return false;}
        let old=self.gpu_state();
        let limit=self.initial_iron_mol.min(self.oxygen_initial_mol()/0.75).min(self.initial_moisture_mol/0.5);
        let extent=snapshot[1] as f64/1e6;
        if snapshot[0]+2.<old[0] || snapshot[0]>YEAR_S as f32 || extent<0. ||
           extent>limit+1e-10 || snapshot[1]+1e-4<old[1] ||
           (snapshot[2]-old[2]).abs()>1e-3 || (snapshot[3]-old[3]).abs()>1e-3 ||
           (snapshot[4]-old[4]).abs()>1e-3 {return false;}
        self.elapsed_s=snapshot[0] as f64;
        self.oxide_mol=extent.min(limit);
        self.iron_remaining_mol=(self.initial_iron_mol-self.oxide_mol).max(0.);
        self.moisture_remaining_mol=(self.initial_moisture_mol-0.5*self.oxide_mol).max(0.);
        self.atmosphere=self.initial_atmosphere.clone();
        self.atmosphere.consume(GasComponent::Oxygen,0.75*self.oxide_mol);
        true
    }
    /// [elapsed seconds, penetration um, iron loss mg, oxygen ppm, CO2 ppm,
    /// ideal total pressure Pa, fixed temp C, proxy oxide mg, O2 mol, Fe mg].
    pub fn stats(&self) -> [f32; 10] {
        [
            self.elapsed_s as f32,
            self.penetration_um() as f32,
            (self.oxide_mol * FE_KG_MOL * 1e6) as f32,
            self.atmosphere.component_ppm(GasComponent::Oxygen) as f32,
            self.atmosphere.component_ppm(GasComponent::CarbonDioxide) as f32,
            self.atmosphere.pressure_pa() as f32,
            self.atmosphere.temperature_c() as f32,
            (self.oxide_mol * FEOOH_KG_MOL * 1e6) as f32,
            self.atmosphere.component_moles(GasComponent::Oxygen) as f32,
            (self.iron_remaining_mol * FE_KG_MOL * 1e6) as f32,
        ]
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn finite_oxygen_inventory_caps_reference_extent() {
        let atmosphere = Atmosphere::reference_air(1e-9);
        let mut w = CorrosionModel::with_inventory(atmosphere, AVAILABLE_MOISTURE_MOL);
        let initial = w.oxygen_initial_mol();
        w.advance(YEAR_S);
        assert!((w.oxide_mol - initial / 0.75).abs() < 1e-20);
        assert!(w.atmosphere.component_moles(GasComponent::Oxygen) < 1e-20);
        assert!(w.penetration_um() < 22.);
    }
    #[test]
    fn finite_moisture_inventory_caps_reference_extent() {
        let moisture = 1e-8;
        let mut w = CorrosionModel::with_inventory(
            Atmosphere::reference_air(RESERVOIR_VOLUME_M3),
            moisture,
        );
        w.advance(YEAR_S);
        assert!((w.oxide_mol - 2. * moisture).abs() < 1e-20);
        assert_eq!(w.moisture_remaining_mol, 0.);
        assert!(w.penetration_um() < 22.);
    }
}
