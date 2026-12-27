//! Reference atmospheric composition and bounded long-step virtual corrosion.
mod common;
use chemlab_sim::atmosphere::*;
use chemlab_sim::corrosion::*;
use common::close;
#[test]
fn dry_reference_air_composition_temperature_pressure_and_vacuum() {
    let a = Atmosphere::reference_air(0.001);
    close(
        "O2 ppm",
        a.component_ppm(GasComponent::Oxygen),
        209500.,
        1e-8,
        0.,
    );
    close(
        "N2 ppm",
        a.component_ppm(GasComponent::Nitrogen),
        780800.,
        1e-8,
        0.,
    );
    close(
        "Ar ppm",
        a.component_ppm(GasComponent::Argon),
        9300.,
        1e-8,
        0.,
    );
    close(
        "CO2 ppm",
        a.component_ppm(GasComponent::CarbonDioxide),
        400.,
        1e-8,
        0.,
    );
    close(
        "dry air ideal pressure [Pa]",
        a.pressure_pa(),
        101325.,
        1e-8,
        0.,
    );
    close(
        "molar ideal-gas amount",
        a.total_moles(),
        101325. * 0.001 / (8.314462618 * 298.15),
        1e-14,
        0.,
    );
    assert_eq!(a.temperature_c(), 25.);
    let v = Atmosphere::vacuum(0.001, 25.);
    assert_eq!(v.total_moles(), 0.);
    assert_eq!(v.pressure_pa(), 0.);
    assert_eq!(v.component_ppm(GasComponent::Oxygen), 0.);
    assert_eq!(v.temperature_c(), 25.);
}
#[test]
fn finite_gas_consumption_stays_nonnegative_and_changes_only_selected_component() {
    let mut a = Atmosphere::reference_air(0.001);
    let o = a.component_moles(GasComponent::Oxygen);
    let n = a.component_moles(GasComponent::Nitrogen);
    let p = a.pressure_pa();
    assert_eq!(a.consume(GasComponent::Oxygen, -1.), 0.);
    assert_eq!(a.consume(GasComponent::Oxygen, f64::NAN), 0.);
    assert_eq!(a.consume(GasComponent::Oxygen, o * 2.), o);
    assert_eq!(a.component_moles(GasComponent::Oxygen), 0.);
    assert_eq!(a.component_moles(GasComponent::Nitrogen), n);
    assert_eq!(a.consume(GasComponent::Oxygen, 1.), 0.);
    assert!(a.pressure_pa() < p);
}
#[test]
fn one_year_reference_matches_published_penetration_and_mass_balance() {
    let mut w = CorrosionModel::new(false);
    w.advance(YEAR_S);
    let s = w.stats();
    close(
        "first year penetration [um]",
        w.penetration_um(),
        22.,
        1e-10,
        0.,
    );
    close("iron lost [mg]", s[2] as f64, 17.27, 1e-5, 0.);
    assert!(s[7] > s[2]);
    assert!(s[3] < 209500.);
    assert!(s[4] > 400.);
    assert!(s[5] < 101325.);
    assert_eq!(s[6], 25.);
    let extent = w.oxide_mol;
    let iron_loss = w.iron_initial_mol() - w.iron_remaining_mol;
    let oxygen_loss = w.oxygen_initial_mol() - w.atmosphere.component_moles(GasComponent::Oxygen);
    let moisture_loss = w.moisture_initial_mol() - w.moisture_remaining_mol;
    close("Fe atom inventory [mol]", iron_loss, extent, 1e-15, 0.);
    close(
        "O2 consumption [mol]",
        oxygen_loss,
        0.75 * extent,
        1e-15,
        0.,
    );
    close(
        "H2O consumption [mol]",
        moisture_loss,
        0.5 * extent,
        1e-15,
        0.,
    );
    close(
        "FeOOH oxygen atom balance [mol]",
        2. * extent,
        2. * oxygen_loss + moisture_loss,
        1e-15,
        0.,
    );
    close(
        "FeOOH hydrogen atom balance [mol]",
        extent,
        2. * moisture_loss,
        1e-15,
        0.,
    );
    close(
        "proxy rust mass [mg]",
        extent * 0.088851 * 1e6,
        iron_loss * 0.055845 * 1e6 + oxygen_loss * 0.031998 * 1e6 + moisture_loss * 0.018015 * 1e6,
        1e-9,
        0.,
    );
    assert!(
        w.iron_remaining_mol >= 0.
            && w.moisture_remaining_mol >= 0.
            && w.atmosphere.component_moles(GasComponent::Oxygen) >= 0.
    );
    let old = w.stats();
    w.advance(YEAR_S * 100.);
    assert_eq!(
        w.stats(),
        old,
        "reference horizon is capped, no universal extrapolation"
    );
}
#[test]
fn dry_air_and_vacuum_do_not_correspond_to_wet_oxygen_corrosion_model() {
    let mut dry = CorrosionModel::with_moisture(false, false);
    let base = dry.stats();
    dry.advance(YEAR_S);
    let a = dry.stats();
    assert_eq!(a[1], 0.);
    assert_eq!(a[2], 0.);
    assert_eq!(a[7], 0.);
    assert_eq!(a[8], base[8]);
    assert_eq!(a[5], base[5]);
    let mut vacuum = CorrosionModel::new(true);
    vacuum.advance(YEAR_S);
    let a = vacuum.stats();
    assert_eq!(a[1], 0.);
    assert_eq!(a[2], 0.);
    assert_eq!(a[3], 0.);
    assert_eq!(a[4], 0.);
    assert_eq!(a[5], 0.);
    assert_eq!(a[7], 0.);
    assert_eq!(a[8], 0.);
}
#[test]
fn daily_and_single_year_steps_are_equivalent_and_partial_age_resolves() {
    let mut daily = CorrosionModel::new(false);
    let mut full = CorrosionModel::new(false);
    for _ in 0..365 {
        daily.advance(86400.);
    }
    full.advance(YEAR_S);
    assert_eq!(daily.stats(), full.stats());
    let mut partial = CorrosionModel::new(false);
    partial.advance(YEAR_S * 0.25);
    close(
        "first quarter reference [um]",
        partial.penetration_um(),
        5.5,
        1e-11,
        0.,
    );
    let old = partial.stats();
    partial.advance(-10.);
    partial.advance(f64::INFINITY);
    partial.advance(f64::NAN);
    assert_eq!(partial.stats(), old);
    partial.reset(true);
    assert_eq!(partial.elapsed_s, 0.);
    assert_eq!(partial.oxide_mol, 0.);
    assert_eq!(partial.atmosphere.pressure_pa(), 0.);
}

#[test]
fn dry_air_partial_pressures_sum_to_atmospheric_pressure() {
    use chemlab_sim::atmosphere::{Atmosphere, GasComponent};
    let air = Atmosphere::reference_air(0.001);
    let sum = [
        GasComponent::Oxygen,
        GasComponent::Nitrogen,
        GasComponent::Argon,
        GasComponent::CarbonDioxide,
    ]
    .into_iter()
    .map(|g| air.partial_pressure_pa(g))
    .sum::<f64>();
    assert!((sum - 101325.).abs() < 1e-7);
    assert!((air.partial_pressure_pa(GasComponent::Oxygen) - 21227.5875).abs() < 1e-7);
}

#[test]
fn gpu_checkpoint_is_conservative_and_transactional(){
    use chemlab_sim::corrosion::CorrosionModel;
let mut model=CorrosionModel::new(true);let original=model.stats();
    let mut invalid=model.gpu_state();invalid[1]=1.;
    assert!(!model.accept_gpu_state(&invalid));assert_eq!(model.stats(),original);
    let mut model=CorrosionModel::new(false);let mut expected=model.clone();
    expected.advance(YEAR_S);assert!(model.accept_gpu_state(&expected.gpu_state()));
    assert!((model.penetration_um()-expected.penetration_um()).abs()<1e-4);
}
