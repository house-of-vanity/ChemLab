use chemlab_sim::crystallization::{nacl_solubility_kg_per_kg_water, CrystallizationModel};
fn close(a: f64, b: f64, tol: f64) {
    assert!(
        (a - b).abs() <= tol,
        "actual={a}, reference={b}, tolerance={tol}"
    );
}
fn wt_percent(t: f64) -> f64 {
    let r = nacl_solubility_kg_per_kg_water(t).unwrap();
    100. * r / (1. + r)
}
#[test]
fn observed_usgs_1978_solubility() {
    // Potter & Clynne, Table 1, observed data (not computed fit values).
    // Allow 0.25 percentage points across the inter-study dispersion of the evaluated dataset.
    for (t, observed) in [
        (17.62, 26.18),
        (28.77, 26.40),
        (39.90, 26.59),
        (59.78, 27.01),
        (80.87, 27.49),
    ] {
        close(wt_percent(t), observed, 0.25);
    }
}
#[test]
fn observed_girich_1979_and_iupac_curves() {
    // Girich et al., reported in IUPAC SDS 47 p. 202-203; and evaluation table 2.
    close(wt_percent(25.), 26.23, 0.25);
    close(wt_percent(50.), 26.99, 0.21);
    close(wt_percent(25.), 26.46, 0.02);
    close(wt_percent(40.), 26.67, 0.02);
}
#[test]
fn saturated_inventory_matches_measured_mass_percent() {
    let mut w = CrystallizationModel::new(0.1, 0.08, 39.90).unwrap();
    w.advance(1000.);
    close(w.dissolved_mass_fraction() * 100., 26.59, 0.25);
    assert!(w.solid_kg() > 0.);
    close(w.saturation_ratio(), 1., 1e-13);
    close(w.dissolved_kg() + w.solid_kg(), 0.08, 1e-14);
    close(w.water_kg(), 0.1, 1e-14);
}
#[test]
fn heating_and_cooling_reverse_partition_without_mass_loss() {
    let mut w = CrystallizationModel::new(0.1, 0.045, 10.).unwrap();
    w.advance(1000.);
    let cold = w.dissolved_kg();
    assert!(w.set_temperature(90.));
    w.advance(1000.);
    let hot = w.dissolved_kg();
    assert!(hot > cold);
    assert!(w.set_temperature(10.));
    w.advance(1000.);
    close(w.dissolved_kg(), cold, 1e-14);
    close(w.total_salt_kg(), 0.045, 1e-14);
    close(w.water_kg(), 0.1, 1e-14);
}
#[test]
fn finite_inventory_and_exact_time_steps() {
    let mut long = CrystallizationModel::new(0.1, 0.005, 25.).unwrap();
    let mut split = long.clone();
    long.advance(20.);
    for _ in 0..200 {
        split.advance(0.1);
    }
    close(long.dissolved_kg(), split.dissolved_kg(), 1e-14);
    long.advance(1e100);
    close(long.solid_kg(), 0., 1e-14);
    assert!(long.saturation_ratio() < 1.);
    let mut dry = CrystallizationModel::new(0., 0.1, 25.).unwrap();
    dry.advance(1e100);
    assert_eq!(dry.dissolved_kg(), 0.);
    close(dry.add_water_kg(0.1), 0.1, 1e-14);
    dry.advance(100.);
    assert!(dry.dissolved_kg() > 0.);
}
#[test]
fn invalid_commands_rejected_capacity_and_conservation() {
    assert!(CrystallizationModel::new(0., 0., 0.).is_none());
    assert!(nacl_solubility_kg_per_kg_water(f64::NAN).is_none());
    assert!(nacl_solubility_kg_per_kg_water(96.).is_none());
    let mut w = CrystallizationModel::default();
    let old = w.stats();
    assert_eq!(w.add_salt_kg(f64::NAN), 0.);
    assert_eq!(w.add_water_kg(-1.), 0.);
    assert!(!w.set_temperature(f64::INFINITY));
    w.advance(-1.);
    assert_eq!(w.stats(), old);
    let accepted = w.add_salt_kg(10.);
    close(accepted + 0.038 + 0.1, 0.5, 1e-14);
    assert_eq!(w.add_water_kg(5.), 0.);
    w.advance(100.);
    close(w.total_salt_kg(), accepted + 0.038, 1e-14);
    close(w.dissolved_kg() + w.solid_kg(), w.total_salt_kg(), 1e-14);
}

#[test]
fn gpu_checkpoint_is_conservative_and_transactional(){
    use chemlab_sim::crystallization::CrystallizationModel;
let mut model=CrystallizationModel::default();let original=model.stats();
    let mut invalid=model.gpu_state();invalid[3]=invalid[2]+1.;
    assert!(!model.accept_gpu_state(&invalid));assert_eq!(model.stats(),original);
    let mut expected=model.clone();expected.advance(120.);
    assert!(model.accept_gpu_state(&expected.gpu_state()));
    assert!((model.dissolved_kg()-expected.dissolved_kg()).abs()<1e-8);
    assert_eq!(model.total_salt_kg(),expected.total_salt_kg());
}

#[test]
fn population_preserves_mass_and_grows_existing_sites() {
    let mut w=CrystallizationModel::new(0.1,0.045,95.).unwrap();
    w.advance(100.);
    let hot=*w.population().masses();
    close(w.population().total_kg(),w.solid_kg(),1e-12);
    w.set_temperature(30.);
    w.advance(10.);
    let cold=*w.population().masses();
    assert!(hot.iter().zip(cold).all(|(&a,b)|a==0. || b>=a));
    assert!(hot.iter().zip(cold).any(|(&a,b)|a>0. && b>a));
    close(w.population().total_kg(),w.solid_kg(),1e-12);
    w.set_temperature(95.);
    w.advance(100.);
    close(w.population().total_kg(),w.solid_kg(),1e-12);
    assert!(w.population().masses().iter().zip(cold).all(|(&a,b)|a<=b+1e-12));
}
#[test]
fn population_nucleates_after_full_dissolution_and_reuses_material_properties() {
    use chemlab_sim::crystallization::{CrystalPopulation,NACL_CRYSTAL,CrystalHabit};
    let mut w=CrystallizationModel::new(0.1,0.038,95.).unwrap();
    w.advance(1000.);
    assert_eq!(w.population().count(),0);
    w.set_temperature(5.);
    w.advance(1.);
    assert!(w.population().count()>0);
    close(w.population().total_kg(),w.solid_kg(),1e-12);
    let mut material=NACL_CRYSTAL;
    material.habit=CrystalHabit::Platy;material.aspect=[1.,0.2,1.];
    let mut p=CrystalPopulation::new(material);
    p.add_solid(0.003);
    let size=p.dimension_m(0.001);
    close(size[1]/size[0],0.2,1e-12);
    close(size.iter().product::<f64>()*material.volume_factor*material.density_kg_m3,0.001,1e-12);
    p.sync(0.004,1.01);assert_eq!(p.count(),2);
    close(p.total_kg(),0.004,1e-12);
    p.sync(0.,0.9);assert_eq!(p.count(),0);
}
#[test]
fn cpu_and_gpu_checkpoints_keep_population_mass_and_ids() {
    let mut cpu=CrystallizationModel::new(0.1,0.045,25.).unwrap();
    let mut gpu=cpu.clone();
    cpu.advance(100.);
    assert!(gpu.accept_gpu_state(&cpu.gpu_state()));
    cpu.set_temperature(5.);gpu.set_temperature(5.);
    cpu.advance(10.);
    assert!(gpu.accept_gpu_state(&cpu.gpu_state()));
    close(gpu.population().total_kg(),gpu.solid_kg(),1e-12);
    for (&a,&b) in cpu.population().masses().iter().zip(gpu.population().masses()) {
        close(a,b,1e-8);
    }
}
