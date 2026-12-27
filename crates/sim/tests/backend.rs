//! Numerical/API regressions: checked separately from analytic physics.
mod common;
use chemlab_sim::*;
use common::*;

#[test]
fn invalid_heat_readback_is_rejected_atomically() {
    let mut w = World::new();
    let expected = w.packed();
    let mut wrong = w.heat_cpu(1.0);
    wrong[N / 2] = f32::NAN;
    assert!(!w.apply_heat(&wrong));
    assert_eq!(w.packed(), expected);
    wrong[N / 2] = f32::INFINITY;
    assert!(!w.apply_heat(&wrong));
    assert_eq!(w.packed(), expected);
    assert!(!w.apply_heat(&[0.0]));
    assert_eq!(w.packed(), expected);
}
#[test]
fn staged_backend_pipeline_matches_single_cpu_step_exactly() {
    let mut reference = World::new();
    let mut staged = reference.clone();
    for _ in 0..20 {
        reference.step_cpu(0.5, 1200.0, 0.3);
        staged.prepare(0.5, 1200., 0.3);
        let out = staged.heat_cpu(0.5);
        assert_heat_contract(&staged, &out);
        assert!(staged.apply_heat(&out));
        staged.finish(0.5);
    }
    assert_eq!(reference.packed(), staged.packed());
    assert_eq!(reference.stats(), staged.stats());
    assert_eq!(reference.elapsed, staged.elapsed);
    assert_eq!(reference.external_energy, staged.external_energy);
}
#[test]
fn same_initial_state_and_commands_replay_deterministically() {
    let run = || {
        let mut w = World::new();
        for i in 0..30 {
            if i == 10 {
                w.add_water(6, 7, 3.0)
            }
            w.step_cpu(0.5, 800.0, 0.2)
        }
        w
    };
    let a = run();
    let b = run();
    assert_eq!(a.packed(), b.packed());
    assert_eq!(a.stats(), b.stats());
}
#[test]
fn renderer_readback_layout_matches_si_cells_and_columns() {
    let mut w = empty(20.0);
    let (x, y, z) = (3, 2, 4);
    let i = ix(x, y, z);
    w.cells[i] = cell(CAP_WATER * 0.5, 2e-8, 45.0);
    let packed = w.packed();
    assert_eq!(packed.len(), 4 * N);
    assert_eq!(
        &packed[4 * i..4 * i + 4],
        &[w.cells[i].water, w.cells[i].vapor, w.cells[i].energy, 0.0]
    );
    let vapor = w.vapor();
    assert_eq!(vapor.len(), N);
    assert_eq!(vapor[i], 2e-8);
    assert_eq!(vapor.iter().filter(|q| **q > 0.0).count(), 1);
    let surface = w.surface();
    assert_eq!(surface.len(), 2 * NX * NZ);
    let a = 2 * (x + NX * z);
    close("column height [cells]", surface[a] as f64, 0.5, 1e-6, 0.0);
    close(
        "column temp [C]",
        surface[a + 1] as f64,
        45.0,
        TEMP_ABS_C,
        0.0,
    );
    let stats = w.stats();
    close(
        "display liquid [g]",
        stats[0] as f64,
        w.cells[i].water as f64 * 1000.,
        1e-7,
        0.0,
    );
    close(
        "display vapor [g]",
        stats[1] as f64,
        w.cells[i].vapor as f64 * 1000.,
        1e-7,
        0.0,
    );
}

#[test]
fn zero_step_preserves_room_temperature_state_and_counters() {
    let mut w = World::new();
    let before = w.packed();
    let t = Totals::of(&w);
    w.step_cpu(0.0, 2500.0, 1.0);
    assert_eq!(before, w.packed());
    assert_eq!(w.elapsed, t.elapsed_s);
    assert_eq!(w.external_energy, t.boundary_j);
}
#[test]
fn finite_out_of_range_controls_are_clamped_to_supported_bounds() {
    let mut a = World::new();
    let mut b = a.clone();
    a.step_cpu(2.0, 5000.0, 2.0);
    b.step_cpu(1.0, 2500.0, 1.0);
    assert_eq!(a.packed(), b.packed());
    assert_eq!(a.stats(), b.stats());
    let mut a = World::new();
    let mut b = a.clone();
    a.step_cpu(0.25, -100.0, -2.0);
    b.step_cpu(0.25, 0.0, 0.0);
    assert_eq!(a.packed(), b.packed());
    assert_eq!(a.stats(), b.stats());
}
