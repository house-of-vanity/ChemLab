use chemlab_sim::materials::*;
fn close(actual: f64, expected: f64, rel: f64, context: &str) {
    assert!(
        (actual - expected).abs() <= expected.abs() * rel,
        "{context}: {actual} vs {expected}"
    );
}
#[test]
fn iapws_table_8_reference_points() {
    // IAPWS SR6-08(2011), Table 8. First/last explicitly metastable liquid.
    for (t, rho, mu, cp, k) in [
        (260., 997.068360, 3058.36075e-6, 4300.17472, 0.515628010),
        (298.15, 997.047013, 889.996774e-6, 4181.44618, 0.606502308),
        (375., 957.009710, 276.207245e-6, 4217.74697, 0.677913788),
    ] {
        let p = water_liquid_properties(t).unwrap();
        close(p.density_kg_m3, rho, 1e-7, "rho");
        close(p.dynamic_viscosity_pa_s, mu, 1e-7, "mu");
        close(p.specific_heat_j_kg_k, cp, 1e-7, "cp");
        close(
            p.thermal_conductivity_w_m_k.unwrap(),
            k,
            1e-7,
            "conductivity",
        );
    }
}
#[test]
fn historical_independent_water_viscosity_reference() {
    // NIST JPCRD saturated-water table 5, independent previous reference: 20/40/60 C.
    for (t, mu, nu) in [
        (293.15, 1003e-6, 1.005e-6),
        (313.15, 653.1e-6, 0.6583e-6),
        (333.15, 466.8e-6, 0.4748e-6),
    ] {
        let p = water_liquid_properties(t).unwrap();
        close(
            p.dynamic_viscosity_pa_s,
            mu,
            0.01,
            "independent water dynamic",
        );
        close(
            p.kinematic_viscosity_m2_s(),
            nu,
            0.01,
            "independent water kinematic",
        );
    }
}
#[test]
fn glycerol_viscosity_against_segur_oberstar_measured_table_v() {
    // Segur & Oberstar (1951), Table V measured/smoothed data at 20 and 30 C.
    for (t, w, mu_mpa_s) in [
        (293.15, 0.2, 1.76),
        (293.15, 0.5, 6.00),
        (293.15, 0.8, 60.1),
        (293.15, 1., 1412.),
        (303.15, 0.2, 1.35),
        (303.15, 0.5, 4.21),
        (303.15, 0.8, 33.9),
        (303.15, 1., 612.),
    ] {
        close(
            glycerol_water_viscosity_pa_s(t, w).unwrap(),
            mu_mpa_s * 0.001,
            0.05,
            "Segur/Oberstar viscosity",
        );
    }
}
#[test]
fn glycerol_density_against_evaluated_measured_table() {
    // Glycerine Producers Association (1963), Physical Properties of Glycerine
    // and its Solutions, table density near 20 C. Published values g/cm^3.
    for (w, rho) in [
        (0.2, 1046.90),
        (0.5, 1126.30),
        (0.8, 1208.50),
        (0.9, 1235.10),
    ] {
        close(
            glycerol_water_density_kg_m3(293.15, w).unwrap(),
            rho,
            0.001,
            "GPA density",
        );
    }
}
#[test]
fn phase_domain_and_positive_transport() {
    for invalid in [f64::NAN, f64::INFINITY, 0., 400.] {
        assert!(water_liquid_properties(invalid).is_none());
    }
    for w in [-0.1, 1.01, f64::NAN] {
        assert!(glycerol_water_properties(298.15, w).is_none());
    }
    assert!(glycerol_water_properties(323.15, 0.5).is_none());
    assert!(glycerol_water_viscosity_pa_s(323.15, 0.5).is_some());
    for w in [0., 0.1, 0.5, 0.8, 1.] {
        let p = glycerol_water_properties(298.15, w).unwrap();
        assert!(p.density_kg_m3 > 0. && p.dynamic_viscosity_pa_s > 0.);
        assert!(p.kinematic_viscosity_m2_s() > 0.);
        close(
            p.shear_stress_pa(10.).unwrap(),
            10. * p.dynamic_viscosity_pa_s,
            1e-12,
            "stress",
        );
        close(p.volume_m3(p.density_kg_m3).unwrap(), 1., 1e-12, "volume");
    }
    assert!(Material::RigidSolid
        .rheology(298.15)
        .unwrap()
        .dynamic_viscosity_pa_s()
        .is_none());
}
