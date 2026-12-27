use chemlab_sim::{
    atmosphere::GasComponent,
    gas_exchange::{henry_co2_mol_kg_pa, GasExchange},
};

fn close(actual: f64, expected: f64, atol: f64, rtol: f64) {
    assert!(
        (actual - expected).abs() <= atol + rtol * expected.abs(),
        "actual {actual:.15e}, expected {expected:.15e}"
    );
}

#[test]
fn temperature_fit_matches_independent_postigo_katz_measurements() {
    // IUPAC-NIST SRD 106: Postigo & Katz, J. Solution Chem. 1987, 16, 1015-24.
    // Measured Henry volatility coefficients in MPa; convert at infinite dilution
    // H_molality = 1/(K_Pa * M_water_kg/mol). Not fitted to these rows.
    // https://srdata.nist.gov/solubility/sol_detail.aspx?sysID=62_59
    let measured_henry_volatility_mpa = [
        (15., 123.7),
        (20., 143.3),
        (25., 165.5),
        (30., 188.8),
        (35., 211.7),
    ];
    for (t, volatility) in measured_henry_volatility_mpa {
        let experimental = 1. / (volatility * 1e6 * 0.01801528);
        close(henry_co2_mol_kg_pa(t).unwrap(), experimental, 0., 0.025);
    }
}

#[test]
fn independent_curry_hazelton_1938_solubility_reference() {
    // JACS 1938, 60, 2271-3. NIST compiled molality at given partial pressure.
    // https://srdata.nist.gov/solubility/sol_detail.aspx?sysID=62_29
    let measured_mol_per_kg = 0.0337;
    close(
        henry_co2_mol_kg_pa(25.).unwrap() * 101325.,
        measured_mol_per_kg,
        0.,
        0.025,
    );
}

#[test]
fn pressure_units_partial_sum_and_thermal_range() {
    let mut w = GasExchange::new(0);
    close(w.total_dry_pressure_pa(), 101325., 1e-8, 1e-12);
    close(
        w.partial_pressure_pa(GasComponent::CarbonDioxide),
        40.53,
        1e-9,
        1e-12,
    );
    close(
        w.partial_pressure_pa(GasComponent::Oxygen),
        21227.5875,
        1e-8,
        1e-12,
    );
    close(w.co2_ppm(), 400., 1e-9, 1e-12);
    let total = w.total_co2_mol();
    for temp in [15., 25., 35.] {
        w.set_temperature(temp);
        let sum = [
            GasComponent::Oxygen,
            GasComponent::Nitrogen,
            GasComponent::Argon,
            GasComponent::CarbonDioxide,
        ]
        .into_iter()
        .map(|g| w.partial_pressure_pa(g))
        .sum();
        close(w.total_dry_pressure_pa(), sum, 1e-9, 1e-12);
        close(
            w.total_dry_pressure_pa(),
            101325. * (273.15 + temp) / 298.15,
            1e-8,
            1e-12,
        );
        close(w.total_co2_mol(), total, 1e-16, 1e-12);
    }
    assert_eq!(w.set_temperature(400.), 35.);
    assert_eq!(w.set_temperature(-100.), 15.);
    assert_eq!(w.set_temperature(f64::NAN), 15.);
    assert!(henry_co2_mol_kg_pa(14.99).is_none());
    assert!(henry_co2_mol_kg_pa(f64::INFINITY).is_none());
}

#[test]
fn finite_inventory_absorption_and_desorption_converge_to_henry() {
    for preset in 0..=2 {
        let mut w = GasExchange::new(preset);
        let initial = w.dissolved_co2_mol();
        let total = w.total_co2_mol();
        let equilibrium = w.equilibrium_dissolved_mol();
        for _ in 0..1000 {
            w.advance(0.1);
            assert!(w.dissolved_co2_mol() >= initial.min(equilibrium) - 1e-14);
            assert!(w.dissolved_co2_mol() <= initial.max(equilibrium) + 1e-14);
            assert!(w.gas_co2_mol() >= 0. && w.dissolved_co2_mol() >= 0.);
            close(w.total_co2_mol(), total, 1e-16, 1e-12);
        }
        w.advance(1e6);
        close(w.dissolved_co2_mol(), equilibrium, 1e-16, 1e-12);
        close(
            w.henry_target_mol_per_kg(),
            w.dissolved_mol_per_kg(),
            1e-15,
            1e-12,
        );
        if preset == 0 {
            assert!(w.dissolved_co2_mol() > initial);
        }
        if preset == 1 {
            assert!(w.dissolved_co2_mol() < initial);
        }
        if preset == 2 {
            close(w.dissolved_co2_mol(), initial, 1e-16, 1e-12);
        }
    }
}

#[test]
fn warming_and_cooling_move_equilibrium_in_expected_direction() {
    let mut w = GasExchange::new(2);
    let total = w.total_co2_mol();
    w.set_temperature(15.);
    w.advance(1e6);
    let colder = w.dissolved_co2_mol();
    w.set_temperature(35.);
    w.advance(1e6);
    assert!(w.dissolved_co2_mol() < colder);
    close(w.total_co2_mol(), total, 1e-16, 1e-12);
}

#[test]
fn exact_long_step_matches_many_short_steps_and_invalid_time_is_ignored() {
    let mut one = GasExchange::new(0);
    let mut many = one.clone();
    let baseline = one.stats();
    for dt in [f64::NAN, f64::INFINITY, 0., -1.] {
        one.advance(dt);
    }
    assert_eq!(one.stats(), baseline);
    one.advance(50.);
    for _ in 0..500 {
        many.advance(0.1);
    }
    close(one.elapsed_s(), many.elapsed_s(), 1e-10, 1e-12);
    close(
        one.dissolved_co2_mol(),
        many.dissolved_co2_mol(),
        1e-16,
        1e-12,
    );
    close(one.gas_co2_mol(), many.gas_co2_mol(), 1e-16, 1e-12);
    many.advance(f64::MAX);
    assert!(many.stats().into_iter().all(f32::is_finite));
    close(
        many.dissolved_co2_mol(),
        many.equilibrium_dissolved_mol(),
        1e-16,
        1e-12,
    );
}

#[test]
fn gpu_checkpoint_is_conservative_and_transactional(){
    use chemlab_sim::gas_exchange::GasExchange;
let mut model=GasExchange::default();let original=model.stats();
    let mut invalid=model.gpu_state();invalid[2]+=1.;
    assert!(!model.accept_gpu_state(&invalid));assert_eq!(model.stats(),original);
    let mut expected=model.clone();expected.advance(120.);
    assert!(model.accept_gpu_state(&expected.gpu_state()));
    assert!((model.dissolved_co2_mol()-expected.dissolved_co2_mol()).abs()<1e-10);
    assert!((model.total_co2_mol()-expected.total_co2_mol()).abs()<1e-16);
}
