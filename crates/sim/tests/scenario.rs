use chemlab_sim::sandbox::{Sandbox,VesselKind,Phase,Closure};

#[test]
fn saved_graph_restores_exact_inventory_and_controls_without_replaying() {
    let mut original=Sandbox::default();
    let a=original.add_vessel(VesselKind::Beaker).unwrap();
    let removed=original.add_vessel(VesselKind::Receiver).unwrap();
    let b=original.add_vessel(VesselKind::Flask).unwrap();
    original.remove(removed);
    original.add(a,"Water",Phase::Liquid,3210.123456789012);
    original.add(a,"Acetic acid",Phase::Liquid,0.000000123456789);
    original.add(a,"Sodium chloride",Phase::Solid,17.4321);
    original.add(b,"Oxygen",Phase::Gas,0.1958571);
    original.closure(b,Closure::Sealed);
    let v=original.vessels.get_mut(&a).unwrap();v.heat_target=Some(70.);v.stir=0.37;v.chemistry=false;
    assert!(original.connect(a,2,b,3));original.set_pump(0,-2.5);original.set_valve(0,false);
    original.step(0.5);
    let snapshot=original.scenario_state();
    let restored=Sandbox::from_scenario(snapshot,None).unwrap();
    assert_eq!(restored.time,original.time);
    for (id,v) in &original.vessels {
        let n=&restored.vessels[id];assert_eq!(n.inv.species,v.inv.species);assert_eq!(n.closure,v.closure);
        assert_eq!(n.temperature,v.temperature);assert_eq!(n.thermal.temperatures,v.thermal.temperatures);assert_eq!(n.heat_target,v.heat_target);assert_eq!(n.stir,v.stir);assert_eq!(n.chemistry,v.chemistry);
        assert!((n.salt.total_kg()-v.crystal_mass_g()/1000.).abs()<1e-10);
    }
    let l=&restored.links[0];assert_eq!((l.a,l.port_a,l.b,l.port_b,l.pump_ml_s,l.open),(a,2,b,3,-2.5,false));
    for (s,q) in &restored.boundary {
        let material: f64=restored.vessels.values().map(|v|v.inv.total(s)).sum();assert!((material+q).abs()<1e-10);
    }
    let mut restored=restored;assert_eq!(restored.add_vessel(VesselKind::Tube),Some(b+1));
}
#[test]
fn corrupted_graphs_fail_validation() {
    let mut original=Sandbox::default();let a=original.add_vessel(VesselKind::Beaker).unwrap();let b=original.add_vessel(VesselKind::Flask).unwrap();original.add(a,"Water",Phase::Liquid,100.);
    let clean=original.scenario_state();
    let mut bad=clean.clone();bad.vessels[0].inv.species.get_mut("Water").unwrap()[0]=-1.;assert!(Sandbox::from_scenario(bad,None).is_err());
    let mut bad=clean.clone();bad.vessels[0].inv.species.get_mut("Water").unwrap()[0]=f64::NAN;assert!(Sandbox::from_scenario(bad,None).is_err());
    let mut bad=clean.clone();bad.vessels[1].id=a;assert!(Sandbox::from_scenario(bad,None).is_err());
    // The evaluated dilute-water domain now explicitly permits setpoints
    // above atmospheric boiling, but the supported 200 C ceiling still holds.
    let mut warm=clean.clone();warm.vessels[0].heat_target=Some(120.);assert_eq!(Sandbox::from_scenario(warm,None).unwrap().vessels[&a].heat_target,Some(120.));
    let mut bad=clean.clone();bad.vessels[0].heat_target=Some(201.);assert!(Sandbox::from_scenario(bad,None).is_err());
    let mut bad=clean.clone();bad.vessels[0].inv.species.get_mut("Water").unwrap()[0]=1e6;assert!(Sandbox::from_scenario(bad,None).is_err());
    original.connect(a,0,b,1);let mut bad=original.scenario_state();bad.links.push(bad.links[0].clone());assert!(Sandbox::from_scenario(bad,None).is_err());
    assert!(Sandbox::from_scenario(clean,Some(1234)).is_err());
}
#[test]
fn dry_jet_configuration_keeps_its_bounded_setpoint() {
    let mut original=Sandbox::default();let id=original.add_vessel(VesselKind::Flask).unwrap();
    original.closure(id,Closure::Open);original.add(id,"Nitrogen",Phase::Gas,3.);
    original.vessels.get_mut(&id).unwrap().heat_target=Some(200.);
    let state=original.scenario_state();assert!(Sandbox::from_scenario(state.clone(),None).is_err());
    assert_eq!(Sandbox::from_scenario(state.clone(),Some(id)).unwrap().vessels[&id].heat_target,Some(200.));
    let mut sealed=state.clone();sealed.vessels[0].closure=Closure::Sealed;assert!(Sandbox::from_scenario(sealed,Some(id)).is_err());
    let mut wet=state.clone();wet.vessels[0].inv.species.insert("Water".into(),[1.,0.,0.]);assert!(Sandbox::from_scenario(wet,Some(id)).is_err());
    let b=original.add_vessel(VesselKind::Flask).unwrap();assert!(original.connect(id,1,b,0));assert!(Sandbox::from_scenario(original.scenario_state(),Some(id)).is_err());
}

#[test]
fn dry_down_residual_heat_does_not_grant_an_extended_heater() {
    let mut world=Sandbox::default();let id=world.add_vessel(VesselKind::Flask).unwrap();
    let vessel=world.vessels.get_mut(&id).unwrap();
    vessel.temperature=150.;vessel.thermal.temperatures=[150.;8];vessel.heat_target=Some(95.);
    let saved=world.scenario_state();let restored=Sandbox::from_scenario(saved,None).unwrap();
    assert_eq!(restored.vessels[&id].temperature,150.);
    // Residual temperature is a state variable; it does not authorize 200 C heating.
    let mut invalid=world.scenario_state();invalid.vessels[0].heat_target=Some(200.);
    assert!(Sandbox::from_scenario(invalid,None).is_err());
    // A previously legal high source setting cannot continue heating a dry
    // inert charge after the inventory changes; the effective target is clamped.
    world.vessels.get_mut(&id).unwrap().heat_target=Some(200.);
    world.step(0.5);
    let after=&world.vessels[&id];assert_eq!(after.heat_target,Some(95.));assert!(after.temperature<150.);
    assert!(Sandbox::from_scenario(world.scenario_state(),None).is_ok());
}
