//! Benign, illustrative wet-contact reaction ledger for the classroom.
//! Stoichiometry is balanced. Water is the contact medium, not fuel for a
//! dry carbonate; a vent-open vessel is required by this educational model.
//! No calibrated rate, operating procedure, or real pressure prediction.
use crate::sandbox::{Closure, Inventory, Phase};

#[derive(Clone, Copy)]
struct Term {
    name: &'static str,
    phase: Phase,
    coefficient: f64,
}
struct WetContactRule {
    reactants: &'static [Term],
    products: &'static [Term],
}

// Formula ledger for tricalcium citrate, CO2 and water. Product is explicitly
// a formal condensed inventory; citrate speciation/hydration is not solved.
const CARBONATE_REACTANTS: &[Term] = &[
    Term { name: "Calcium carbonate", phase: Phase::Solid, coefficient: 3. },
    Term { name: "Citric acid", phase: Phase::Solid, coefficient: 2. },
];
const CARBONATE_PRODUCTS: &[Term] = &[
    Term { name: "Calcium citrate (formal ledger)", phase: Phase::Solid, coefficient: 1. },
    Term { name: "Carbon dioxide", phase: Phase::Gas, coefficient: 3. },
    Term { name: "Water", phase: Phase::Liquid, coefficient: 3. },
];
const RULES: &[WetContactRule] = &[WetContactRule {
    reactants: CARBONATE_REACTANTS,
    products: CARBONATE_PRODUCTS,
}];

/// Returns the accepted formal reaction extent, in mmol. The dimensionless
/// wet-contact fraction and relaxation time are illustrative, not kinetic
/// or process-design data. Rules are activated by actual inventory/phase.
pub fn wet_contact(inv: &mut Inventory, closure: Closure, dt: f64, gas_room_mmol: f64) -> f64 {
    if closure != Closure::Open || !dt.is_finite() || dt <= 0. {
        return 0.;
    }
    let water = inv.get("Water", Phase::Liquid);
    if water <= 1e-8 {
        return 0.;
    }
    let mut total_extent = 0.;
    let mut gas_room = gas_room_mmol.max(0.);
    for rule in RULES {
        let limit = rule.reactants.iter()
            .map(|r| inv.get(r.name, r.phase) / r.coefficient)
            .fold(f64::INFINITY, f64::min);
        if limit <= 0. { continue; }
        let dry_load: f64 = rule.reactants.iter().map(|r| inv.get(r.name, r.phase)).sum();
        let contact = water / (water + dry_load).max(1e-12);
        let gas_yield: f64 = rule.products.iter().filter(|p| p.phase == Phase::Gas)
            .map(|p| p.coefficient).sum();
        let mut extent = limit * (-(-dt * contact).exp_m1());
        if gas_yield > 0. {
            extent = extent.min(gas_room / gas_yield);
        }
        if extent <= 0. { continue; }
        for r in rule.reactants { inv.add(r.name, r.phase, -r.coefficient * extent); }
        for p in rule.products { inv.reaction_add(p.name, p.phase, p.coefficient * extent); }
        gas_room -= gas_yield * extent;
        total_extent += extent;
    }
    total_extent
}

#[cfg(test)]
mod tests {
    use super::*;
    fn mixture() -> Inventory {
        let mut inv=Inventory::default();
        inv.add("Calcium carbonate",Phase::Solid,0.12);
        inv.add("Citric acid",Phase::Solid,0.08);
        inv
    }
    fn elements(inv: &Inventory) -> [f64;5] {
        let mut sum=[0.;5];
        // C, H, O, Ca, unused. Include only modeled participants.
        for (name, counts) in [
            ("Calcium carbonate",[1.,0.,3.,1.,0.]),
            ("Citric acid",[6.,8.,7.,0.,0.]),
            ("Calcium citrate (formal ledger)",[12.,10.,14.,3.,0.]),
            ("Carbon dioxide",[1.,0.,2.,0.,0.]),
            ("Water",[0.,2.,1.,0.,0.]),
        ] {
            for i in 0..5 { sum[i]+=inv.total(name)*counts[i]; }
        }
        sum
    }
    #[test]
    fn dry_or_closed_is_inactive() {
        let mut inv=mixture();
        assert_eq!(wet_contact(&mut inv,Closure::Open,1.,1.),0.);
        inv.add("Water",Phase::Liquid,10.);
        assert_eq!(wet_contact(&mut inv,Closure::Sealed,1.,1.),0.);
        assert_eq!(wet_contact(&mut inv,Closure::Vacuum,1.,1.),0.);
        assert_eq!(wet_contact(&mut inv,Closure::Open,1.,0.),0.);
    }
    #[test]
    fn wet_contact_is_element_balanced_and_limited() {
        let mut inv=mixture();inv.add("Water",Phase::Liquid,10.);
        let before=elements(&inv);
        assert!(wet_contact(&mut inv,Closure::Open,0.5,0.015)>0.);
        assert!(inv.get("Carbon dioxide",Phase::Gas)<=0.015+1e-12);
        for _ in 0..100 {wet_contact(&mut inv,Closure::Open,0.05,1.);}
        for (a,b) in before.into_iter().zip(elements(&inv)){assert!((a-b).abs()<1e-10);}
        assert!(inv.get("Calcium citrate (formal ledger)",Phase::Solid)>0.);
        assert!(inv.species.values().flatten().all(|n|*n>=0.));
    }
}
