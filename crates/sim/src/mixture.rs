//! Reusable, finite-inventory phase equilibrium kernels for safe classroom mixtures.
//! Amounts are mmol, volumes mL, temperature C, pressure kPa. The relaxation
//! times are educational numerical scales, not laboratory rate measurements.
//! Reference data describe binary aqueous solutions; do not silently apply
//! them to unsupported mixed solvents or concentrated multicomponent mixtures.
use crate::atmosphere::IDEAL_GAS_R_J_MOL_K;

pub const WATER_KG_PER_MMOL: f64 = 18.01528e-6;
const T_REF_K: f64 = 298.15;

/// Transfer toward a bounded equilibrium inventory; signed positive into the
/// target phase. The analytical first-order relaxation is timestep invariant
/// if the target stays constant. Invalid inputs return unknown (None).
pub fn relaxed_phase_delta(current_mmol: f64, total_mmol: f64, target_mmol: f64,
                           rate_per_s: f64, dt: f64) -> Option<f64> {
    if [current_mmol, total_mmol, target_mmol, rate_per_s, dt]
        .iter().any(|x| !x.is_finite() || *x < 0.)
        || current_mmol > total_mmol { return None; }
    let target = target_mmol.min(total_mmol);
    Some((target-current_mmol)*(-(-dt*rate_per_s).exp_m1()))
}

/// Equilibrium dissolved amount for a tabulated mass ratio:
/// kg solute / kg pure water. Does not include solid-phase volume or activity
/// corrections. No extrapolation is performed by this primitive.
pub fn binary_solubility_target(total_mmol: f64, water_kg: f64,
                                kg_per_kg_water: f64, molar_mass_kg_mol: f64) -> Option<f64> {
    if [total_mmol,water_kg,kg_per_kg_water,molar_mass_kg_mol]
        .iter().any(|x| !x.is_finite() || *x<0.) || molar_mass_kg_mol==0. {return None;}
    Some((water_kg*kg_per_kg_water/molar_mass_kg_mol*1000.).min(total_mmol))
}

/// Interpolate a measured binary solubility curve, never extrapolate.
pub fn tabulated_solubility(temp_c: f64, points: &[(f64,f64)]) -> Option<f64> {
    if !temp_c.is_finite() || points.len()<2 ||
       points.iter().any(|p| !p.0.is_finite()||!p.1.is_finite()||p.1<0.) ||
       points.windows(2).any(|p|p[0].0>=p[1].0) ||
       temp_c<points.first()?.0 || temp_c>points.last()?.0 {return None;}
    for p in points.windows(2) {
        if (p[0].0..=p[1].0).contains(&temp_c) {
            let f=(temp_c-p[0].0)/(p[1].0-p[0].0);
            return Some(p[0].1+(p[1].1-p[0].1)*f);
        }
    }
    None
}

// Pure sucrose-water reference: USDA AIB 48 table 9, reproducing NBS
// Circular C440 (1942), table 134, p. 676. Converted g/100 g water to kg/kg.
// https://ageconsearch.umn.edu/record/308614/files/aib48.pdf#page=66
// Only the documented 20–50 C interval is used in this initial model.
pub const SUCROSE_WATER_KG_KG: [(f64,f64);7] = [
    (20.,2.039),(25.,2.114),(30.,2.195),(35.,2.284),
    (40.,2.381),(45.,2.487),(50.,2.604)];

pub const SUCROSE_MOLAR_MASS_KG_MOL: f64 = 0.3422965;

/// Henry coefficient (mol/kg/Pa), supplied at 298.15 K in mol/(kg bar).
/// The caller selects an appropriate, independently documented domain.
pub fn henry_coefficient(temp_c: f64, k0_mol_kg_bar: f64, slope_k: f64,
                         min_c: f64, max_c: f64) -> Option<f64> {
    if !temp_c.is_finite()||!min_c.is_finite()||!max_c.is_finite()
        || !(min_c..=max_c).contains(&temp_c)||temp_c<=-273.15
        || !k0_mol_kg_bar.is_finite()||k0_mol_kg_bar<=0.||!slope_k.is_finite() {return None;}
    let value=k0_mol_kg_bar*1e-5*(slope_k*(1./(temp_c+273.15)-1./T_REF_K)).exp();
    value.is_finite().then_some(value)
}

/// Finite closed gas and liquid reservoirs using ideal-gas and physical Henry
/// partitioning. Other species' partial pressures are not substituted.
pub fn henry_target(total_mmol: f64, headspace_ml: f64, water_kg: f64,
                    temp_c: f64, k_mol_kg_pa: f64) -> Option<f64> {
    if [total_mmol,headspace_ml,water_kg,k_mol_kg_pa].iter().any(|x|!x.is_finite()||*x<0.)
        || !temp_c.is_finite()||temp_c<=-273.15 {return None;}
    let gas_cap=headspace_ml/(IDEAL_GAS_R_J_MOL_K*(temp_c+273.15));
    let liquid_cap=k_mol_kg_pa*water_kg*1e6; // mmol/kPa
    let denom=gas_cap+liquid_cap;
    if denom==0.||!denom.is_finite(){return None;}
    Some(total_mmol*(liquid_cap/denom))
}

/// Ideal dilute 1:1 precipitation equilibrium, expressed as the maximum
/// transfer of an abstract neutral formula-unit inventory into the solid
/// phase. Input concentrations are analytical totals; callers must supply
/// independently validated free-ion/speciation data. No material-specific
/// solubility products are assumed. This solver is not yet attached to
/// the Sandbox's unlabeled formula-unit inventories.
pub fn ideal_1_to_1_precipitate(a_total_mol_l: f64,b_total_mol_l: f64,ksp: f64) -> Option<f64> {
    if [a_total_mol_l,b_total_mol_l,ksp].iter().any(|x|!x.is_finite()||*x<0.) {return None;}
    if a_total_mol_l*b_total_mol_l<=ksp{return Some(0.);}
    let lower=a_total_mol_l.min(b_total_mol_l);
    let diff=(a_total_mol_l-b_total_mol_l).abs();
    // Stable quadratic solution for remaining smaller ion concentration.
    let denom=diff.hypot(2.*ksp.sqrt())+diff;
    let remaining=if denom==0.{0.}else{2.*ksp/denom};
    Some((lower-remaining).clamp(0.,lower))
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact_relaxation_invariant_and_reversible() {
        let start=0.25;
        let delta=relaxed_phase_delta(start,2.,1.4,0.5,2.).unwrap();
        let mut split=start;
        for _ in 0..20 {split+=relaxed_phase_delta(split,2.,1.4,0.5,0.1).unwrap();}
        assert!((start+delta-split).abs()<1e-13);
        assert!(relaxed_phase_delta(split,2.,0.1,0.5,2.).unwrap()<0.);
        assert_eq!(relaxed_phase_delta(1.,2.,1.,0.5,2.),Some(0.));
        assert_eq!(relaxed_phase_delta(3.,2.,1.,0.5,2.),None);
    }
    #[test]
    fn solubility_bounded_and_dilution() {
        let s=tabulated_solubility(25.,&SUCROSE_WATER_KG_KG).unwrap();
        assert_eq!(s,2.114);
        assert_eq!(tabulated_solubility(22.5,&SUCROSE_WATER_KG_KG),Some((2.039+2.114)/2.));
        assert!(tabulated_solubility(51.,&SUCROSE_WATER_KG_KG).is_none());
        let target=binary_solubility_target(1000.,0.05,s,SUCROSE_MOLAR_MASS_KG_MOL).unwrap();
        assert!((target-308.8).abs()<0.1);
        assert!((binary_solubility_target(1000.,0.1,s,SUCROSE_MOLAR_MASS_KG_MOL).unwrap()-target*2.).abs()<1e-12);
        assert_eq!(binary_solubility_target(1000.,0.,s,SUCROSE_MOLAR_MASS_KG_MOL),Some(0.));
    }
    #[test]
    fn dilute_gas_conserves_each_component() {
        for (total,k0,slope) in [(1.0,0.00038,92.),(0.5,0.00045,450.)] {
            let k=henry_coefficient(25.,k0,slope,15.,35.).unwrap();
            let eq=henry_target(total,100.,0.1,25.,k).unwrap();
            assert!(eq>0.&&eq<total);
            let d=relaxed_phase_delta(0.,total,eq,0.1,3.).unwrap();
            assert!((d+(total-d)-total).abs()<1e-15);
            assert!(henry_target(total,100.,0.,25.,k).unwrap()==0.);
        }
        assert!(henry_coefficient(36.,0.00045,450.,15.,35.).is_none());
    }
    #[test]
    fn abstract_precipitation_reversible_ideal() {
        let extent=ideal_1_to_1_precipitate(0.02,0.03,1e-4).unwrap();
        assert!(extent>0.&&extent<0.02);
        assert!(((0.02-extent)*(0.03-extent)-1e-4).abs()<1e-15);
        assert_eq!(ideal_1_to_1_precipitate(0.002,0.003,1e-4),Some(0.));
        assert!(ideal_1_to_1_precipitate(-1.,0.03,1e-4).is_none());
    }
}
