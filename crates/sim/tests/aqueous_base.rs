mod common;
use chemlab_sim::chemistry::aqueous::*;

use common::close;

fn sodium(w: &AqueousWorld) -> f64 {
    w.cells.iter().map(|c| c.sodium_mol).sum()
}
fn enthalpy(w: &AqueousWorld) -> f64 {
    w.cells.iter().map(|c| c.enthalpy_j).sum()
}
fn check_budget(w: &AqueousWorld) {
    close(
        "sodium+undissolved solid [mol]",
        sodium(w) + w.solid_base_mol(),
        w.added_base_mol,
        1e-13,
        1e-9,
    );
    close("enthalpy [J]", enthalpy(w), w.added_enthalpy_j, 1e-10, 1e-9);
    for (i, c) in w.cells.iter().enumerate() {
        assert!(c.sodium_mol >= 0.);
        assert!(c.sodium_concentration_mol_l() <= MAX_LOCAL_SODIUM_MOL_L + 1e-12);
        if !w.is_active(i) {
            assert_eq!(c.sodium_mol, 0.);
        }
    }
}
#[test]
fn charge_mass_action_and_acid_neutral_alkaline_equivalents() {
    for temp in [15., 25., 35.] {
        for sulfate in [0., 0.0001, 0.001, 0.01] {
            for na in [0., 0.0001, 0.001, 2. * sulfate, 0.02] {
                let q = speciate_solution(sulfate, na, temp);
                close(
                    "charge",
                    q.hydrogen_mol_l + na,
                    q.hydroxide_mol_l + q.bisulfate_mol_l + 2. * q.sulfate_mol_l,
                    1e-12,
                    1e-9,
                );
                close(
                    "sulfate",
                    q.bisulfate_mol_l + q.sulfate_mol_l,
                    sulfate,
                    1e-15,
                    1e-12,
                );
                close(
                    "Kw",
                    q.hydrogen_mol_l * q.hydroxide_mol_l,
                    q.kw,
                    1e-20,
                    1e-10,
                );
                if sulfate > 0. {
                    close(
                        "Ka2",
                        q.hydrogen_mol_l * q.sulfate_mol_l / q.bisulfate_mol_l,
                        q.ka2,
                        1e-8,
                        1e-7,
                    );
                }
            }
        }
    }
    let acid = speciate_solution(0.001, 0., 25.);
    let equival = speciate_solution(0.001, 0.002, 25.);
    let excess = speciate_solution(0.001, 0.003, 25.);
    assert!(acid.ph < 3. && (equival.ph - 7.).abs() < 0.1 && excess.ph > 10.9);
}
#[test]
fn solid_dissolution_is_local_time_dependent_and_conservative() {
    let mut w = AqueousWorld::new();
    let n = w.add_base_pellet(25., NX / 2, NZ / 2);
    close("accepted dose", n, 25., 1e-12, 1e-12);
    assert_eq!(sodium(&w), 0.);
    assert_eq!(w.pellet_fields().len(), 4);
    w.step(0., 0.);
    assert_eq!(sodium(&w), 0.);
    w.step(0.2, 0.);
    let first = sodium(&w);
    assert!(first > 0. && first < 25e-6);
    let far = ix(NX / 2 - 5, 0, NZ / 2 - 5);
    assert!(w.cells[far].sodium_mol < first * 1e-4);
    assert!(w.stats()[4] > 25.);
    check_budget(&w);
    for _ in 0..40 {
        w.step(0.25, 1.);
    }
    assert!(sodium(&w) > first);
    assert!(w.stats()[2] > 7.);
    assert_eq!(w.sodium_fields().len(), N);
    check_budget(&w);
    close(
        "chemical heat",
        w.chemical_heat_j,
        -w.cells.iter().map(|c| c.chemical_enthalpy_j()).sum::<f64>(),
        1e-9,
        1e-8,
    );
}
#[test]
fn acid_base_heat_balance_and_replay() {
    let mut a = AqueousWorld::new();
    a.add_acid(1., NX / 2, NZ / 2);
    let initial_ph = a.stats()[2];
    a.add_base_pellet(100., NX / 2, NZ / 2);
    let mut b = a.clone();
    for _ in 0..24 {
        a.step(0.5, 1.);
        b.step(0.5, 1.);
    }
    assert_eq!(a.fields(), b.fields());
    assert_eq!(a.sodium_fields(), b.sodium_fields());
    assert_eq!(a.pellet_fields(), b.pellet_fields());
    assert!(a.stats()[2] > initial_ph);
    assert!(a.stats()[3] > 25.);
    assert!(a.cells.iter().map(|c| c.neutralized_mol).sum::<f64>() > 0.);
    check_budget(&a);
    close(
        "heat including imported acid state",
        a.chemical_heat_j,
        a.added_enthalpy_j - a.cells.iter().map(|c| c.chemical_enthalpy_j()).sum::<f64>(),
        1e-8,
        1e-8,
    );
}
#[test]
fn pellet_geometry_and_dilute_budgets_are_enforced() {
    let mut w = AqueousWorld::new();
    assert_eq!(w.add_base_pellet(100., 0, 0), 0.);
    assert_eq!(w.add_base_pellet(100., NX, 0), 0.);
    assert_eq!(w.add_base_pellet(f64::NAN, NX / 2, NZ / 2), 0.);
    close(
        "accepted dose cap",
        w.add_base_pellet(1000., NX / 2, NZ / 2),
        100.,
        1e-12,
        1e-12,
    );
    for _ in 0..100 {
        w.add_base_pellet(100., NX / 2, NZ / 2);
    }
    assert!(w.added_base_mol <= 0.2 * MAX_SODIUM_MOL_L + 1e-12);
    check_budget(&w);
    assert_eq!(
        AqueousWorld::empty().add_base_pellet(10., NX / 2, NZ / 2),
        0.
    );
}

#[test]
fn btb_color_field_changes_locally_from_dissolving_solid_and_not_at_distance() {
    let mut w = AqueousWorld::new();
    let before = w.btb_fields();
    let center_x = NX / 2;
    let center_z = NZ / 2;
    let far = ix(NX / 2 - 5, 0, NZ / 2 - 5);
    assert!(w.add_base_pellet(25., NX / 2, NZ / 2) > 0.);
    assert_eq!(before, w.btb_fields()); // undissolved solid cannot color a remote cell
    w.step(0.2, 0.);
    let after = w.btb_fields();
    assert_eq!(after.len(), N);
    let local_change = (0..NY)
        .map(|y| {
            let i = ix(center_x, y, center_z);
            after[i] - before[i]
        })
        .fold(0., f32::max);
    assert!(
        local_change > 0.3,
        "near falling pellet change {local_change}"
    );
    assert!(
        (after[far] - before[far]).abs() < 0.01,
        "remote {} -> {}",
        before[far],
        after[far]
    );
    for (i, c) in w.cells.iter().enumerate() {
        if !w.is_active(i) || !c.wet() {
            assert_eq!(after[i], 0.);
        }
    }
    check_budget(&w);
}
#[test]
fn btb_color_responds_to_local_acid_and_base_in_opposite_directions() {
    let mut w = AqueousWorld::new();
    let neutral = w.btb_fields();
    w.add_acid(1., NX / 2, NZ / 2);
    w.step(0.1, 0.);
    let acid = w.btb_fields();
    assert!(acid.iter().zip(&neutral).any(|(a, b)| *b - *a > 0.1));
    w.add_base_pellet(100., NX / 2, NZ / 2);
    for _ in 0..80 {
        w.step(0.1, 1.);
    }
    let base = w.btb_fields();
    assert!(base.iter().zip(&acid).any(|(a, b)| *a - *b > 0.3));
    check_budget(&w);
}

#[test]
fn full_gpu_particle_checkpoint_rejects_creation_and_rewind() {
    let mut w=AqueousWorld::new();
    w.add_base_pellet(25.,NX/2,NZ/2);
    w.add_base_pellet(25.,NX/2,NZ/2);
    let initial=w.transport_pellets();
    let field=w.transport_fields(w.transport_height());
    let mut invalid=initial.clone();invalid[4]=invalid[3]*1.01;
    assert!(!w.apply_full_resident(&field,&invalid,0.05));
    invalid=initial.clone();invalid[1]+=1.;
    assert!(!w.apply_full_resident(&field,&invalid,0.05));
    invalid=initial.clone();invalid[8*2..8*3].copy_from_slice(&initial[..8]);
    assert!(!w.apply_full_resident(&field,&invalid,0.05));
    assert_eq!(w.elapsed_s,0.);
    assert!(w.apply_full_resident(&field,&initial,0.05));
    check_budget(&w);
    assert_eq!(w.elapsed_s,0.05);
}


#[test]
fn still_water_continues_dissolving_and_diffusing_a_grain() {
    let mut w=AqueousWorld::new();
    w.add_base_pellet(100.,NX/2,NZ/2);
    for _ in 0..20 {w.step(0.05,0.);}
    let first=sodium(&w);
    for _ in 0..240 {w.step(0.05,0.);}
    let second=sodium(&w);
    eprintln!("still water: dissolved at 1 s = {} umol; at 13 s = {} umol",first*1e6,second*1e6);
    assert!(first>0. && second-first>2e-6 && second<100e-6);
    assert!(w.cells.iter().filter(|c|c.sodium_mol>1e-9).count()>1);
    check_budget(&w);
}

#[test]
fn residual_liquid_motion_survives_drive_and_decays_conservatively() {
    let mut motion=LiquidMotion::default();
    let mut w=AqueousWorld::new();
    w.add_acid(10.,NX/2-4,NZ/2);
    let drive=motion.advance(0.05,1.,25.);
    assert!(drive[0]>drive[1] && drive[1]>0.);
    w.step_flow(0.05,drive[0],drive[1]);
    let mut still=w.clone();
    let before=w.fields();
    for _ in 0..30 {
        let f=motion.advance(0.05,0.,25.);
        assert!(f[0]>0. && f[1]>0.);
        w.step_flow(0.05,f[0],f[1]);
        still.step(0.05,0.);
    }
    assert_ne!(w.fields(),before);
    assert_ne!(w.fields(),still.fields());
    check_budget(&w);
    motion.advance(60.,0.,25.);
    assert!(!motion.active());
    let mut cooler=LiquidMotion::default();let mut warmer=LiquidMotion::default();
    cooler.advance(1.,1.,25.);warmer.advance(1.,1.,25.);
    cooler.advance(1.,0.,10.);warmer.advance(1.,0.,40.);
    assert!(cooler.swirl<warmer.swirl);
}
