use chemlab_sim::layers::{
    aqueous_diffusivity, oil_properties, slice_capacity_ml, LayerModel, CAPACITY_ML, LAYER_COUNT,
};
fn close(a: f64, b: f64, tol: f64) {
    assert!((a - b).abs() <= tol, "{a} != {b} (tol {tol})");
}
#[test]
fn source_grade_properties_independent_25c_reference() {
    let (rho, mu) = oil_properties(25.).unwrap();
    // Dow PMX-200 100 cSt independently: SG 0.964, 100 cSt; compare to
    // model grade Shin-Etsu KF-96 100 cSt, not cross-grade identity.
    close(rho, 964., 2.);
    close(mu, 0.0964, 0.0003);
    let (lo, ml) = oil_properties(20.).unwrap();
    let (hi, mh) = oil_properties(30.).unwrap();
    assert!(lo > rho && rho > hi && ml > mu && mu > mh);
    assert!(oil_properties(19.).is_none());
}
#[test]
fn measured_aqueous_diffusivity_endpoints() {
    close(aqueous_diffusivity(25., 0.02).unwrap(), 9.28e-10, 1e-17);
    close(aqueous_diffusivity(25., 0.80).unwrap(), 1.63e-10, 1e-17);
    assert!(aqueous_diffusivity(30., 0.5).unwrap() > aqueous_diffusivity(20., 0.5).unwrap());
}
#[test]
fn sphere_geometry_and_capacity() {
    close(
        (0..LAYER_COUNT).map(slice_capacity_ml).sum(),
        CAPACITY_ML,
        1e-9,
    );
    let mut w = LayerModel::empty();
    close(w.add_liquid(0, 1000.), CAPACITY_ML, 1e-9);
    close(w.add_liquid(1, 10.), 0., 1e-9);
    assert!(w.fields().chunks_exact(6).all(|f| (f[3] - 1.).abs() < 1e-5));
    assert_eq!(w.add_liquid(3, 1.), 0.);
    assert_eq!(w.add_liquid(0, f64::NAN), 0.);
}
#[test]
fn initial_three_layers_stir_and_settle_conservatively() {
    let mut w = LayerModel::default();
    let t = w.totals_ml();
    assert!(w.stats()[13] < 0.1 && w.stats()[14] > 0.95);
    w.advance(20., 1.);
    let mixed = w.stats();
    assert!(
        mixed[13] > 0.10 && mixed[13] < 0.80,
        "bottom-up mixing must be gradual {mixed:?}"
    );
    assert!(
        mixed[14] > 0.80,
        "upper oil should not instantly mix {mixed:?}"
    );
    for _ in 0..120 {
        w.advance(10., 0.);
    }
    let after = w.stats();
    assert!(
        after[13] >= mixed[13] - 0.03,
        "water and glycerol must stay miscible {after:?}"
    );
    assert!(after[14] > 0.93, "oil should separate {after:?}");
    for (a, b) in t.into_iter().zip(w.totals_ml()) {
        close(a, b, 1e-7);
    }
    for f in w.fields().chunks_exact(6) {
        assert!(f.iter().all(|x| x.is_finite() && *x >= 0.), "{f:?}");
        assert!(f[3] <= 1.000001);
        if f[3] > 1e-6 {
            close((f[0] + f[1] + f[2]) as f64, 1., 1e-6);
        }
    }
}
#[test]
fn adding_dense_liquid_at_top_does_not_create_or_destroy_species() {
    let mut w = LayerModel::empty();
    w.add_liquid(2, 100.);
    w.add_liquid(1, 100.);
    w.add_liquid(0, 100.);
    let before = w.stats()[14];
    w.advance(1200., 0.);
    let after = w.stats()[14];
    assert!(after > before);
    for x in w.totals_ml() {
        close(x, 100., 1e-8);
    }
    let old = w.stats();
    w.advance(-1., 0.);
    w.advance(1., f64::NAN);
    assert_eq!(w.stats(), old);
}

#[test]
fn stirring_front_advances_only_from_bottom_at_start() {
    let mut w = LayerModel::default();
    let totals = w.totals_ml();
    w.advance(0.25, 1.);
    let f = w.stir_fields();
    assert!(f[0] > 0.);
    assert_eq!(f[3 * 15], 0.);
    assert_eq!(f[3 * 19], 0.);
    for (a, b) in totals.into_iter().zip(w.totals_ml()) {
        close(a, b, 1e-8);
    }
}
#[test]
fn viscous_oil_limits_activity_near_surface_under_same_drive() {
    let mut water = LayerModel::empty();
    let mut oil = LayerModel::empty();
    water.add_liquid(0, 840.);
    oil.add_liquid(2, 840.);
    water.advance(20., 1.);
    oil.advance(20., 1.);
    let a = water.stir_fields();
    let b = oil.stir_fields();
    assert!(a[3 * 30] > 0.4, "water activity {}", a[3 * 30]);
    assert!(b[3 * 30] < a[3 * 30] * 0.1, "oil activity {}", b[3 * 30]);
    assert!(b[0] < a[0]);
    let initial = b[0];
    oil.advance(30., 0.);
    assert!(oil.stir_fields()[0] < initial * 0.02);
}
#[test]
fn long_stir_of_water_rich_mix_then_separation_preserves_mixed_aqueous_phase() {
    let mut w = LayerModel::empty();
    w.add_liquid(1, 5.);
    w.add_liquid(0, 100.);
    w.add_liquid(2, 60.);
    let totals = w.totals_ml();
    for _ in 0..60 {
        w.advance(5., 1.);
    }
    let mixed = w.stats();
    assert!(mixed[13] > 0.90, "{mixed:?}");
    assert!(mixed[14] < 0.8, "{mixed:?}");
    for _ in 0..120 {
        w.advance(10., 0.);
    }
    let after = w.stats();
    assert!(after[13] > 0.9 && after[14] > 0.9, "{after:?}");
    for (a, b) in totals.into_iter().zip(w.totals_ml()) {
        close(a, b, 1e-7);
    }
}

#[test]
fn gpu_column_checkpoint_preserves_volume_species_and_phase() {
    let mut m=LayerModel::default();
    m.advance(13.2,0.65);
    let initial=m.totals_ml();
    let field=m.gpu_state();
    let old_phase=m.stir_fields();
    assert!(m.apply_gpu_state(&field,0.25));
    for (a,b) in initial.into_iter().zip(m.totals_ml()) {close(a,b,1e-8);}
    let actual=m.stir_fields();
    for (a,b) in old_phase.iter().zip(actual) {close(*a as f64,b as f64,1e-6);}
    assert!((m.stats()[4]-13.45).abs()<1e-5);
    let accepted=m.stats();
    let mut invalid=m.gpu_state();invalid[0]+=1.;
    assert!(!m.apply_gpu_state(&invalid,0.1));
    invalid=m.gpu_state();invalid[3]=f32::NAN;
    assert!(!m.apply_gpu_state(&invalid,0.1));
    invalid=m.gpu_state();invalid[5]=2.;
    assert!(!m.apply_gpu_state(&invalid,0.1));
    assert!(!m.apply_gpu_state(&m.gpu_state(),-1.));
    assert_eq!(m.stats(),accepted);
}
#[test]
fn gpu_column_constants_match_reference_temperature() {
    let mut m=LayerModel::default();
    assert!(m.set_temperature(30.));
    let c=m.gpu_constants();
    let w=chemlab_sim::materials::water_liquid_properties(303.15).unwrap();
    close(c[2] as f64,w.density_kg_m3,0.001);
    close(c[3] as f64,w.dynamic_viscosity_pa_s,1e-9);
    close(c[4] as f64,oil_properties(30.).unwrap().0,0.001);
    close(c[5] as f64,oil_properties(30.).unwrap().1,1e-8);
}
