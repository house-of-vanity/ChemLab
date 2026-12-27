use chemlab_sim::chemistry::aldol::{AldolWorldModel, BaseContext, Nucleophilicity, SPECIES};
fn close(a: f64, b: f64, e: f64) {
    assert!((a - b).abs() <= e, "{a} != {b}");
}
fn active() -> BaseContext {
    BaseContext::from_ui(2, true)
}
#[test]
fn known_carbonyl_donor_roles_and_both_product_formulas() {
    // Primary experimental cross-aldol studies identify benzalacetone and
    // secondary condensation to dibenzalacetone (see docs/aldol.md).
    assert_eq!(SPECIES[0].alpha_methyl_groups, 0);
    assert_eq!(SPECIES[1].alpha_methyl_groups, 2);
    assert_eq!(SPECIES[2].alpha_methyl_groups, 1);
    assert_eq!(SPECIES[2].formula, "C10H10O");
    assert_eq!(SPECIES[3].formula, "C17H14O");
    for i in 0..3 {
        assert_eq!(
            SPECIES[0].atoms[i] + SPECIES[1].atoms[i],
            SPECIES[2].atoms[i] + SPECIES[4].atoms[i]
        );
        assert_eq!(
            SPECIES[0].atoms[i] + SPECIES[2].atoms[i],
            SPECIES[3].atoms[i] + SPECIES[4].atoms[i]
        );
    }
}
#[test]
fn proton_transfer_competence_and_nucleophilicity_are_independent() {
    let mut none = AldolWorldModel::default();
    let initial = none.amounts;
    none.advance(10., BaseContext::from_ui(0, true));
    assert_eq!(none.amounts, initial);
    for kind in [1, 2] {
        let mut incompatible = AldolWorldModel::default();
        incompatible.advance(10., BaseContext::from_ui(kind, false));
        assert_eq!(incompatible.amounts, initial);
    }
    let mut a = AldolWorldModel::default();
    let mut b = a.clone();
    a.advance(0.5, BaseContext::from_ui(1, true));
    b.advance(0.5, BaseContext::from_ui(2, true));
    assert_eq!(a.amounts, b.amounts);
    assert!(a.amounts[2] > 0.);
}
#[test]
fn published_qualitative_reactant_orders_at_initial_state() {
    // J-STAGE (1976, DOI 10.1246/nikkashi.1976.378): first-order
    // dependence of initial primary and secondary rates on each reactant
    // and hydroxide in that studied system. This checks only order structure,
    // not measured rates or universality to organic bases.
    let mut a = AldolWorldModel::default();
    a.amounts = [1., 1., 1., 0., 0.];
    let r = a.rates(active());
    let mut twice_b = a.clone();
    twice_b.amounts[0] *= 2.;
    let rb = twice_b.rates(active());
    close(rb[0] / r[0], 2., 1e-12);
    close(rb[1] / r[1], 2., 1e-12);
    let mut twice_a = a.clone();
    twice_a.amounts[1] *= 2.;
    close(twice_a.rates(active())[0] / r[0], 2., 1e-12);
    let mut twice_m = a.clone();
    twice_m.amounts[2] *= 2.;
    close(twice_m.rates(active())[1] / r[1], 2., 1e-12);
    let half = BaseContext {
        present: true,
        nucleophilicity: Nucleophilicity::Unspecified,
        competence: 0.5,
    };
    close(a.rates(half)[0] / r[0], 0.5, 1e-12);
    close(a.rates(half)[1] / r[1], 0.5, 1e-12);
}
#[test]
fn experimentally_observed_sequential_pathway_and_balance() {
    let mut a = AldolWorldModel::default();
    let atoms = a.atoms();
    a.advance(0.05, active());
    assert!(a.amounts[2] > 0.);
    assert_eq!(a.amounts[3], 0.);
    a.advance(10., active());
    assert!(a.amounts[3] > 0.);
    close(a.amounts[4], a.extent[0] + a.extent[1], 1e-12);
    close(a.amounts[3], a.extent[1], 1e-12);
    for (x, y) in atoms.into_iter().zip(a.atoms()) {
        close(x, y, 1e-10);
    }
}
#[test]
fn absent_cross_partner_and_nonnegative_bounded_inventories() {
    for i in [1, 2, 3] {
        let mut a = AldolWorldModel::preset(i);
        let before = a.amounts;
        a.advance(100., active());
        assert_eq!(a.amounts, before);
    }
    let mut a = AldolWorldModel::default();
    let atoms = a.atoms();
    a.advance(1e7, active());
    assert!(a.amounts.iter().all(|n| n.is_finite() && *n >= 0.));
    for (x, y) in atoms.into_iter().zip(a.atoms()) {
        close(x, y, 1e-10);
    }
    let before = a.amounts;
    a.advance(f64::NAN, active());
    assert_eq!(a.amounts, before);
    assert_eq!(a.add_species(2, 1.), 0.);
}
#[test]
fn virtual_addition_preserves_element_accounting() {
    let mut a = AldolWorldModel::preset(3);
    let accepted = a.add_species(0, 5.);
    assert_eq!(accepted, 5.);
    let atoms = a.atoms();
    assert_eq!(atoms, [35., 30., 5.]);
    assert_eq!(a.add_species(1, 100.), 7.);
    let total = a.atoms();
    a.advance(20., active());
    for (x, y) in total.into_iter().zip(a.atoms()) {
        close(x, y, 1e-9);
    }
}


#[test]
fn gpu_checkpoint_preserves_stoichiometry_and_rejects_bad_state() {
    use chemlab_sim::chemistry::aldol::{AldolWorldModel,BaseContext};
    let mut cpu=AldolWorldModel::default();
    let mut target=cpu.clone();
    let atoms=cpu.atoms();
    for _ in 0..240 {
        cpu.advance(0.1,BaseContext::from_ui(2,true));
        assert!(target.apply_gpu_state(&cpu.stats()));
    }
    for (a,b) in atoms.into_iter().zip(target.atoms()) {assert!((a-b).abs()<1e-10);}
    for (a,b) in cpu.amounts.into_iter().zip(target.amounts) {assert!((a-b).abs()<1e-6);}
    let mut bad=target.stats();bad[0]+=0.01;
    assert!(!target.apply_gpu_state(&bad));
    bad=target.stats();bad[5]-=1.;
    assert!(!target.apply_gpu_state(&bad));
}
