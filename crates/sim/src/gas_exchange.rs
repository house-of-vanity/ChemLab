//! Finite, reversible physical dissolution of trace CO2 in water.
//! Well-mixed two-reservoir approximation, bounded to 15--35 C and dry reference
//! air. No carbonate speciation, water evaporation, or calibrated kinetics.
use crate::atmosphere::{
    GasComponent, AIR_REFERENCE_PRESSURE_PA, AIR_REFERENCE_TEMP_C, DRY_AIR_MOLE_FRACTIONS,
    IDEAL_GAS_R_J_MOL_K,
};

/// NIST WebBook reference value, mol of dissolved CO2 / kg of water / bar CO2.
pub const HENRY_CO2_REF_MOL_KG_BAR: f64 = 0.034;
/// d ln(K_H) / d(1/T), NIST WebBook, K.
pub const HENRY_CO2_TEMP_K: f64 = 2400.;
pub const REFERENCE_TEMP_K: f64 = 298.15;
pub const MIN_TEMP_C: f64 = 15.;
pub const MAX_TEMP_C: f64 = 35.;
pub const WATER_MASS_KG: f64 = 0.5;
pub const HEADSPACE_M3: f64 = 0.001;
/// Illustrative well-mixed exchange coefficient, not a measured kLa.
pub const MODEL_TRANSFER_PER_S: f64 = 0.08;

/// CO2 solubility Henry coefficient in mol/(kg Pa), with the reference
/// temperature dependence. Out-of-domain temperatures are rejected.
/// https://webbook.nist.gov/cgi/cbook.cgi?ID=C124389&Mask=10
pub fn henry_co2_mol_kg_pa(temp_c: f64) -> Option<f64> {
    if !temp_c.is_finite() || !(MIN_TEMP_C..=MAX_TEMP_C).contains(&temp_c) {
        return None;
    }
    let t_k = temp_c + 273.15;
    Some(
        HENRY_CO2_REF_MOL_KG_BAR
            * 1e-5
            * (HENRY_CO2_TEMP_K * (1. / t_k - 1. / REFERENCE_TEMP_K)).exp(),
    )
}

/// Closed reference-air reservoir and a virtual, well-mixed pure-water phase.
/// Only physical dissolved CO2* is tracked, not total inorganic carbon.
#[derive(Clone, Debug)]
pub struct GasExchange {
    temperature_c: f64,
    gas_co2_mol: f64,
    dissolved_mol: f64,
    // Non-CO2 constituents are conserved and inert; proportions follow dry air.
    inert_moles: [f64; 3],
    elapsed_s: f64,
}

impl Default for GasExchange {
    fn default() -> Self {
        Self::new(0)
    }
}

impl GasExchange {
    /// 0: absorption into initially CO2-free water.
    /// 1: desorption from water with a cooler reference equilibrium inventory.
    /// 2: initially at equilibrium. Temperature for all is 25 C.
    pub fn new(preset: i32) -> Self {
        let total_air =
            AIR_REFERENCE_PRESSURE_PA * HEADSPACE_M3 / (IDEAL_GAS_R_J_MOL_K * REFERENCE_TEMP_K);
        let p_co2_ref = DRY_AIR_MOLE_FRACTIONS[3] * AIR_REFERENCE_PRESSURE_PA;
        let gas_co2_mol = DRY_AIR_MOLE_FRACTIONS[3] * total_air;
        let dissolved_mol = match preset {
            1 => WATER_MASS_KG * henry_co2_mol_kg_pa(MIN_TEMP_C).unwrap() * p_co2_ref,
            2 => WATER_MASS_KG * henry_co2_mol_kg_pa(AIR_REFERENCE_TEMP_C).unwrap() * p_co2_ref,
            _ => 0.,
        };
        Self {
            temperature_c: AIR_REFERENCE_TEMP_C,
            gas_co2_mol,
            dissolved_mol,
            inert_moles: std::array::from_fn(|i| total_air * DRY_AIR_MOLE_FRACTIONS[i]),
            elapsed_s: 0.,
        }
    }

    pub fn reset(&mut self, preset: i32) {
        *self = Self::new(preset);
    }

    /// Virtual external thermostat; thermal-energy accounting is not modeled here.
    /// Invalid input leaves the previous T unchanged. The tested range is enforced.
    pub fn set_temperature(&mut self, temp_c: f64) -> f64 {
        if temp_c.is_finite() {
            self.temperature_c = temp_c.clamp(MIN_TEMP_C, MAX_TEMP_C);
        }
        self.temperature_c
    }

    pub fn temperature_c(&self) -> f64 {
        self.temperature_c
    }
    pub fn gas_co2_mol(&self) -> f64 {
        self.gas_co2_mol
    }
    pub fn dissolved_co2_mol(&self) -> f64 {
        self.dissolved_mol
    }
    pub fn total_co2_mol(&self) -> f64 {
        self.gas_co2_mol + self.dissolved_mol
    }
    pub fn elapsed_s(&self) -> f64 {
        self.elapsed_s
    }

    fn gas_pressure_per_mole(&self) -> f64 {
        IDEAL_GAS_R_J_MOL_K * (273.15 + self.temperature_c) / HEADSPACE_M3
    }

    /// Dalton's law for the finite, ideal, dry-gas headspace.
    pub fn partial_pressure_pa(&self, gas: GasComponent) -> f64 {
        let n = match gas {
            GasComponent::CarbonDioxide => self.gas_co2_mol,
            _ => self.inert_moles[gas as usize],
        };
        n * self.gas_pressure_per_mole()
    }

    pub fn total_dry_pressure_pa(&self) -> f64 {
        (self.inert_moles.iter().sum::<f64>() + self.gas_co2_mol) * self.gas_pressure_per_mole()
    }

    pub fn co2_ppm(&self) -> f64 {
        self.gas_co2_mol / (self.inert_moles.iter().sum::<f64>() + self.gas_co2_mol) * 1e6
    }

    pub fn dissolved_mol_per_kg(&self) -> f64 {
        self.dissolved_mol / WATER_MASS_KG
    }

    /// Henry target in the liquid at the *current* gas pressure. This is not
    /// the final closed-vessel concentration because the gas inventory changes.
    pub fn henry_target_mol_per_kg(&self) -> f64 {
        henry_co2_mol_kg_pa(self.temperature_c).unwrap()
            * self.partial_pressure_pa(GasComponent::CarbonDioxide)
    }

    fn partition_factor(&self) -> f64 {
        WATER_MASS_KG
            * henry_co2_mol_kg_pa(self.temperature_c).unwrap()
            * self.gas_pressure_per_mole()
    }

    /// Actual joint equilibrium of finite gas and finite water inventories.
    pub fn equilibrium_dissolved_mol(&self) -> f64 {
        let r = self.partition_factor();
        self.total_co2_mol() * r / (1. + r)
    }

    pub fn advance(&mut self, dt: f64) {
        if !dt.is_finite() || dt <= 0. {
            return;
        }
        let total = self.total_co2_mol();
        let factor = self.partition_factor();
        let equilibrium = total * factor / (1. + factor);
        // Exact solution of dn_l/dt = k * (factor*(N - n_l) - n_l).
        // expm1 preserves accuracy for short or tiny steps; large dt converges.
        let fraction = -(-MODEL_TRANSFER_PER_S * (1. + factor) * dt).exp_m1();
        let dissolved = self.dissolved_mol + (equilibrium - self.dissolved_mol) * fraction;
        self.dissolved_mol = dissolved.clamp(0., total);
        self.gas_co2_mol = total - self.dissolved_mol;
        self.elapsed_s = (self.elapsed_s + dt).min(f32::MAX as f64);
    }

    /// Resident GPU inventory in micromoles; identical finite-reservoir law.
    pub fn gpu_state(&self) -> [f32;16] {
        [self.elapsed_s as f32,(self.gas_co2_mol*1e6) as f32,
         (self.dissolved_mol*1e6) as f32,(self.total_co2_mol()*1e6) as f32,
         self.temperature_c as f32,HENRY_CO2_REF_MOL_KG_BAR as f32,
         HENRY_CO2_TEMP_K as f32,REFERENCE_TEMP_K as f32,WATER_MASS_KG as f32,
         HEADSPACE_M3 as f32,IDEAL_GAS_R_J_MOL_K as f32,MODEL_TRANSFER_PER_S as f32,0.,0.,0.,0.]
    }
    pub fn accept_gpu_state(&mut self, snapshot: &[f32])->bool {
        if snapshot.len()!=16 || snapshot.iter().any(|x|!x.is_finite()){return false;}
        let old=self.gpu_state();
        if snapshot[0]+1e-5<old[0] || snapshot[4]!=old[4] || snapshot[1]<0. ||
           snapshot[2]<0. || (snapshot[3]-old[3]).abs()>1e-4 ||
           (snapshot[1]+snapshot[2]-old[3]).abs()>1e-4 {return false;}
        let total=self.total_co2_mol();
        self.dissolved_mol=(snapshot[2] as f64/1e6).clamp(0.,total);
        self.gas_co2_mol=total-self.dissolved_mol;
        self.elapsed_s=snapshot[0] as f64;
        true
    }
    /// UI layout: time [s], temperature [C], gas & dissolved CO2 [umol],
    /// CO2 partial & total dry-gas pressure [Pa], actual & instantaneous
    /// Henry target [umol/kg], CO2 [ppm], total CO2 [umol], final equilibrium
    /// dissolved CO2 [umol], Henry coefficient [mol/(kg bar)].
    pub fn stats(&self) -> [f32; 12] {
        [
            self.elapsed_s,
            self.temperature_c,
            self.gas_co2_mol * 1e6,
            self.dissolved_mol * 1e6,
            self.partial_pressure_pa(GasComponent::CarbonDioxide),
            self.total_dry_pressure_pa(),
            self.dissolved_mol_per_kg() * 1e6,
            self.henry_target_mol_per_kg() * 1e6,
            self.co2_ppm(),
            self.total_co2_mol() * 1e6,
            self.equilibrium_dissolved_mol() * 1e6,
            henry_co2_mol_kg_pa(self.temperature_c).unwrap() * 1e5,
        ]
        .map(|v| v as f32)
    }
}
