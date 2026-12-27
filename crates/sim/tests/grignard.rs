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
            for s in 0..2 {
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
    assert!(!g.select(0, 0, 2));
    assert_eq!(g.alcohol(), Atoms([9, 12, 1, 0, 0]));
}
