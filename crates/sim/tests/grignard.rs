use chemlab_sim::chemistry::grignard::*;
#[test]
fn product_formula_matches_nist_identity() {
    // NIST Chemistry WebBook CAS 617-94-7: C9H12O, 2-phenylpropan-2-ol.
    let g = GrignardModel::default();
    assert_eq!(g.alcohol(), Atoms([9, 12, 1, 0, 0]));
    assert_eq!(g.alcohol_name(), "2-Phenylpropan-2-ol");
    assert_eq!(g.alcohol_class(), "tertiary alcohol");
}
#[test]
fn all_catalog_pairs_have_conservative_formula_ledgers() {
    for b in 0..3 {
        for c in 0..3 {
            for s in 0..3 {
                let mut g = GrignardModel::default();
                assert!(g.select(b, c, s));
                let total = g.total_atoms();
                for _ in 0..5 {
                    assert!(g.next());
                    assert_eq!(total, g.total_atoms());
                }
                assert_eq!(g.stage, Stage::PhaseView);
                assert!(!g.next());
                assert_eq!(g.ledger()[1], g.alcohol());
                assert_eq!(g.ledger()[2], SALT_LEDGER);
            }
        }
    }
}
#[test]
fn diagrams_transfer_intermediate_without_creating_atoms() {
    let mut g = GrignardModel::default();
    assert!(g.next());
    let initial = g.total_atoms();
    assert_eq!(g.ledger()[0], g.organomagnesium());
    assert!(g.next());
    assert_eq!(g.ledger()[0], Atoms::default());
    assert_eq!(g.ledger()[1], g.organomagnesium() + g.carbonyl().atoms);
    assert_eq!(initial, g.total_atoms());
    assert!(!g.select(1, 1, 1));
}
#[test]
fn invalid_catalog_indices_do_not_mutate_selection() {
    let mut g = GrignardModel::default();
    assert!(!g.select(3, 0, 0));
    assert!(!g.select(0, 3, 0));
    assert!(!g.select(0, 0, 3));
    assert_eq!(g.alcohol(), Atoms([9, 12, 1, 0, 0]));
}

#[test]
fn runtime_conserves_elements_and_mass_at_every_fraction() {
    for b in 0..3 { for c in 0..3 { for carrier in 0..3 {
        let mut r=GrignardRuntime::default();
        assert!(r.select(b,c,carrier));
        let initial=r.atom_totals();
        let initial_mass=formula_mass(initial);
        for _ in 0..600 {
            r.advance(0.01);
            let actual=r.atom_totals();
            for (a,e) in actual.into_iter().zip(initial) { assert!((a-e).abs()<1e-10); }
            assert!((formula_mass(actual)-initial_mass).abs()<1e-8);
            assert!(r.snapshot().amounts.iter().flatten().all(|q|*q>=0.));
        }
        r.advance(1.);
        assert_eq!(r.snapshot().amounts[1][ALCOHOL],1.);
        assert_eq!(r.snapshot().amounts[2][SALT],1.);
    }}}
}
#[test]
fn runtime_transfer_decreases_source_and_increases_receiver() {
    let mut r=GrignardRuntime::default();r.advance(2.5);
    let snap=r.snapshot();
    for species in [CARRIER,ORGANOMAGNESIUM] {
        assert_eq!(snap.amounts[0][species],0.5);
        assert_eq!(snap.amounts[1][species],0.5);
    }
    assert_eq!(snap.amounts[0][MG],0.);
    r.advance(0.5);
    assert_eq!(r.snapshot().amounts[0][ORGANOMAGNESIUM],0.);
    assert_eq!(r.snapshot().amounts[1][ORGANOMAGNESIUM],1.);
}
#[test]
fn masses_match_nist_reference_with_0_01_g_mol_tolerance() {
    let mut r=GrignardRuntime::default();
    let f=r.formulas();
    assert!((formula_mass(f[HALIDE])-157.008).abs()<0.01);
    assert!((formula_mass(f[CARBONYL])-58.0791).abs()<0.01);
    assert!((formula_mass(f[CARRIER])-72.1057).abs()<0.01);
    assert!(r.select(0,0,1));
    assert!((formula_mass(r.formulas()[CARRIER])-74.1216).abs()<0.01);
    assert!(r.select(0,0,2));
    assert!((formula_mass(r.formulas()[CARRIER])-92.1384).abs()<0.01);
}
#[test]
fn closed_inventory_rejects_invalid_transfers_and_overconsumption() {
    use chemlab_sim::compartment::Inventory;
    let mut n=Inventory::<2,2>::default();n.amounts[0][0]=1.;
    assert!(!n.transfer(0,0,0,1.));
    assert!(!n.transfer(0,1,0,1.01));
    assert!(!n.react(0,[-1.,1.],1.01));
    assert_eq!(n.amounts,[[1.,0.],[0.,0.]]);
    assert!(n.transfer(0,1,0,0.25));
    assert_eq!(n.amounts,[[0.75,0.],[0.25,0.]]);
}
