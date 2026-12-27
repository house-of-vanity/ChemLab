//! Independent analytical contracts for ideal reversible 2x2 chemistry.
//! K=3.38 is a teaching reference, not thermodynamics calibrated for arbitrary
//! composition; t is dimensionless, normalized by total amount, not seconds.
mod common;
use chemlab_sim::chemistry::reaction::{Reaction2x2, ESTER_K, ESTER_SPECIES};
use common::close;

fn assert_balance(before: &Reaction2x2, after: &Reaction2x2) {
    let extent = after.amounts[2] - before.amounts[2];
    for (i, sign) in [-1., -1., 1., 1.].into_iter().enumerate() {
        close(
            "stoichiometric extent",
            after.amounts[i],
            before.amounts[i] + sign * extent,
            1e-12,
            1e-11,
        );
    }
    assert!(after.amounts.iter().all(|n| n.is_finite() && *n >= 0.));
    close(
        "total amount",
        after.amounts.iter().sum(),
        before.amounts.iter().sum(),
        1e-12,
        1e-11,
    );
    for (a, b) in after.atom_totals().into_iter().zip(before.atom_totals()) {
        close("element balance", a, b, 1e-12, 1e-11);
    }
    let mass = |w: &Reaction2x2| -> f64 {
        w.amounts
            .iter()
            .zip(ESTER_SPECIES)
            .map(|(n, s)| {
                n * (s.atoms_ch_o[0] as f64 * 12.011
                    + s.atoms_ch_o[1] as f64 * 1.008
                    + s.atoms_ch_o[2] as f64 * 15.999)
            })
            .sum()
    };
    close(
        "relative mass balance",
        mass(after),
        mass(before),
        1e-10,
        1e-11,
    );
}
#[test]
fn k_equals_one_has_independent_exact_solution_for_all_times() {
    // dx/dtau = [(1-x)^2-x^2]/2 = 1/2-x: x=-(expm1(-tau))/2.
    for dt in [1e-8_f64, 1e-4, 0.1, 1., 8., 1e100] {
        let mut w = Reaction2x2::new([1., 1., 0., 0.], 1.);
        let before = w.clone();
        w.advance(dt);
        let expected = -0.5 * (-dt).exp_m1();
        close("K=1 analytic extent", w.amounts[2], expected, 2e-15, 1e-9);
        assert_balance(&before, &w);
    }
}
#[test]
fn infinitesimal_step_keeps_nonzero_product_increment() {
    // At t=0, dx/dtau=(a*b-c*d/K)/sum(amounts). This tests tiny increments
    // directly: subtracting two nearly equal equilibrium distances erases them.
    for dt in [1e-18_f64, 1e-16, 1e-14] {
        let mut w = Reaction2x2::default();
        w.advance(dt);
        close("tiny positive extent", w.amounts[2], 0.5 * dt, 1e-30, 1e-10);
        assert!(w.amounts[2] > 0.);
    }
}
#[test]
fn general_forward_reverse_conditions_converge_without_overshooting() {
    for amounts in [
        [2., 0.3, 0.1, 0.4],
        [0.1, 0.2, 2., 1.],
        [0., 0., 1., 1.],
        [1., 1., 0., 0.],
    ] {
        let mut w = Reaction2x2::new(amounts, ESTER_K);
        let before = w.clone();
        let target = amounts[2] + w.equilibrium_extent();
        for _ in 0..40 {
            let old = w.amounts[2];
            w.advance(0.05);
            let new = w.amounts[2];
            assert!(
                new >= old.min(target) - 1e-13 && new <= old.max(target) + 1e-13,
                "overshoot: {old} -> {new} toward {target}"
            );
            assert_balance(&before, &w);
        }
        w.advance(1e6);
        let [a, b, c, d] = w.amounts;
        assert!(a > 0. && b > 0.);
        close(
            "equilibrium quotient",
            c * d / (a * b),
            ESTER_K,
            1e-10,
            1e-10,
        );
        close("equilibrium product", c, target, 1e-12, 1e-10);
        assert_balance(&before, &w);
    }
}
#[test]
fn irreducible_absent_reaction_partner_leaves_inventory_unchanged() {
    for amounts in [
        [0., 2., 0., 1.],
        [0., 0., 4., 0.],
        [1., 0., 1., 0.],
        [0.; 4],
    ] {
        let mut w = Reaction2x2::new(amounts, ESTER_K);
        w.advance(1e10);
        assert_eq!(w.amounts, amounts);
        assert!(w.time.is_finite());
    }
}
#[test]
fn normalized_time_is_scale_invariant_for_finite_positive_amounts() {
    let initial = [1.2, 0.6, 0.1, 0.4];
    let mut unit = Reaction2x2::new(initial, ESTER_K);
    unit.advance(1.9);
    for scale in [1e-8, 0.1, 200., 1e8] {
        let mut w = Reaction2x2::new(initial.map(|a| a * scale), ESTER_K);
        w.advance(1.9);
        for (actual, expected) in w.amounts.into_iter().zip(unit.amounts) {
            close(
                "normalized composition",
                actual / scale,
                expected,
                1e-12,
                1e-11,
            );
        }
    }
}
#[test]
fn arbitrary_partition_and_replay_match_ideal_trajectory() {
    for initial in [[1., 1., 0., 0.], [0.1, 0.2, 2., 1.]] {
        let mut one = Reaction2x2::new(initial, ESTER_K);
        let mut many = one.clone();
        let mut replay = one.clone();
        let dt = [0.01, 0.07, 0.24, 0.004, 0.3, 0.001];
        let period: f64 = dt.iter().sum();
        one.advance(period * 100.);
        for _ in 0..100 {
            for t in dt {
                many.advance(t);
                replay.advance(t);
            }
        }
        assert_eq!(many.amounts, replay.amounts);
        assert_eq!(many.time, replay.time);
        for (a, b) in many.amounts.into_iter().zip(one.amounts) {
            close("partition invariant extent", a, b, 1e-12, 1e-11);
        }
    }
}
#[test]
fn invalid_constructor_arguments_rejected_and_invalid_time_ignored() {
    for initial in [
        [-1., 1., 0., 0.],
        [f64::NAN, 1., 0., 0.],
        [1., f64::INFINITY, 0., 0.],
    ] {
        assert!(std::panic::catch_unwind(|| Reaction2x2::new(initial, ESTER_K)).is_err());
    }
    for k in [0., -1., f64::NAN, f64::INFINITY] {
        assert!(std::panic::catch_unwind(|| Reaction2x2::new([1., 1., 0., 0.], k)).is_err());
    }
    let mut w = Reaction2x2::default();
    w.advance(0.25);
    let old = w.clone();
    for dt in [0., -1., f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        w.advance(dt);
        assert_eq!(w.amounts, old.amounts);
        assert_eq!(w.time, old.time);
    }
}

#[test]
fn explicit_species_addition_changes_atom_budget_once_and_respects_capacity() {
    let mut w = Reaction2x2::default();
    w.advance(0.5);
    let before = w.atom_totals();
    let initial = w.amounts;
    let accepted = w.add_species(3, 0.75);
    close("accepted amount", accepted, 0.75, 1e-15, 0.);
    for i in 0..4 {
        close(
            "added species only",
            w.amounts[i],
            initial[i] + if i == 3 { accepted } else { 0. },
            1e-14,
            0.,
        );
    }
    for (i, (&old, new)) in before.iter().zip(w.atom_totals()).enumerate() {
        close(
            "external atom addition",
            new - old,
            accepted * ESTER_SPECIES[3].atoms_ch_o[i] as f64,
            1e-12,
            0.,
        );
    }
    let fed = w.clone();
    w.advance(8.);
    assert_balance(&fed, &w);
    let remaining = 12. - w.amounts.iter().sum::<f64>();
    let accepted = w.add_species(0, 100.);
    close("capacity accepted", accepted, remaining, 1e-12, 0.);
    close("total capacity", w.amounts.iter().sum(), 12., 1e-12, 0.);
    let before = w.amounts;
    assert_eq!(w.add_species(1, 1.), 0.);
    assert_eq!(w.add_species(4, 1.), 0.);
    for n in [-1., 0., f64::NAN, f64::INFINITY] {
        assert_eq!(w.add_species(0, n), 0.);
    }
    assert_eq!(w.amounts, before);
}

#[test]
fn heat_extent_is_not_changed_by_external_species_inputs() {
    let mut w = Reaction2x2::default();
    w.advance(3.);
    let extent = w.reaction_extent;
    assert!(extent > 0.);
    let before = w.amounts[2];
    w.add_species(2, 0.2);
    assert_eq!(w.reaction_extent, extent);
    w.advance(1.);
    assert!((w.reaction_extent - extent - (w.amounts[2] - before - 0.2)).abs() < 1e-12);
}


#[test]
fn gpu_checkpoint_preserves_stoichiometry_and_rejects_bad_state() {
    use chemlab_sim::chemistry::reaction::Reaction2x2;
    let mut cpu=Reaction2x2::default();
    let mut target=cpu.clone();
    let atoms=cpu.atom_totals();
    for _ in 0..240 {
        cpu.advance(0.1);
        assert!(target.apply_gpu_state(&cpu.gpu_state()));
    }
    for (a,b) in atoms.into_iter().zip(target.atom_totals()) {assert!((a-b).abs()<1e-10);}
    for (a,b) in cpu.amounts.into_iter().zip(target.amounts) {assert!((a-b).abs()<1e-6);}
    let mut bad=target.gpu_state();bad[0]+=0.01;
    assert!(!target.apply_gpu_state(&bad));
    bad=target.gpu_state();bad[4]-=1.;
    assert!(!target.apply_gpu_state(&bad));
}
