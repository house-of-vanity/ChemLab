//! Analytic checks and physics invariants; no golden screenshots or game engine.
mod common;
use chemlab_sim::*;
use common::*;

#[test]
fn geometry_cell_volume_and_liquid_capacity_use_si_units() {
    close("cell edge [m]", DX as f64, 0.005, 1e-9, 0.0);
    close("cell volume [m^3]", VOLUME as f64, 1.25e-7, 1e-13, 0.0);
    close("water capacity [kg]", CAP_WATER as f64, 1.25e-4, 1e-10, 0.0);
    close(
        "water latent heat at boiling [J/kg]",
        LATENT_BOIL as f64,
        2_283_000.0,
        0.5,
        0.0,
    );
}
#[test]
fn grid_has_no_duplicate_or_wraparound_neighbors() {
    use std::collections::HashSet;
    let mut ids = HashSet::new();
    for z in 0..NZ {
        for y in 0..NY {
            for x in 0..NX {
                let i = ix(x, y, z);
                assert!(i < N);
                assert!(ids.insert(i));
                let ns: Vec<_> = adjacent(x, y, z).collect();
                let degree = 6
                    - usize::from(x == 0 || x == NX - 1)
                    - usize::from(y == 0 || y == NY - 1)
                    - usize::from(z == 0 || z == NZ - 1);
                assert_eq!(ns.len(), degree);
                assert_eq!(ns.iter().collect::<HashSet<_>>().len(), degree);
                for j in ns {
                    assert!(j < N && j != i);
                    let (xx, yy, zz) = (j % NX, (j / NX) % NY, j / (NX * NY));
                    assert_eq!(x.abs_diff(xx) + y.abs_diff(yy) + z.abs_diff(zz), 1);
                    assert!(adjacent(xx, yy, zz).any(|k| k == i));
                }
            }
        }
    }
    assert_eq!(ids.len(), N);
}
#[test]
fn sensible_heat_recovers_temperature_with_latent_energy_present() {
    // Analytic value independent of Cell::capacity()/temp().
    let w = 5e-5_f32;
    let v = 2e-6_f32;
    let capacity = 0.00015075 + 0.209 + 0.00402;
    let c = Cell {
        water: w,
        vapor: v,
        energy: (capacity * 42.0 + 5.0) as f32,
    };
    close(
        "heat capacity [J/K]",
        c.capacity() as f64,
        capacity,
        1e-7,
        0.0,
    );
    close("temperature [C]", c.temp() as f64, 42.0, TEMP_ABS_C, 0.0);
    close(
        "air conductivity [W/m/K]",
        cell(0., 0., 20.).conductivity() as f64,
        0.026,
        1e-7,
        0.0,
    );
    close(
        "water conductivity [W/m/K]",
        cell(CAP_WATER, 0., 20.).conductivity() as f64,
        0.6,
        1e-7,
        0.0,
    );
}
#[test]
fn initial_tank_state_is_room_temperature_and_expected_mass() {
    let w = World::new();
    assert_valid(&w);
    let t = Totals::of(&w);
    close(
        "initial liquid [kg]",
        t.liquid_kg,
        (NX - 4) as f64 * (NZ - 4) as f64 * 4.0 * 0.000125 * 0.91,
        MASS_ABS_KG,
        0.0,
    );
    assert_eq!(t.vapor_kg, 0.0);
    assert_eq!(t.elapsed_s, 0.0);
    assert_eq!(t.boundary_j, 0.0);
    assert!(
        w.cells
            .iter()
            .all(|c| (c.temp() - ROOM).abs() < TEMP_ABS_C as f32)
    );
}
#[test]
fn uniform_temperature_has_zero_conductive_flux_even_across_materials() {
    let w = World::new();
    let out = w.heat_cpu(1.0);
    assert_heat_contract(&w, &out);
    for (i, (&actual, c)) in out.iter().zip(&w.cells).enumerate() {
        close(
            &format!("cell {i} energy [J]"),
            actual as f64,
            c.energy as f64,
            2e-6,
            0.0,
        );
    }
}
#[test]
fn single_conductive_face_matches_analytic_flux_and_no_wraparound() {
    let mut w = empty(20.0);
    let hot = ix(0, 0, 0);
    let cold = ix(1, 0, 0);
    w.cells[hot] = cell(0., 0., 80.0);
    let dt = 0.01;
    let out = w.heat_cpu(dt);
    assert_heat_contract(&w, &out);
    let q = (dt * 0.005 * 0.026 * 60.0) as f64; // pure air: limiter inactive for this dt
    close(
        "one face gained heat [J]",
        (out[cold] - w.cells[cold].energy) as f64,
        q,
        1e-8,
        1e-5,
    );
    close(
        "corner lost heat across 3 faces [J]",
        (w.cells[hot].energy - out[hot]) as f64,
        3.0 * q,
        1e-8,
        1e-5,
    );
    assert_eq!(
        out[ix(NX - 1, 0, 0)],
        w.cells[ix(NX - 1, 0, 0)].energy,
        "x edge must not wrap"
    );
    assert_eq!(
        out[ix(0, NY - 1, 0)],
        w.cells[ix(0, NY - 1, 0)].energy,
        "y edge must not wrap"
    );
    assert_eq!(
        out[ix(0, 0, NZ - 1)],
        w.cells[ix(0, 0, NZ - 1)].energy,
        "z edge must not wrap"
    );
}
#[test]
fn conduction_does_not_overshoot_initial_temperature_range() {
    let mut w = empty(20.0);
    w.cells[ix(NX / 2, NY / 2, NZ / 2)] = cell(CAP_WATER, 0., 90.0);
    let before = Totals::of(&w);
    for _ in 0..20 {
        let e = w.heat_cpu(1.0);
        assert_heat_contract(&w, &e);
        assert!(w.apply_heat(&e));
        assert!(
            w.cells
                .iter()
                .all(|c| c.temp() >= 19.99 && c.temp() <= 90.01)
        );
    }
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.0);
}
#[test]
fn heater_input_is_metered_in_watts_times_seconds_and_dry_heater_is_off() {
    let mut w = empty(20.0);
    let i = ix(4, 0, 4);
    w.cells[i] = cell(CAP_WATER, 0., 20.0);
    let before = Totals::of(&w);
    w.prepare(0.25, 8.0, 0.0);
    let after = Totals::of(&w);
    close(
        "heater input [J]",
        after.boundary_j - before.boundary_j,
        2.0,
        1e-6,
        0.0,
    );
    close("elapsed [s]", after.elapsed_s, 0.25, 1e-9, 0.0);
    close(
        "wet cell gained [J]",
        (w.cells[i].energy - cell(CAP_WATER, 0., 20.).energy) as f64,
        2.0,
        1e-6,
        0.0,
    );
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
    let mut dry = empty(20.0);
    dry.prepare(1.0, 2500.0, 0.0);
    close("dry heater energy [J]", dry.external_energy, 0.0, 1e-6, 0.0);
}
#[test]
fn cooling_wall_removes_metered_energy_and_interior_unchanged_in_prepare() {
    let mut w = empty(50.0);
    let before = Totals::of(&w);
    let interior = ix(2, 2, 2);
    let e = w.cells[interior].energy;
    w.prepare(0.5, 0., 1.);
    let after = Totals::of(&w);
    assert!(w.cells[ix(0, 0, 0)].temp() < 50.0);
    assert!(after.boundary_j < 0.0);
    assert_eq!(w.cells[interior].energy, e);
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
}
#[test]
fn injected_room_temperature_water_accounts_for_mass_and_enthalpy() {
    let mut w = empty(20.);
    let before = Totals::of(&w);
    w.add_water(NX / 2, NZ / 2, 10.0);
    let after = Totals::of(&w);
    close(
        "injection [kg]",
        after.mass() - before.mass(),
        0.010,
        MASS_ABS_KG,
        0.0,
    );
    close(
        "injection sensible energy [J]",
        after.boundary_j - before.boundary_j,
        0.01 * 4180.0 * 20.0,
        0.01,
        0.0,
    );
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
    assert_valid(&w);
    assert!(
        w.cells
            .iter()
            .all(|c| (c.temp() - 20.).abs() < TEMP_ABS_C as f32)
    );
}
#[test]
fn injection_never_overfills_or_adds_more_than_accepted_capacity() {
    let mut w = empty(20.);
    w.cells.fill(cell(CAP_WATER, 0., 20.));
    let before = Totals::of(&w);
    w.add_water(0, 0, 50.);
    w.add_water(0, 0, -10.);
    let after = Totals::of(&w);
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
    assert_eq!(after.mass(), before.mass());
    assert_eq!(after.added_kg, 0.0);
    assert_valid(&w);
    let mut w = empty(20.);
    w.add_water(0, 0, 1000.);
    let t = Totals::of(&w);
    close(
        "corner accepted injection [kg]",
        t.mass(),
        3.0 * 3.0 * NY as f64 * CAP_WATER as f64,
        MASS_ABS_KG,
        0.0,
    );
    assert_valid(&w);
}
#[test]
fn superheated_water_changes_phase_and_condensation_releases_sensible_heat() {
    // Use public finish(): measure global invariants because transport follows phase change.
    let mut boil = empty(20.0);
    let x = ix(12, 5, 12);
    boil.cells[x] = cell(CAP_WATER * 0.8, 0., 120.);
    let before = Totals::of(&boil);
    boil.finish(0.25);
    let after = Totals::of(&boil);
    assert!(after.vapor_kg > 0.0 && after.liquid_kg < before.liquid_kg);
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
    assert_valid(&boil);
    let mut condense = empty(20.);
    condense.cells[x] = cell(0., 1e-6, 20.);
    let before = Totals::of(&condense);
    condense.finish(0.25);
    let after = Totals::of(&condense);
    assert!(after.liquid_kg > 0.0 && after.vapor_kg < before.vapor_kg);
    assert!(condense.cells.iter().any(|c| c.temp() > 21.));
    assert_budget(before, after, ENERGY_ABS_J, 0.0);
}
#[test]
fn liquid_falls_and_vapor_rises_in_reduced_order_transport() {
    let mut liquid = empty(0.);
    liquid.cells[ix(12, NY - 2, 12)] = cell(CAP_WATER * 0.9, 0., 0.);
    let before = Totals::of(&liquid);
    let y = phase_center_y(&liquid, false);
    liquid.finish(0.5);
    assert!(phase_center_y(&liquid, false) < y);
    assert_budget(before, Totals::of(&liquid), ENERGY_ABS_J, 0.0);
    assert_valid(&liquid);
    let mut gas = empty(110.);
    gas.cells[ix(12, 2, 12)] = cell(0., 1e-6, 110.);
    let before = Totals::of(&gas);
    let y = phase_center_y(&gas, true);
    gas.finish(0.5);
    assert!(phase_center_y(&gas, true) > y);
    assert_budget(before, Totals::of(&gas), ENERGY_ABS_J, 0.0);
    assert_valid(&gas);
}
#[test]
fn lateral_liquid_transport_moves_mass_into_same_level_neighbor() {
    let mut w = empty(0.);
    w.cells[ix(12, 0, 12)] = cell(CAP_WATER, 0., 0.);
    let before = Totals::of(&w);
    w.finish(0.5);
    assert!(w.cells[ix(13, 0, 12)].water > 0.0);
    assert!(w.cells[ix(12, 0, 13)].water > 0.0);
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.0);
    assert_valid(&w);
}
#[test]
fn long_heating_cooling_and_injection_cycle_preserves_budgets() {
    let mut w = World::new();
    let before = Totals::of(&w);
    let mut peak_vapor = 0.0_f64;
    for i in 0..240 {
        if i == 20 {
            w.add_water(12, 12, 10.0)
        }
        let heater = if i < 120 { 1500.0 } else { 0.0 };
        let cooling = if i < 120 { 0.0 } else { 1.0 };
        w.step_cpu(1.0, heater, cooling);
        assert_valid(&w);
        peak_vapor = peak_vapor.max(Totals::of(&w).vapor_kg);
    }
    let after = Totals::of(&w);
    assert!(peak_vapor > 0.0);
    assert!(
        after.vapor_kg < peak_vapor,
        "cooling should condense some vapor after heat off"
    );
    assert_budget(before, after, ENERGY_LONG_ABS_J, ENERGY_LONG_REL);
}
