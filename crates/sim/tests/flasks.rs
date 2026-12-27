//! Geometry, directional transport and tube topology regressions.
mod common;
use chemlab_sim::*;
use common::*;

fn dry_flask(temp: f32) -> World {
    let mut w = World::new_flask(false);
    for i in 0..N {
        if w.is_active(i) {
            w.cells[i] = cell(0., 0., temp);
        }
    }
    w
}
fn tube_cell(water: f32, vapor: f32, temp: f32) -> Cell {
    Cell {
        water,
        vapor,
        energy: (AIR_CAP * TUBE_AREA_CELLS + water * CP_WATER + vapor * CP_VAPOR) * temp
            + vapor * LATENT_0,
    }
}
fn pair_totals(p: &FlaskPair) -> Totals {
    let a = Totals::of(&p.source);
    let b = Totals::of(&p.receiver);
    Totals {
        liquid_kg: a.liquid_kg
            + b.liquid_kg
            + p.tube.segments.iter().map(|c| c.water as f64).sum::<f64>(),
        vapor_kg: a.vapor_kg
            + b.vapor_kg
            + p.tube.segments.iter().map(|c| c.vapor as f64).sum::<f64>(),
        energy_j: a.energy_j
            + b.energy_j
            + p.tube.segments.iter().map(|c| c.energy as f64).sum::<f64>(),
        added_kg: a.added_kg + b.added_kg,
        boundary_j: a.boundary_j + b.boundary_j + p.tube.external_energy,
        elapsed_s: a.elapsed_s,
    }
}
fn assert_mask(w: &World) {
    let f = w.packed();
    for (i, c) in w.cells.iter().enumerate() {
        if w.is_active(i) {
            assert_eq!(f[4 * i + 3], 1.0)
        } else {
            assert_eq!(
                (c.water, c.vapor, c.energy),
                (0., 0., 0.),
                "inactive cell {i}"
            );
            assert_eq!(&f[4 * i..4 * i + 4], &[0.; 4]);
        }
    }
}
fn assert_pair(p: &FlaskPair) {
    for w in [&p.source, &p.receiver] {
        assert_mask(w);
        assert_valid(w);
    }
    for (i, c) in p.tube.segments.iter().enumerate() {
        assert!(
            c.water >= 0.
                && c.water <= 1000. * TUBE_VOLUME
                && c.vapor >= 0.
                && c.energy.is_finite()
                && p.tube.temp(i).is_finite(),
            "tube cell {i}: {c:?}"
        );
    }
}

#[test]
fn flask_mask_matches_radial_profile_and_has_flat_base_narrow_neck() {
    let p = flask_profile();
    assert_eq!(p.len(), NY);
    assert_eq!(p[0], 8.);
    assert_eq!(p[1], 9.5);
    assert_eq!(p[2], 10.4);
    assert_eq!(p[7], 10.4);
    assert!(p[7..].windows(2).all(|v| v[0] >= v[1]));
    assert_eq!(&p[15..], &[2.5; 5]);
    let a = World::new_flask(true);
    let b = World::new_flask(false);
    assert!(a.active_count() < N && a.active_count() > 1000);
    for i in 0..N {
        let x = i % NX;
        let y = (i / NX) % NY;
        let z = i / (NX * NY);
        let r2 =
            (x as f32 - (NX as f32 - 1.) / 2.).powi(2) + (z as f32 - (NZ as f32 - 1.) / 2.).powi(2);
        assert_eq!(a.is_active(i), r2 <= p[y] * p[y]);
        assert_eq!(a.is_active(i), b.is_active(i));
    }
    assert!(Totals::of(&a).liquid_kg > 0.);
    assert_eq!(Totals::of(&b).mass(), 0.);
    assert_mask(&a);
    assert_mask(&b);
}
#[test]
fn mask_blocks_heat_mass_injection_and_cooling_acts_on_real_curved_walls() {
    let mut w = dry_flask(20.);
    let i = ix(1, 7, 11);
    assert!(!w.is_active(i));
    let wall = ix(2, 7, 11);
    assert!(w.is_active(wall));
    w.cells[wall] = cell(CAP_WATER * 0.5, 0., 95.);
    let before = Totals::of(&w);
    let e = w.heat_cpu(0.05);
    assert_eq!(e[i], 0.);
    assert_heat_contract(&w, &e);
    assert!(w.apply_heat(&e));
    w.finish(0.05);
    assert_mask(&w);
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.);
    let mut e = w.heat_cpu(0.05);
    e[i] = 1.;
    let old = w.packed();
    assert!(!w.apply_heat(&e));
    assert_eq!(old, w.packed());
    let mut w = dry_flask(50.);
    let before = Totals::of(&w);
    let middle = ix(12, 5, 12);
    w.prepare(0.05, 0., 1.);
    assert!(w.cells[wall].temp() < 50.);
    assert!((w.cells[middle].temp() - 50.).abs() < 1e-3);
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.);
    w.add_water(0, 0, 10.);
    assert_mask(&w);
}
#[test]
fn vapor_diffuses_downward_from_top_and_sideways_in_all_axes() {
    // Warm dry air isolates vapor transport from condensation.
    let mut w = dry_flask(110.);
    let top = ix(11, NY - 1, 11);
    w.cells[top] = cell(0., 1e-5, 110.);
    let before = Totals::of(&w);
    w.finish(0.05);
    for target in [ix(11, NY - 2, 11), ix(12, NY - 1, 11), ix(11, NY - 1, 12)] {
        assert!(
            w.cells[target].vapor > 0.,
            "gas did not diffuse toward {target}"
        );
    }
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.);
    assert_mask(&w);
}
#[test]
fn liquid_falls_one_cell_on_gravity_timescale() {
    close(
        "free fall time over one cell [s]",
        LIQUID_FALL_TIME as f64,
        (2. * 0.005 / 9.81_f64).sqrt(),
        5e-5,
        0.,
    );
    let mut w = dry_flask(0.);
    let top = ix(12, 7, 12);
    let below = ix(12, 6, 12);
    w.cells[top] = cell(CAP_WATER, 0., 0.);
    let before = Totals::of(&w);
    w.finish(LIQUID_FALL_TIME);
    let lower: f64 = w
        .cells
        .iter()
        .enumerate()
        .filter(|(i, _)| (i / NX) % NY < 7)
        .map(|(_, c)| c.water as f64)
        .sum();
    assert!(
        lower > before.mass() * 0.5,
        "more than half a cell should fall in about 0.032s"
    );
    assert!(w.cells[below].water > 0.);
    assert_budget(before, Totals::of(&w), ENERGY_ABS_J, 0.);
    assert_mask(&w);
}
#[test]
fn channel_has_real_volume_and_no_endpoint_teleportation() {
    let mut p = FlaskPair::new();
    p.source = dry_flask(110.);
    p.receiver = dry_flask(110.);
    p.tube.segments.fill(tube_cell(0., 0., 110.));
    assert_eq!(p.tube.segments.len(), TUBE_SEGMENTS);
    close(
        "tube physical segment volume [m3]",
        TUBE_VOLUME as f64,
        std::f64::consts::PI * 0.0125_f64.powi(2) * 0.005,
        1e-11,
        0.,
    );
    p.source.cells[ix(11, NY - 1, 11)] = cell(0., 1e-5, 110.);
    let before = pair_totals(&p);
    p.finish(0.05);
    assert!(p.tube.segments[0].vapor > 0.);
    assert_eq!(p.tube.segments[TUBE_SEGMENTS - 1].vapor, 0.);
    assert_eq!(Totals::of(&p.receiver).mass(), 0.);
    assert_eq!(p.transfer_rate, 0.);
    assert_budget(before, pair_totals(&p), ENERGY_ABS_J, 0.);
    assert_pair(&p);
}
#[test]
fn closed_tube_face_blocks_both_phases_and_reopening_transfers_locally() {
    let mut p = FlaskPair::new();
    p.source = dry_flask(110.);
    p.receiver = dry_flask(110.);
    p.tube.segments.fill(tube_cell(0., 0., 110.));
    let face = 12;
    assert!(p.tube.set_face_open(face, false));
    assert!(!p.tube.set_face_open(TUBE_SEGMENTS + 1, false));
    p.tube.segments[face - 1] = tube_cell(1e-4, 1e-5, 110.);
    let before = pair_totals(&p);
    for _ in 0..20 {
        p.finish(0.05)
    }
    assert!(
        p.tube.segments[face..]
            .iter()
            .all(|c| c.water == 0. && c.vapor == 0.)
    );
    assert_eq!(Totals::of(&p.receiver).mass(), 0.);
    assert_budget(before, pair_totals(&p), ENERGY_ABS_J, 0.);
    assert_pair(&p);
    p.tube.set_face_open(face, true);
    p.finish(0.05);
    assert!(p.tube.segments[face].vapor + p.tube.segments[face].water > 0.);
    assert_budget(before, pair_totals(&p), ENERGY_ABS_J, 0.);
}
#[test]
fn tube_outlet_is_bidirectional_and_conserves_mass_energy_in_both_directions() {
    let mut p = FlaskPair::new();
    p.source = dry_flask(110.);
    p.receiver = dry_flask(110.);
    p.tube.segments.fill(tube_cell(0., 0., 110.));
    p.tube.segments[TUBE_SEGMENTS - 1] = tube_cell(1e-4, 1e-5, 110.);
    let before = pair_totals(&p);
    p.finish(0.05);
    assert!(p.transfer_rate > 0.);
    assert!(Totals::of(&p.receiver).mass() > 0.);
    assert_budget(before, pair_totals(&p), ENERGY_ABS_J, 0.);
    assert_pair(&p);
    let mut p = FlaskPair::new();
    p.source = dry_flask(110.);
    p.receiver = dry_flask(110.);
    p.tube.segments.fill(tube_cell(0., 0., 110.));
    p.receiver.cells[ix(11, NY - 1, 11)] = cell(0., 1e-5, 110.);
    let before = pair_totals(&p);
    p.finish(0.05);
    assert!(p.transfer_rate < 0.);
    assert!(p.tube.segments[TUBE_SEGMENTS - 1].vapor > 0.);
    assert_budget(before, pair_totals(&p), ENERGY_ABS_J, 0.);
    assert_pair(&p);
}
#[test]
fn pair_heating_cooling_at_real_time_ticks_and_cpu_staged_backend_conserve_budgets() {
    let mut p = FlaskPair::new();
    let before = pair_totals(&p);
    let started = std::time::Instant::now();
    // 50 simulated s, fixed 20 Hz steps. This is a conservation/behavior test,
    // not a hard real-time benchmark threshold on arbitrary CI hosts.
    for _ in 0..1000 {
        p.step_cpu(0.05, 2500., 1.);
    }
    let after = pair_totals(&p);
    assert_budget(before, after, ENERGY_LONG_ABS_J, ENERGY_LONG_REL);
    assert_pair(&p);
    let s = p.source.stats();
    let r = p.receiver.stats();
    let t = p.tube.stats();
    println!(
        "50 simulated s took {:?}; source liquid/vapor {:.4}/{:.4}g, tube {:.4}/{:.4}g, receiver {:.4}/{:.4}g",
        started.elapsed(),
        s[0],
        s[1],
        t[0],
        t[1],
        r[0],
        r[1]
    );
    assert!(after.vapor_kg > 0.);
    assert!(
        t[0] + t[1] + r[0] + r[1] > 0.,
        "heated vapor should enter tube and receiver"
    );
    assert!(r[0] > 0., "cold receiver should gather condensed water");
    let mut a = p.clone();
    let mut b = p;
    a.step_cpu(0.05, 1200., 0.4);
    b.prepare(0.05, 1200., 0.4);
    let s = b.source.heat_cpu(0.05);
    let r = b.receiver.heat_cpu(0.05);
    assert!(b.source.apply_heat(&s));
    assert!(b.receiver.apply_heat(&r));
    b.finish(0.05);
    assert_eq!(a.source.packed(), b.source.packed());
    assert_eq!(a.receiver.packed(), b.receiver.packed());
    assert_eq!(a.tube.stats(), b.tube.stats());
}


#[test]
fn gpu_checkpoint_is_transactional_and_boundary_meter_is_incremental() {
    let mut device=FlaskPair::new();
    let mut reference=device.clone();
    let initial=device.gpu_snapshot();
    let initial_totals=pair_totals(&device);
    assert_eq!(device.gpu_face_mask(),(1<<25)-1);
    assert!(device.tube.set_face_open(12,false));
    assert_eq!(device.gpu_face_mask(),((1<<25)-1)&!(1<<12));
    assert!(device.tube.set_face_open(12,true));
    let mut bad=initial.clone();
    bad[0]=0.1; // solid cell, impossible amount
    assert!(!device.apply_gpu_checkpoint(&bad,0.05,0.));
    assert_eq!(pair_totals(&device).mass(),initial_totals.mass());
    let wet=initial.chunks_exact(8).position(|p|p[0]>0.).unwrap();
    bad=initial.clone();bad[wet*8+2]+=1.; // unmetered added energy
    assert!(!device.apply_gpu_checkpoint(&bad,0.05,0.));
    assert_eq!(device.source.elapsed,0.);
    for _ in 0..2 {
        reference.step_cpu(0.05,1000.,1.);
        let mut checkpoint=reference.gpu_snapshot();
        let receiver=reference.receiver.cells.iter().enumerate().find(|(i,_)|reference.receiver.is_active(*i)).unwrap().0;
        checkpoint[wet*8+4]=reference.source.external_energy as f32;
        checkpoint[(N+receiver)*8+4]=reference.receiver.external_energy as f32;
        checkpoint[(2*N)*8+4]=reference.tube.external_energy as f32;
        assert!(device.apply_gpu_checkpoint(&checkpoint,0.05,reference.transfer_rate));
        assert_eq!(device.source.packed(),reference.source.packed());
        assert_eq!(device.receiver.packed(),reference.receiver.packed());
        assert_eq!(device.tube.stats(),reference.tube.stats());
        close("GPU checkpoint meter",device.source.external_energy,reference.source.external_energy,1e-5,0.);
        assert_budget(initial_totals,pair_totals(&device),ENERGY_ABS_J,0.);
    }
}
