use chemlab_sim::optics::*;

fn near(a: f64, b: f64, tol: f64) {
    assert!((a - b).abs() <= tol, "{a} != {b}");
}

#[test]
fn iupac_decadic_absorption_known_units_and_path() {
    // 10^4 M^-1 cm^-1 = 1000 m^2/mol. 0.1 mol/m^3 = 0.1 mM.
    let species = [(0.1, [1000., 200.])];
    let a = solution_absorbance(0.01, &species).unwrap();
    near(a[0], 1., 1e-12);
    near(a[1], 0.2, 1e-12);
    let t = solution_transmittance(0.01, &species).unwrap();
    near(t[0], 0.1, 1e-12);
    near(t[1], 0.6309573444801932, 1e-12);
    let twice = solution_transmittance(0.02, &species).unwrap();
    for i in 0..2 {
        near(twice[i], t[i] * t[i], 1e-12);
    }
}

#[test]
fn independent_absorbers_add_absorbance_not_rgb() {
    let one = solution_absorbance(0.01, &[(0.1, [1000., 100.])]).unwrap();
    let two = solution_absorbance(0.01, &[(0.05, [0., 1000.])]).unwrap();
    let mixture = solution_absorbance(0.01, &[(0.1, [1000., 100.]), (0.05, [0., 1000.])]).unwrap();
    for i in 0..2 {
        near(mixture[i], one[i] + two[i], 1e-12);
    }
    let empty = solution_transmittance::<2>(0.01, &[]).unwrap();
    assert_eq!(empty, [1., 1.]);
    assert_eq!(solution_transmittance(0., &[(2., [3.])]).unwrap(), [1.]);
}

#[test]
fn aqueous_btb_reference_species_and_independent_band_report() {
    // Shimada & Hasegawa 2017 report pKa 7.5, 433.0 and 615.5 nm.
    // Tatini et al. 2022 separately report peaks 433 and 616 nm.
    assert_eq!(BROMOTHYMOL_BLUE_PKA, 7.5);
    // Independent UV-visible Fig.2B, Beech et al. (RSC Adv. 2022): 434 and 615 nm.
    near(BROMOTHYMOL_BLUE_PEAKS_NM[0], 434., 1.);
    near(BROMOTHYMOL_BLUE_PEAKS_NM[1], 615., 1.);
    let midpoint = btb_fractions(7.5).unwrap();
    assert_eq!(midpoint, [0.5, 0.5]);
    let acid = btb_fractions(6.5).unwrap();
    let base = btb_fractions(8.5).unwrap();
    near(acid[0] / acid[1], 10., 1e-12);
    near(base[1] / base[0], 10., 1e-12);
    near(acid[0] + acid[1], 1., 1e-12);
    near(base[0] + base[1], 1., 1e-12);
    assert_eq!(indicator_fractions(-1000., 7.5), Some([1., 0.]));
    assert_eq!(indicator_fractions(1000., 7.5), Some([0., 1.]));
}

#[test]
fn measured_btb_batch_reference_normalization_not_pure_spectrum() {
    // Manufacturer CoA: A1%/1cm 291 at 433 nm/pH 5.8; 510 at 616 nm/pH 7.6.
    // At 1:1000 concentration scale, path fixed, absorbance scales linearly.
    // This is a unit-transformation test on measured batch reference data,
    // not independent validation of Beer-Lambert linearity beyond its domain.
    let refs = BTB_ABSORPTION_REFERENCE;
    assert_eq!([refs[0].ph, refs[1].ph], [5.8, 7.6]);
    let c = 0.01 / BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL;
    let expected = [0.291, 0.510];
    for i in 0..2 {
        let epsilon = refs[i]
            .epsilon_m2_mol(BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL)
            .unwrap();
        let a = solution_absorbance(0.01, &[(c, [epsilon])]).unwrap()[0];
        near(a, expected[i], 1e-12);
    }
}

#[test]
fn disjoint_surface_phases_weight_linear_reflectance_conservatively() {
    // Analytic areal mixture, intentionally synthetic reflectance values.
    let r = surface_reflectance(&[(0.75, [0.8, 0.4]), (0.25, [0.0, 1.0])]).unwrap();
    near(r[0], 0.6, 1e-12);
    near(r[1], 0.55, 1e-12);
    assert_eq!(
        surface_reflectance(&[(0., [0.4]), (1., [0.2])]).unwrap(),
        [0.2]
    );
    assert!(surface_reflectance(&[(0.8, [0.5])]).is_none());
}

#[test]
fn invalid_optics_inputs_rejected() {
    assert!(solution_transmittance(-1., &[(1., [1.])]).is_none());
    assert!(solution_transmittance(1., &[(-1., [1.])]).is_none());
    assert!(solution_transmittance(1., &[(1., [-1.])]).is_none());
    assert!(solution_transmittance(1., &[(1., [f64::NAN])]).is_none());
    assert!(surface_reflectance(&[(1., [1.1])]).is_none());
    assert!(surface_reflectance(&[(0.6, [0.5]), (0.6, [0.5])]).is_none());
    assert!(btb_fractions(f64::INFINITY).is_none());
}
