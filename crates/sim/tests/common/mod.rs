//! Shared scenario fixtures and assertions. All quantities in SI unless named otherwise.
#![allow(dead_code)]
use chemlab_sim::{
    AIR_CAP, CAP_WATER, CP_VAPOR, CP_WATER, Cell, LATENT_0, N, NX, NY, NZ, World, ix,
};

pub const ROOM: f32 = 20.0;
pub const MASS_ABS_KG: f64 = 1e-6; // one milligram, summing f32 fields in f64
pub const ENERGY_ABS_J: f64 = 0.05; // local-step conservation budget
pub const ENERGY_LONG_ABS_J: f64 = 2.0;
pub const ENERGY_LONG_REL: f64 = 2e-4;
pub const TEMP_ABS_C: f64 = 0.005;

/// Build a cell using the model's sensible/latent energy convention. Test cases
/// that verify the convention calculate their expected answer independently.
pub fn cell(water_kg: f32, vapor_kg: f32, temp_c: f32) -> Cell {
    Cell {
        water: water_kg,
        vapor: vapor_kg,
        energy: (AIR_CAP + water_kg * CP_WATER + vapor_kg * CP_VAPOR) * temp_c
            + vapor_kg * LATENT_0,
    }
}
pub fn empty(temp_c: f32) -> World {
    let mut world = World::new();
    world.cells.fill(cell(0.0, 0.0, temp_c));
    world.elapsed = 0.0;
    world.external_energy = 0.0;
    world.added_mass = 0.0;
    world
}
#[derive(Clone, Copy, Debug)]
pub struct Totals {
    pub liquid_kg: f64,
    pub vapor_kg: f64,
    pub energy_j: f64,
    pub added_kg: f64,
    pub boundary_j: f64,
    pub elapsed_s: f64,
}
impl Totals {
    pub fn of(w: &World) -> Self {
        Self {
            liquid_kg: w.cells.iter().map(|c| c.water as f64).sum(),
            vapor_kg: w.cells.iter().map(|c| c.vapor as f64).sum(),
            energy_j: w.cells.iter().map(|c| c.energy as f64).sum(),
            added_kg: w.added_mass,
            boundary_j: w.external_energy,
            elapsed_s: w.elapsed,
        }
    }
    pub fn mass(self) -> f64 {
        self.liquid_kg + self.vapor_kg
    }
}
/// Mixed tolerance: absolute term handles expected zero; relative term scales
/// long-run energy budgets. Always print units/values when failing.
pub fn close(name: &str, actual: f64, expected: f64, abs: f64, rel: f64) {
    let tolerance = abs + rel * expected.abs();
    assert!(
        actual.is_finite() && expected.is_finite() && (actual - expected).abs() <= tolerance,
        "{name}: got {actual:.12e}; expected {expected:.12e}; tolerance {tolerance:.12e}"
    );
}
pub fn assert_budget(before: Totals, after: Totals, energy_abs_j: f64, energy_rel: f64) {
    close(
        "H2O mass balance [kg]",
        after.mass() - before.mass(),
        after.added_kg - before.added_kg,
        MASS_ABS_KG,
        0.0,
    );
    close(
        "energy balance [J]",
        after.energy_j - before.energy_j,
        after.boundary_j - before.boundary_j,
        energy_abs_j,
        energy_rel,
    );
}
pub fn assert_valid(w: &World) {
    assert_eq!(w.cells.len(), N);
    for (i, c) in w.cells.iter().enumerate() {
        assert!(
            c.water.is_finite()
                && c.vapor.is_finite()
                && c.energy.is_finite()
                && c.temp().is_finite(),
            "nonfinite cell {i}: {c:?}"
        );
        assert!(
            c.water >= 0.0 && c.vapor >= 0.0,
            "negative phase mass at {i}: {c:?}"
        );
        assert!(
            c.water <= CAP_WATER + 1e-10,
            "liquid capacity exceeded at {i}: {c:?}"
        );
    }
}
pub fn phase_center_y(w: &World, vapor: bool) -> f64 {
    let mut m = 0.;
    let mut moment = 0.;
    for z in 0..NZ {
        for y in 0..NY {
            for x in 0..NX {
                let c = w.cells[ix(x, y, z)];
                let q = if vapor { c.vapor } else { c.water } as f64;
                m += q;
                moment += q * (y as f64 + 0.5);
            }
        }
    }
    assert!(m > 0.0, "no phase to measure");
    moment / m
}
/// Common thermal-pass contract: one energy value per cell, ordered exactly as
/// `ix`, same physical parameters and dt. Passive heat must conserve total
/// energy and return finite values. Useful for importing a GPU readback too.
pub fn assert_heat_contract(w: &World, result: &[f32]) {
    assert_eq!(result.len(), N, "thermal backend shape mismatch");
    assert!(
        result.iter().all(|v| v.is_finite()),
        "thermal backend returned nonfinite energy"
    );
    let expected: f64 = w.cells.iter().map(|c| c.energy as f64).sum();
    close(
        "passive thermal energy [J]",
        result.iter().map(|&v| v as f64).sum(),
        expected,
        ENERGY_ABS_J,
        2e-7,
    );
}
