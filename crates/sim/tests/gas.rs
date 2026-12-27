//! Public contract/physical invariants for the fixed virtual gas tracer. The
//! analytic face, mask, and uniform-state checks live with the private solver.
mod common;
use chemlab_sim::gas::{AMMONIA, GAS_CELL_EDGE_M, GAS_CELL_VOLUME_M3, GasDiffusionWorld};
use chemlab_sim::{N, NX, NY, NZ, ix};
use common::close;
#[test]
fn measured_diffusion_coefficient_and_reference_units_are_explicit() {
    close("D [m^2/s]", AMMONIA.diffusivity_m2_s, 0.228e-4, 1e-14, 0.);
    close(
        "D uncertainty [m^2/s]",
        AMMONIA.diffusivity_uncertainty_m2_s,
        0.012e-4,
        1e-14,
        0.,
    );
    close(
        "molar mass [g/mol]",
        AMMONIA.molar_mass_g_mol,
        17.0305,
        1e-8,
        0.,
    );
    close(
        "T reference [C]",
        AMMONIA.reference_temperature_c,
        25.,
        1e-9,
        0.,
    );
    close(
        "P reference [Pa]",
        AMMONIA.reference_pressure_pa,
        101325.,
        1e-9,
        0.,
    );
    close("dx [m]", GAS_CELL_EDGE_M, 0.005, 1e-12, 0.);
    close("cell volume [m3]", GAS_CELL_VOLUME_M3, 1.25e-7, 1e-15, 0.);
}
#[test]
fn public_trace_probe_reports_local_composition_not_global_average() {
    let w = GasDiffusionWorld::new();
    let f = w.fields();
    assert_eq!(f.len(), 4 * N);
    let i = ix(11, 3, 11);
    let p = w.probe(11, 3, 11).unwrap();
    assert_eq!(p, [5., 25.]);
    assert_eq!(&f[4 * i..4 * i + 4], &[1., 5., 0., 25.]);
    assert_eq!(w.probe(0, NY - 1, 0).unwrap(), [0., 25.]);
    assert!(w.probe(NX, 0, 0).is_none());
    assert!(w.probe(0, NY, 0).is_none());
    assert!(w.probe(0, 0, NZ).is_none());
    let stats = w.stats();
    assert!(stats[0] > 0. && stats[0] < stats[1]);
    assert_eq!(stats[1], 5.);
    assert_eq!(stats[2], 0.);
    let expected = 101325. * 1.25e-7 / (8.314462618 * 298.15) * 5e-6 * 108.;
    close(
        "ideal reference trace [mol]",
        w.total_moles(),
        expected,
        1e-20,
        1e-10,
    );
    close(
        "readback total mol",
        stats[3] as f64,
        w.total_moles(),
        1e-17,
        1e-7,
    );
}
#[test]
fn trace_diffuses_up_down_and_sideways_with_mirror_symmetry() {
    let mut w = GasDiffusionWorld::new();
    w.step(0.05);
    for (x, y, z) in [
        (11, 1, 11),
        (11, 5, 11),
        (8, 3, 11),
        (15, 3, 11),
        (11, 3, 8),
        (11, 3, 15),
    ] {
        assert!(
            w.probe(x, y, z).unwrap()[0] > 0.,
            "no outward flux at ({x},{y},{z})"
        );
    }
    assert_eq!(
        w.probe(11, 0, 11).unwrap()[0],
        0.,
        "one stencil step cannot jump two cells"
    );
    for _ in 0..99 {
        w.step(0.05);
    }
    for z in 0..NZ {
        for y in 0..NY {
            for x in 0..NX {
                let c = w.concentration_ppm(ix(x, y, z)).unwrap();
                close(
                    "x mirror ppm",
                    c,
                    w.concentration_ppm(ix(NX - 1 - x, y, z)).unwrap(),
                    1e-10,
                    1e-10,
                );
                close(
                    "z mirror ppm",
                    c,
                    w.concentration_ppm(ix(x, y, NZ - 1 - z)).unwrap(),
                    1e-10,
                    1e-10,
                );
            }
        }
    }
}
#[test]
fn long_sealed_diffusion_conserves_trace_and_maximum_principle() {
    let mut w = GasDiffusionWorld::new();
    let t = w.total_moles();
    let initial_peak = w.stats()[1];
    let time = std::time::Instant::now();
    let mut peak = initial_peak;
    for _ in 0..1000 {
        w.step(0.05);
        let new_peak = w.stats()[1];
        assert!(new_peak <= peak + 1e-7);
        peak = new_peak;
    }
    assert!(peak < initial_peak);
    close(
        "sealed tracer conservation [mol]",
        w.total_moles(),
        t,
        1e-20,
        1e-10,
    );
    assert!(w.moles().iter().all(|&q| q >= 0. && q.is_finite()));
    close("elapsed seconds", w.elapsed_s, 50., 1e-9, 0.);
    println!(
        "50 simulated s of fixed sealed diffusion took {:?}",
        time.elapsed()
    );
}
#[test]
fn reset_and_same_input_replay_are_deterministic_without_source_controls() {
    let mut a = GasDiffusionWorld::new();
    let initial = a.fields();
    let stats = a.stats();
    let mut b = a.clone();
    for _ in 0..20 {
        a.step(0.05);
        b.step(0.05);
    }
    assert_eq!(a.fields(), b.fields());
    assert_eq!(a.stats(), b.stats());
    let fields = a.fields();
    a.step(0.);
    a.step(-0.1);
    a.step(f64::NAN);
    assert_eq!(a.fields(), fields);
    a.reset();
    assert_eq!(a.fields(), initial);
    assert_eq!(a.stats(), stats);
}

#[test]
fn external_scalar_backend_rejects_bad_mass_and_is_transactional() {
    let mut w=GasDiffusionWorld::new();
    let snapshot=w.scalar_ppm();
    let mass=w.total_moles();
    let mut wrong=snapshot.clone();
    wrong.fill(0.);
    assert!(!w.apply_scalar_ppm(&wrong,0.05));
    wrong=snapshot.clone();wrong[0]=f32::NAN;
    assert!(!w.apply_scalar_ppm(&wrong,0.05));
    assert_eq!(snapshot,w.scalar_ppm());
    assert_eq!(w.elapsed_s,0.);
    assert!(w.apply_scalar_ppm(&snapshot,0.05));
    assert!((w.total_moles()-mass).abs()<1e-20);
    assert_eq!(w.elapsed_s,0.05);
}

#[test]
fn resident_checkpoint_preserves_many_ticks_and_rejects_peak_creation() {
    let mut device_checkpoint=GasDiffusionWorld::new();
    let mut cpu=GasDiffusionWorld::new();
    let initial_mass=cpu.total_moles();
    for _ in 0..200 {cpu.step(0.05);}
    let snapshot=cpu.scalar_ppm();
    // Readback can contain many completed GPU batches, not just one
    // CPU integration call (which intentionally caps a single call at 1 s).
    assert!(device_checkpoint.apply_scalar_ppm(&snapshot,10.));
    close("resident time",device_checkpoint.elapsed_s,10.,1e-10,0.);
    close("resident mass",device_checkpoint.total_moles(),initial_mass,1e-20,1e-10);
    for (a,b) in device_checkpoint.scalar_ppm().iter().zip(&snapshot) {
        close("resident concentration",*a as f64,*b as f64,1e-7,1e-6);
    }
    let before=device_checkpoint.fields();
    let mut bad=vec![0.;N];
    bad[0]=snapshot.iter().sum::<f32>();
    assert!(!device_checkpoint.apply_scalar_ppm(&bad,0.05));
    assert!(!device_checkpoint.apply_scalar_ppm(&snapshot,10.1));
    assert!(!device_checkpoint.apply_scalar_ppm(&snapshot,f64::NAN));
    assert_eq!(device_checkpoint.fields(),before);
    assert_eq!(device_checkpoint.elapsed_s,10.);
    // Resume the same CPU solution from a validated GPU checkpoint.
    cpu.step(0.05);device_checkpoint.step(0.05);
    for (a,b) in device_checkpoint.scalar_ppm().iter().zip(cpu.scalar_ppm()) {
        close("resumed concentration",*a as f64,b as f64,1e-7,1e-6);
    }
}
