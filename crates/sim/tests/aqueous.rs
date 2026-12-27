//! Dilute aqueous thermochemistry: analytical equilibrium, thermal balance,
//! bounded conservative transport and geometry. Not a concentrated-acid model.
mod common;
use chemlab_sim::chemistry::aqueous::*;
use chemlab_sim::thermal;
use common::close;
#[derive(Clone, Copy, Debug)]
struct Totals {
    water: f64,
    sulfate: f64,
    enthalpy: f64,
    q: f64,
}
fn totals(w: &AqueousWorld) -> Totals {
    Totals {
        water: w.cells.iter().map(|c| c.solvent_kg).sum(),
        sulfate: w.cells.iter().map(|c| c.sulfate_mol).sum(),
        enthalpy: w.cells.iter().map(|c| c.enthalpy_j).sum(),
        q: w.cells.iter().map(|c| c.dissociated_mol).sum(),
    }
}
fn assert_conserved(a: Totals, b: Totals, solvent_kg: f64, sulfate_mol: f64, enthalpy_j: f64) {
    close("solvent [kg]", b.water - a.water, solvent_kg, 1e-11, 1e-9);
    close(
        "analytical sulfate [mol]",
        b.sulfate - a.sulfate,
        sulfate_mol,
        1e-13,
        1e-9,
    );
    close(
        "total enthalpy [J]",
        b.enthalpy - a.enthalpy,
        enthalpy_j,
        1e-8,
        1e-9,
    )
}
fn assert_valid(w: &AqueousWorld) {
    let fields = w.fields();
    assert_eq!(fields.len(), 4 * N);
    for (i, c) in w.cells.iter().enumerate() {
        assert!(
            c.solvent_kg.is_finite()
                && c.sulfate_mol.is_finite()
                && c.enthalpy_j.is_finite()
                && c.dissociated_mol.is_finite()
                && c.ph.is_finite()
                && c.temperature_c.is_finite(),
            "bad cell {i} {c:?}"
        );
        assert!(
            c.solvent_kg >= -1e-14
                && c.solvent_kg <= CELL_WATER_KG + 1e-14
                && c.sulfate_mol >= -1e-14
                && c.dissociated_mol >= -1e-14
                && c.dissociated_mol <= c.sulfate_mol + 1e-14,
            "invalid conserved quantity {i}: {c:?}"
        );
        if !w.is_active(i) {
            assert_eq!(&fields[4 * i..4 * i + 4], &[0.; 4]);
            assert_eq!(
                (c.solvent_kg, c.sulfate_mol, c.enthalpy_j, c.dissociated_mol),
                (0., 0., 0., 0.)
            );
        } else if c.wet() {
            assert!(c.concentration_mol_l() <= STOCK_CONCENTRATION_MOL_L + 1e-9);
            close(
                "total thermal enthalpy [J]",
                c.enthalpy_j,
                c.solvent_kg * 4180. * (c.temperature_c - 25.)
                    + SECOND_DISSOCIATION_ENTHALPY_J_MOL * c.dissociated_mol,
                1e-10,
                0.,
            );
        }
    }
}

#[test]
fn reusable_thermal_helper_reverses_sensible_and_stored_enthalpy() {
    let total = thermal::total_enthalpy_j(25.1_f64, -15., 100., 25.);
    close("enthalpy [J]", total, -5., 1e-11, 0.);
    close(
        "temperature [C]",
        thermal::temperature_c(total, -15., 100., 25.),
        25.1,
        1e-11,
        0.,
    );
}
#[test]
fn sulfate_speciation_obeys_mass_charge_kw_and_ka2() {
    for temp in [5., 25., 60.] {
        for c in [0., 1e-12, 1e-8, 1e-6, 0.0001, 0.002, 0.02] {
            let e = speciate_sulfate(c, temp);
            close(
                "sulfate balance [M]",
                e.bisulfate_mol_l + e.sulfate_mol_l,
                c,
                1e-14,
                1e-10,
            );
            close(
                "charge balance [M]",
                e.hydrogen_mol_l,
                e.hydroxide_mol_l + e.bisulfate_mol_l + 2. * e.sulfate_mol_l,
                1e-13,
                1e-10,
            );
            close(
                "water ion product",
                e.hydrogen_mol_l * e.hydroxide_mol_l,
                e.kw,
                1e-22,
                1e-10,
            );
            if c > 0. {
                close(
                    "Ka2",
                    e.hydrogen_mol_l * e.sulfate_mol_l / e.bisulfate_mol_l,
                    e.ka2,
                    1e-10,
                    1e-8,
                );
            }
            close("pH", e.ph, -e.hydrogen_mol_l.log10(), 1e-12, 0.);
        }
    }
}
#[test]
fn analytical_reference_values_and_dilution_behavior_at_25c() {
    let pure = speciate_sulfate(0., 25.);
    close("neutral pure water pH", pure.ph, 7., 1e-11, 0.);
    let stock = speciate_sulfate(0.02, 25.);
    close("Ka2", stock.ka2, 0.012, 1e-14, 0.);
    close("stock pH", stock.ph, 1.58055, 0.001, 0.);
    let dilute = speciate_sulfate(0.002, 25.);
    assert!(dilute.ph > stock.ph);
    assert!(dilute.sulfate_mol_l / 0.002 > stock.sulfate_mol_l / 0.02);
    let warmer = speciate_sulfate(0.02, 50.);
    assert!(
        warmer.ka2 < stock.ka2,
        "exothermic dissociation should have lower Ka at high T"
    );
    assert!(
        speciate_sulfate(0., 50.).ph < 7.,
        "water pH neutral point shifts with temperature"
    );
}
#[test]
fn pre_equilibrated_stock_dilution_releases_only_incremental_second_dissociation_heat() {
    let stock = AqueousCell::at(0.01, STOCK_CONCENTRATION_MOL_L, 25.);
    let water = AqueousCell::at(0.20, 0., 25.);
    let mut mixed = AqueousCell {
        sodium_mol: 0.,
        neutralized_mol: 0.,
        solvent_kg: stock.solvent_kg + water.solvent_kg,
        sulfate_mol: stock.sulfate_mol,
        enthalpy_j: stock.enthalpy_j + water.enthalpy_j,
        dissociated_mol: stock.dissociated_mol,
        temperature_c: 25.,
        ph: 7.,
    };
    let before = mixed;
    let q = mixed.equilibrate();
    assert!(
        q > 0. && q < 4.,
        "heat must be tiny for this dilute virtual solution: {q}"
    );
    assert!(
        mixed.temperature_c > 25. && mixed.temperature_c < 25.01,
        "no artificial large temperature spike"
    );
    assert_eq!(mixed.enthalpy_j, before.enthalpy_j);
    close(
        "heat from change in dissociation [J]",
        q,
        -SECOND_DISSOCIATION_ENTHALPY_J_MOL * (mixed.dissociated_mol - before.dissociated_mol),
        1e-12,
        0.,
    );
    close(
        "sensible temperature increase [J]",
        q,
        4180. * mixed.solvent_kg * (mixed.temperature_c - 25.),
        1e-10,
        0.,
    );
    assert!(mixed.ph > stock.ph);
    assert!(
        mixed.equilibrate().abs() < 1e-10,
        "equilibrium should be idempotent"
    );
}
#[test]
fn beaker_mask_and_local_injection_no_wall_leak() {
    let mut w = AqueousWorld::new();
    let a = totals(&w);
    close(
        "initial water [mL]",
        a.water * 1000.,
        INITIAL_WATER_ML,
        1e-8,
        0.,
    );
    assert_eq!(a.sulfate, 0.);
    assert_eq!(w.add_acid(10., 0, 0), 0.);
    assert_eq!(w.add_water(10., NX, NZ), 0.);
    assert!(w.probe(0, 0, 0).is_none());
    assert!(w.probe(NX / 2, NY - 1, NZ / 2).is_none());
    let actual = w.add_acid(10., NX / 2, NZ / 2);
    close("accepted pour [mL]", actual, 10., 1e-8, 0.);
    let after = totals(&w);
    assert_conserved(
        a,
        after,
        w.added_solvent_kg,
        w.added_sulfate_mol,
        w.added_enthalpy_j,
    );
    close(
        "stock sulfate moles",
        after.sulfate,
        0.010 * 0.02,
        1e-13,
        0.,
    );
    assert!((0..N).all(|i| w.is_active(i)
        == (((i % NX) as f64 - (NX as f64 - 1.) / 2.).powi(2) + ((i / (NX * NY)) as f64 - (NX as f64 - 1.) / 2.).powi(2) <= BEAKER_RADIUS_CELLS.powi(2))));
    assert_valid(&w);
    let far = ix(3, 6, 11);
    assert_eq!(w.cells[far].sulfate_mol, 0.);
    w.step(0.05, 0.);
    assert!(w.cells[far].concentration_mol_l() < 1e-8);
    assert_valid(&w);
    assert_conserved(after, totals(&w), 0., 0., 0.);
}
#[test]
fn diluted_stock_is_metered_not_counted_as_fresh_reaction_heat() {
    let mut w = AqueousWorld::empty();
    let a = totals(&w);
    let accepted = w.add_acid(1., NX / 2, NZ / 2);
    close("pour [mL]", accepted, 1., 1e-9, 0.);
    w.step(0.05, 0.);
    assert_conserved(
        a,
        totals(&w),
        w.added_solvent_kg,
        w.added_sulfate_mol,
        w.added_enthalpy_j,
    );
    assert!(w.chemical_heat_j.abs() < 1e-10);
    close("stock mean temperature", w.stats()[3] as f64, 25., 1e-7, 0.);
}
#[test]
fn molecular_diffusion_is_slow_and_local_with_no_stir() {
    let mut w = AqueousWorld::empty();
    let a = ix(NX / 2, 0, NZ / 2);
    let b = ix(NX / 2 + 1, 0, NZ / 2);
    w.cells[a] = AqueousCell::at(CELL_WATER_KG, 0.02, 25.);
    w.cells[b] = AqueousCell::at(CELL_WATER_KG, 0., 25.);
    let before = totals(&w);
    w.step(0.025, 0.);
    assert_conserved(before, totals(&w), 0., 0., 0.);
    assert!(w.cells[b].sulfate_mol > 0.);
    assert!(
        w.cells[a].concentration_mol_l() - w.cells[b].concentration_mol_l() > 0.005,
        "without stirring no global immediate homogenization"
    );
    assert_valid(&w);
}
#[test]
fn magnetic_stirring_reduces_concentration_variance_while_preserving_enthalpy() {
    let mut unstirred = AqueousWorld::new();
    unstirred.add_acid(10., NX / 2, NZ / 2);
    let start = totals(&unstirred);
    let mut stirred = unstirred.clone();
    let clock = std::time::Instant::now();
    for _ in 0..200 {
        unstirred.step(0.05, 0.);
        stirred.step(0.05, 1.);
    }
    let au = totals(&unstirred);
    let as_ = totals(&stirred);
    assert_conserved(start, au, 0., 0., 0.);
    assert_conserved(start, as_, 0., 0., 0.);
    assert_valid(&unstirred);
    assert_valid(&stirred);
    let s0 = unstirred.stats();
    let s1 = stirred.stats();
    println!(
        "10s pair runtime {:?}; unstirred std {:.7}M, stirred std {:.7}M, mean T {:.6}C, heat {:.6}J, predicted pH {:.5}",
        clock.elapsed(),
        s0[7],
        s1[7],
        s1[3],
        s1[6],
        s1[2]
    );
    assert!(s1[7] < s0[7] * 0.7, "stir should materially improve mixing");
    assert!(s1[6] > 0. && s1[3] > 25. && s1[3] < 25.02);
    close(
        "heat ledger vs transported q [J]",
        stirred.chemical_heat_j,
        -SECOND_DISSOCIATION_ENTHALPY_J_MOL
            * (as_.q - speciate_sulfate(STOCK_CONCENTRATION_MOL_L, 25.).sulfate_mol_l * 0.01),
        1e-8,
        1e-9,
    );
}
#[test]
fn replay_determinism_and_readback_consistency() {
    let mut a = AqueousWorld::new();
    let mut b = a.clone();
    for i in 0..12 {
        if i == 0 {
            a.add_acid(3., NX / 2 - 1, NZ / 2 - 1);
            b.add_acid(3., NX / 2 - 1, NZ / 2 - 1);
        }
        if i == 4 {
            a.add_water(2., NX / 2 - 1, NZ / 2 - 1);
            b.add_water(2., NX / 2 - 1, NZ / 2 - 1);
        }
        a.step(0.05, 0.8);
        b.step(0.05, 0.8);
    }
    assert_eq!(a.fields(), b.fields());
    assert_eq!(a.stats(), b.stats());
    let i = ix(NX / 2 - 1, 1, NZ / 2 - 1);
    let p = a.probe(NX / 2 - 1, 1, NZ / 2 - 1).unwrap();
    let f = a.fields();
    assert_eq!(p, [f[4 * i + 2], f[4 * i + 3], f[4 * i + 1]]);
    assert_valid(&a);
    let before = a.fields();
    a.step(f64::NAN, 1.);
    a.step(0., 1.);
    assert_eq!(before, a.fields());
}

#[test]
fn passive_time_lapse_spreads_local_solute_in_still_refined_beaker() {
    let mut world = AqueousWorld::new();
    let a = ix(NX/2, 0, NZ/2);
    let b = ix(NX/2+1, 0, NZ/2);
    world.cells[a] = AqueousCell::at(CELL_WATER_KG, 0.002, 25.);
    let start = totals(&world);
    let mut advanced = 0.;
    let initial = world.cells[a].concentration_mol_l();
    for _ in 0..60 {
        advanced += world.passive_step(2.);
    }
    assert_eq!(advanced,120.);
    assert!(world.cells[b].concentration_mol_l() > 0.00001);
    assert!(world.cells[a].concentration_mol_l() < 0.95 * initial);
    assert_conserved(start, totals(&world), 0., 0., 0.);
    assert_valid(&world);
    assert!((NX as f64 * CELL_EDGE_M - 0.12).abs()<1e-12);
    assert!((BEAKER_RADIUS_CELLS*CELL_EDGE_M-0.05).abs()<1e-12);
    println!("Still diffusion {} s, source {:.6} M, neighbor {:.6} M", advanced, world.cells[a].concentration_mol_l(), world.cells[b].concentration_mol_l());
}

#[test]
fn pure_solvent_fast_path_matches_temperature_dependent_equilibrium() {
    for t in [10.,25.,40.,70.] {
        let w=AqueousCell::at(CELL_WATER_KG,0.,t);
        let mut c=w;
        assert_eq!(c.equilibrate(),0.);
        close("temperature", c.temperature_c,t,1e-10,0.);
        close("pure solvent pH",c.ph,speciate_solution(0.,0.,t).ph,1e-12,0.);
        assert_eq!(c.enthalpy_j,w.enthalpy_j);
    }
}

#[test]
fn cropped_compute_boundary_is_transactional_and_preserves_ledgers() {
    let mut w=AqueousWorld::new();
    let height=w.transport_height();
    assert!(height<NY && height>1);
    let initial=totals(&w);
    let packed=w.transport_fields(height);
    assert_eq!(packed.len(),NX*NZ*height*8);
    assert!(!w.apply_transport(&w.transport_fields(height-1),0.05));
    let mut bad=packed.clone();bad[0]=0.5;
    assert!(!w.apply_transport(&bad,0.05));
    let mut bad=packed.clone();
    for q in bad.chunks_exact_mut(8){q[0]=0.;}
    assert!(!w.apply_transport(&bad,0.05));
    assert_eq!(w.elapsed_s,0.);
    assert!(w.apply_transport(&packed,0.05));
    assert_conserved(initial,totals(&w),0.,0.,0.);
    assert_valid(&w);
    assert_eq!(w.elapsed_s,0.05);
}

#[test]
fn resident_snapshot_checks_conserved_inputs_and_chemical_state() {
    let mut w=AqueousWorld::new();
    let height=w.transport_height();
    let before=totals(&w);
    let initial=w.transport_fields(height);
    let mut invalid=initial.clone();
    let wet=invalid.chunks_exact(8).position(|p|p[0]>0.5).unwrap();
    invalid[wet*8+5]=0.001;
    assert!(!w.apply_resident(&invalid,0.4));
    let mut invalid=initial.clone();invalid[wet*8]=0.;
    assert!(!w.apply_resident(&invalid,0.4));
    assert_eq!(w.elapsed_s,0.);
    assert!(w.apply_resident(&initial,0.4));
    assert_conserved(before,totals(&w),0.,0.,0.);
    assert_valid(&w);
    assert_eq!(w.elapsed_s,0.4);
    w.add_base_pellet(25.,NX/2,NZ/2);
    assert!(!w.apply_resident(&initial,0.4));
}

#[test]
fn zero_reference_enthalpy_accepts_roundoff_but_not_energy_creation() {
    let mut w=AqueousWorld::new();
    let height=w.transport_height();
    let before=totals(&w);
    let mut field=w.transport_fields(height);
    let wet=field.chunks_exact(8).position(|p|p[0]>0.5).unwrap();
    field[8*wet+4]=0.1;
    assert!(!w.apply_full_resident(&field,&w.transport_pellets(),0.05));
    field[8*wet+4]=1e-9;
    assert!(w.apply_full_resident(&field,&w.transport_pellets(),0.05));
    assert_conserved(before,totals(&w),0.,0.,0.);
}
