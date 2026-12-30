use chemlab_sim::sandbox::*;
fn near(a:f64,b:f64,t:f64){assert!((a-b).abs()<=t,"{a} != {b}, tolerance {t}");}
fn total(w:&Sandbox,s:&str)->f64{w.vessels.values().map(|v|v.inv.total(s)).sum::<f64>()+w.boundary.get(s).copied().unwrap_or(0.)}
#[test]
fn gas_ports_pressure_and_vacuum_are_conservative(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.closure(a,Closure::Open);w.step(0.1);w.closure(a,Closure::Sealed);w.closure(b,Closure::Vacuum);
 assert!(!w.connect(a,0,b,2));assert!(!w.connect(a,0,a,1));assert!(w.connect(a,0,b,0));assert!(!w.connect(a,0,b,1));
 assert_eq!(w.vessels[&b].gas_pressure(),0.);
 for _ in 0..40{w.step(0.5);}
 near(w.vessels[&a].gas_pressure(),w.vessels[&b].gas_pressure(),0.0001);
 for s in AIR{near(total(&w,s),0.,1e-10);}
 assert!(w.vessels[&b].inv.get("Nitrogen",Phase::Gas)>0.);
}
#[test]
fn transfer_capacity_and_air_contamination(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Tube).unwrap();
 w.add(a,"Water",Phase::Liquid,150.*WATER_MMOL_PER_ML);
 w.closure(a,Closure::Open);w.step(0.1);w.closure(a,Closure::Sealed);w.closure(b,Closure::Vacuum);
 let liquid_before=w.vessels[&a].water_ml()+w.vessels[&b].water_ml();
 assert_eq!(w.transfer_liquid(a,b,200.),0.);
 assert!(w.connect(a,2,b,2));let moved=w.transfer_liquid(a,b,200.);
 assert!(moved>44.9&&moved<=45.01);assert!(w.vessels[&b].volume()<50.);
 near(w.vessels[&a].water_ml()+w.vessels[&b].water_ml(),liquid_before,1e-9);
 assert!(w.vessels[&b].inv.get("Oxygen",Phase::Gas)>0.);
 near(total(&w,"Water"),0.,1e-9);near(total(&w,"Oxygen"),0.,1e-9);
 assert_eq!(w.vessels[&a].closure,Closure::Sealed);
}
#[test]
fn vacuum_transfer_stays_gas_free_and_open_pour_introduces_air(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 for id in [a,b]{w.closure(id,Closure::Vacuum);}
 w.add(a,"Water",Phase::Liquid,40.*WATER_MMOL_PER_ML);assert!(w.connect(a,2,b,2));
 near(w.transfer_liquid(a,b,10.),10.,1e-10);assert_eq!(w.vessels[&b].gas_pressure(),0.);
 near(w.pour_open(a,b,5.),5.,1e-10);assert_eq!(w.vessels[&b].gas_pressure(),0.);w.step(0.1);assert!(w.vessels[&b].gas_pressure()>0.);
 assert_eq!(w.vessels[&b].closure,Closure::Open);
 near(total(&w,"Water"),0.,1e-9);near(total(&w,"Nitrogen"),0.,1e-9);
}
#[test]
fn local_addition_and_pump_conserve_and_spread(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();let b=w.add_vessel(VesselKind::Beaker).unwrap();
 for id in [a,b]{w.closure(id,Closure::Vacuum);w.add(id,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);}
 w.add(a,"Hydrochloric acid",Phase::Liquid,0.02);
 assert!(w.connect(a,2,b,2));
 let moved=w.transfer_liquid(a,b,20.);near(moved,20.,1e-10);
 let before=w.vessels[&b].field.values["Hydrochloric acid"].iter().copied().fold(0.,f32::max);
 w.vessels.get_mut(&b).unwrap().stir=1.;
 for _ in 0..10{w.step(0.1);}
 let v=&w.vessels[&b];let after=v.field.values["Hydrochloric acid"].iter().copied().fold(0.,f32::max);
 assert!(after<before);
 near(v.field.total("Hydrochloric acid"),v.inv.get("Hydrochloric acid",Phase::Liquid),1e-7);
 near(total(&w,"Hydrochloric acid"),0.,1e-10);
 near(total(&w,"Water"),0.,1e-8);
}
#[test]
fn evaluated_salt_solubility_reused_by_any_vessel(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();
 w.closure(a,Closure::Sealed);w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.add(a,"Sodium chloride",Phase::Solid,900.);
 for _ in 0..60{w.step(1.);}
 let v=&w.vessels[&a];let ratio=v.inv.get("Sodium chloride",Phase::Liquid)*0.05844277/v.water_ml();
 near(100.*ratio/(1.+ratio),26.46,0.02);
 near(v.salt.total_kg()*1000.,v.crystal_mass_g(),1e-8);
 near(total(&w,"Sodium chloride"),0.,1e-8);
}
#[test]
fn water_open_pressure_and_air_solubility(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();w.closure(a,Closure::Open);w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 for _ in 0..160{w.step(1.);}
 let v=&w.vessels[&a];near(v.gas_pressure(),101.325,0.015);
 let p_o2_kpa=v.inv.get("Oxygen",Phase::Gas)*8.314462618*298.15/v.headspace();
 let measured=0.0013*1e-5*v.water_ml()*1000.*p_o2_kpa;
 near(v.inv.get("Oxygen",Phase::Liquid),measured,2e-4);
 near(total(&w,"Oxygen"),0.,1e-9);
 near(total(&w,"Water"),0.,1e-8);
}
#[test]
fn pure_water_and_dilute_charge_balance(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();
 w.closure(a,Closure::Vacuum);w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 near(w.vessels[&a].ph.unwrap(),7.,1e-6);
 w.add(a,"Hydrochloric acid",Phase::Liquid,0.01);near(w.vessels[&a].ph.unwrap(),4.,1e-3);
}
#[test]
fn water_bulk_modulus_is_small_and_finite(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();w.closure(a,Closure::Sealed);
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 let before=w.vessels[&a].volume();w.add(a,"Nitrogen",Phase::Gas,20.);
 let after=w.vessels[&a].volume();assert!(after<before && before-after<0.1);
}

#[test]
fn newly_placed_vacuum_network_only_admits_air_when_opened(){
 let mut w=Sandbox::default();
 let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Condenser).unwrap();let c=w.add_vessel(VesselKind::Receiver).unwrap();
 for id in [a,b,c]{assert_eq!(w.vessels[&id].closure,Closure::Vacuum);assert_eq!(w.vessels[&id].gas_pressure(),0.);}
 assert!(w.connect(a,0,b,0));assert!(w.connect(b,1,c,0));w.step(1.);
 for id in [a,b,c]{assert_eq!(w.vessels[&id].gas_pressure(),0.);}
 w.closure(a,Closure::Open);for _ in 0..170{w.step(0.5);}
 for id in [a,b,c]{near(w.vessels[&id].gas_pressure(),101.325,0.1);}
 for s in AIR{near(total(&w,s),0.,1e-9);}
}
#[test]
fn condenser_collects_water_and_passively_drains_through_connected_outlet(){
 let mut w=Sandbox::default();
 let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Condenser).unwrap();let c=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.vessels.get_mut(&a).unwrap().heat_target=Some(80.);
 assert!(w.connect(a,0,b,0));assert!(w.connect(b,3,c,2));assert!(w.set_link_geometry(1,0.2,0.02,true));
 // The spatial thermostat takes longer to warm the upper layers.
 let mut latent=0.;
 for _ in 0..400{w.step(0.5);latent+=w.vessels[&a].boiling_latent_j;}
 // Some heating energy now goes into evaporation instead of all sensible heat.
 assert!(w.vessels[&a].temperature>76.&&w.vessels[&a].temperature<=80., "hot flask: {}",w.vessels[&a].temperature);
 assert!(latent>0.);
 assert!(w.vessels[&b].temperature<16.);
 assert!(w.vessels[&c].water_ml()>0.1);
 near(total(&w,"Water"),0.,1e-7);
}
#[test]
fn numerical_pressure_limit_on_new_material_inputs(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Tube).unwrap();
 let accepted=w.add(a,"Nitrogen",Phase::Gas,20000.);
 assert!(accepted<20000.);near(w.vessels[&a].gas_pressure(),MAX_INPUT_PRESSURE_KPA,0.001);
 assert_eq!(w.add(a,"Water",Phase::Liquid,10000.),0.);
}

#[test]
fn opening_and_dissolving_are_distinct_finite_conservative_processes(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.vessels.get_mut(&a).unwrap().motion=Default::default();
 w.closure(a,Closure::Open);w.step(0.1);
 let v=&w.vessels[&a];assert!(v.gas_pressure()>0.&&v.gas_pressure()<10.);
 assert_eq!(v.inv.get("Oxygen",Phase::Liquid),0.);
 w.step(0.1);let v=&w.vessels[&a];
 assert!(v.inv.get("Oxygen",Phase::Liquid)>0.&&v.inv.get("Oxygen",Phase::Liquid)<0.001);
 let f=&v.field.values["Oxygen"];assert!(f[v.field.source]>f.iter().sum::<f32>()*0.9);
 for _ in 0..160{w.step(1.);}
 near(w.vessels[&a].gas_pressure(),101.325,0.015);
 near(total(&w,"Oxygen"),0.,1e-9);
}
#[test]
fn prepared_indicator_solution_uniform_but_later_dose_local(){
 let mut w=Sandbox::default();let id=w.add_vessel(VesselKind::Beaker).unwrap();
 w.add(id,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.add(id,"Bromothymol blue",Phase::Liquid,0.001);
 w.add(id,"Sodium hydroxide",Phase::Liquid,0.002);
 let v=w.vessels.get_mut(&id).unwrap();v.field.initialize_uniform(&v.inv);
 let vals=&v.field.values["Sodium hydroxide"];
 let expected=0.002/v.field.mask.iter().filter(|&&m|m!=0).count() as f64;
 for(i,&q)in vals.iter().enumerate(){near(q as f64,if v.field.mask[i]!=0{expected}else{0.},1e-10);}
 assert!(v.ph.unwrap()>7.5);
 w.add(id,"Acetic acid",Phase::Liquid,0.08);let v=&w.vessels[&id];
 assert!(v.ph.unwrap()<6.);
 assert!(v.field.values["Acetic acid"][v.field.source]>0.079);
}

#[test]
fn signed_link_flow_matches_accepted_material_direction(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Nitrogen",Phase::Gas,1.);assert!(w.connect(a,0,b,0));
 w.step(0.1);let rate=w.links[0].last_gas_mmol_s;assert!(rate>0.);
 near(w.vessels[&b].inv.get("Nitrogen",Phase::Gas),rate*0.1,1e-10);
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);assert!(w.connect(a,2,b,2));assert!(w.set_pump(1,10.));
 w.step(0.1);near(w.links[1].last_liquid_ml_s,10.,1e-10);
 assert!(w.set_pump(1,-10.));w.step(0.1);assert!(w.links[1].last_liquid_ml_s<0.);
 near(total(&w,"Nitrogen"),0.,1e-9);near(total(&w,"Water"),0.,1e-8);
}
#[test]
fn condensing_reports_actual_water_vapor_loss(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Condenser).unwrap();
 w.add(a,"Water",Phase::Gas,1.);let before=w.vessels[&a].inv.get("Water",Phase::Gas);
 w.step(0.1);let v=&w.vessels[&a];
 assert!(v.condensing_mmol_s>0.);
 near(v.condensing_mmol_s*0.1,before-v.inv.get("Water",Phase::Gas),1e-10);
 near(total(&w,"Water"),0.,1e-9);
}

#[test]
fn closing_gas_valve_blocks_flow_without_disconnect_and_reopening_resumes(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Nitrogen",Phase::Gas,1.);assert!(w.connect(a,0,b,0));assert!(w.links[0].open);
 assert!(w.set_valve(0,false));assert!(!w.connect(a,0,b,1));assert_eq!(w.links.len(),1);
 for _ in 0..10{w.step(0.2);}
 assert_eq!(w.vessels[&b].inv.get("Nitrogen",Phase::Gas),0.);assert_eq!(w.links[0].last_gas_mmol_s,0.);
 assert!(w.set_valve(0,true));w.step(0.1);
 assert!(w.links[0].last_gas_mmol_s>0.);assert!(w.vessels[&b].inv.get("Nitrogen",Phase::Gas)>0.);
 near(total(&w,"Nitrogen"),0.,1e-10);
}
#[test]
fn closing_liquid_valve_blocks_pump_and_manual_sealed_transfer(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);assert!(w.connect(a,2,b,2));assert!(w.set_pump(0,10.));
 assert!(w.set_valve(0,false));assert_eq!(w.transfer_limit(a,b,true),0.);assert_eq!(w.transfer_liquid(a,b,5.),0.);
 for _ in 0..10{w.step(0.2);}
 assert_eq!(w.vessels[&b].inv.total("Water"),0.);assert_eq!(w.links[0].last_liquid_ml_s,0.);
 assert!(w.set_valve(0,true));w.step(0.1);assert!(w.links[0].last_liquid_ml_s>0.);assert!(w.vessels[&b].inv.total("Water")>0.);
 let held=w.vessels[&b].inv.total("Water");assert!(w.set_valve(0,false));assert_eq!(w.links[0].last_liquid_ml_s,0.);
 w.step(0.5);near(w.vessels[&b].inv.total("Water"),held,1e-9);near(total(&w,"Water"),0.,1e-8);
}
#[test]
fn condenser_drains_only_through_open_valve(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Condenser).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Water",Phase::Liquid,2.*WATER_MMOL_PER_ML);assert!(w.connect(a,3,b,2));assert!(w.set_link_geometry(0,0.2,0.02,true));
 assert!(w.set_valve(0,false));w.step(0.5);assert_eq!(w.vessels[&b].inv.total("Water"),0.);
 assert!(w.set_valve(0,true));w.step(0.5);assert!(w.links[0].last_liquid_ml_s>0.);assert!(w.vessels[&b].inv.total("Water")>0.);
 near(total(&w,"Water"),0.,1e-8);
}

#[test]
fn connector_species_flux_is_actual_signed_exchange_and_closed_zero(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Nitrogen",Phase::Gas,1.);w.add(b,"Oxygen",Phase::Gas,0.5);assert!(w.connect(a,0,b,0));
 let before=w.vessels[&b].inv.clone();w.step(0.1);
 let rates=w.links[0].last_species.clone();let measured=w.vessels[&b].inv.delta_rates(&before,0.1);
 assert_eq!(rates,measured);assert!(rates["Nitrogen"][2]>0.);assert!(rates["Oxygen"][2]<0.);
 assert!(w.set_valve(0,false));assert!(w.links[0].last_species.is_empty());w.step(0.2);assert!(w.links[0].last_species.is_empty());
 near(total(&w,"Nitrogen"),0.,1e-9);near(total(&w,"Oxygen"),0.,1e-9);
}
#[test]
fn vent_nearfield_only_tracks_emissions_without_double_counting_main_ledger(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();
 w.add(a,"Carbon dioxide",Phase::Gas,5.);w.closure(a,Closure::Open);w.step(0.2);
 let v=&w.vessels[&a];assert!(v.ambient_species["Carbon dioxide"]<0.);assert!(v.ambient_species["Nitrogen"]>0.);
 assert!(v.nearfield.total("Carbon dioxide")>0.);assert_eq!(v.nearfield.total("Nitrogen"),0.);
 near(v.nearfield.emitted["Carbon dioxide"],-v.ambient_species["Carbon dioxide"]*0.2,1e-12);
 near(total(&w,"Carbon dioxide"),0.,1e-9);
 let emitted=v.nearfield.emitted["Carbon dioxide"];w.closure(a,Closure::Sealed);
 for _ in 0..50{w.step(0.2);}
 let f=&w.vessels[&a].nearfield;near(f.total("Carbon dioxide")+f.escaped["Carbon dioxide"],emitted,1e-9);
 near(total(&w,"Carbon dioxide"),0.,1e-9);
}

#[test]
fn gravity_drain_retains_water_until_a_downhill_route_exists(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Condenser).unwrap();let b=w.add_vessel(VesselKind::Receiver).unwrap();
 w.add(a,"Water",Phase::Liquid,2.*WATER_MMOL_PER_ML);assert!(w.connect(b,2,a,3));
 w.step(0.5); assert_eq!(w.vessels[&b].inv.total("Water"),0.);
 assert!(w.set_link_geometry(0,0.2,0.02,true));w.step(0.5);assert_eq!(w.vessels[&b].inv.total("Water"),0.);
 assert!(w.set_link_geometry(0,0.2,-0.02,false));w.step(0.5);assert_eq!(w.vessels[&b].inv.total("Water"),0.);
 assert!(w.set_link_geometry(0,0.2,-0.02,true));w.step(0.1);assert!(w.links[0].last_liquid_ml_s<0.);assert!(w.vessels[&b].inv.total("Water")>0.);
 assert!(w.set_valve(0,false));let held=w.vessels[&b].inv.total("Water");w.step(0.5);near(w.vessels[&b].inv.total("Water"),held,1e-8);near(total(&w,"Water"),0.,1e-8);
}

#[test]
fn connected_classroom_graph_uses_actual_condensate_and_gas() {
 let mut w=Sandbox::default();
 let a=w.add_vessel(VesselKind::Flask).unwrap();
 let b=w.add_vessel(VesselKind::Condenser).unwrap();
 let c=w.add_vessel(VesselKind::Receiver).unwrap();
 let d=w.add_vessel(VesselKind::Beaker).unwrap();
 w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.add(a,"Sodium chloride",Phase::Solid,20.);
 w.add(c,"Calcium carbonate",Phase::Solid,0.12);
 w.add(c,"Citric acid",Phase::Solid,0.08);
 w.add(d,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 w.add(d,"Bromothymol blue",Phase::Liquid,0.001);
 w.add(d,"Sodium hydroxide",Phase::Liquid,0.0002);
 w.closure(c,Closure::Open);w.closure(d,Closure::Open);
 w.vessels.get_mut(&a).unwrap().heat_target=Some(80.);
 assert!(w.connect(a,1,b,0));assert!(w.connect(b,3,c,2));
 assert!(w.connect(c,1,d,0));assert!(w.set_link_geometry(1,0.2,0.02,true));
 let mut drain=false;let mut gas=false;let mut condensed=false;let mut min_ph=14_f64;
 for _ in 0..800 {
   w.step(0.25);
   drain|=w.links[1].last_liquid_ml_s>0.;
   gas|=w.links[2].last_species.get("Carbon dioxide").is_some_and(|p|p[2]>0.);
   condensed|=w.vessels[&b].condensing_mmol_s>0.;
   min_ph=min_ph.min(w.vessels[&d].ph.unwrap());
 }
 assert!(drain&&condensed&&gas,"drain={drain} condensate={condensed} gas={gas}");
 let extent=w.vessels[&c].inv.total("Calcium citrate (formal ledger)");
 assert!(extent>0.,"no wet-contact product");
 assert!(w.vessels[&c].water_ml()>0.);
 near(total(&w,"Calcium carbonate"),-3.*extent,1e-8);
 near(total(&w,"Citric acid"),-2.*extent,1e-8);
 near(total(&w,"Carbon dioxide"),3.*extent,1e-8);
 near(total(&w,"Water"),3.*extent,1e-7);
 assert!(w.vessels[&d].inv.get("Carbon dioxide",Phase::Liquid)>0.);
 assert!(min_ph<7.,"minimum pH {min_ph}");
 assert!(w.vessels[&c].gas_pressure()<105.&&w.vessels[&d].gas_pressure()<105.);
}

#[test]
fn hot_virtual_water_after_opening_keeps_mass_and_debits_superheat(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();
 w.closure(a,Closure::Sealed);w.add(a,"Water",Phase::Liquid,1000.);
 let (head,temp)={let v=w.vessels.get_mut(&a).unwrap();v.temperature=105.;v.thermal.temperatures=[105.;8];(v.headspace(),v.temperature)};
 let n=Vessel::water_vapor_pressure(temp)*head/(8.314462618*(temp+273.15));
 w.add(a,"Water",Phase::Gas,n);
 w.closure(a,Closure::Open);assert!(w.vessels[&a].boiling_visual()>0.7);
 let mut latent=0.;
 for _ in 0..50{w.step(0.1);latent+=w.vessels[&a].boiling_latent_j;}
 let v=&w.vessels[&a];assert!(latent>0.);assert!(v.temperature<temp);
 assert!(v.inv.get("Water",Phase::Liquid)>0.);
 near(total(&w,"Water"),0.,1e-8);
}

#[test]
fn acetate_contact_diffusion_and_stirring() {
 let mut w=Sandbox::default();
 let a=w.add_vessel(VesselKind::Flask).unwrap();
 let b=w.add_vessel(VesselKind::Flask).unwrap();
 for id in [a,b]{
  w.add(id,"Water",Phase::Liquid,120.*WATER_MMOL_PER_ML);
  w.add(id,"Acetic acid",Phase::Liquid,0.06_f64);
  w.add(id,"Bromothymol blue",Phase::Liquid,0.001_f64);
  let v=w.vessels.get_mut(&id).unwrap();v.field.initialize_uniform(&v.inv);
  w.add(id,"Sodium hydroxide",Phase::Liquid,0.065_f64);
 }
 w.vessels.get_mut(&b).unwrap().stir=0.85_f64;
 let base=w.vessels[&a].acetate_contact().unwrap();
 for _ in 0..80{w.step(0.1_f64);}
 let still=w.vessels[&a].acetate_contact().unwrap();
 let stirred=w.vessels[&b].acetate_contact().unwrap();
 eprintln!("initial={base:?} still={still:?} stirred={stirred:?}");
 assert!(still.1>base.1);
 assert!(stirred.1>still.1);
 assert!(stirred.0>still.0);
 for id in [a,b]{
   let v=&w.vessels[&id];
   assert!((v.field.total("Acetic acid")-v.inv.get("Acetic acid",Phase::Liquid)).abs()<1e-6);
   assert!((v.field.total("Sodium hydroxide")-v.inv.get("Sodium hydroxide",Phase::Liquid)).abs()<1e-6);
 }
}


// The Godot adapter integrates the actual vessel profile at its port seat and
// supplies these fractions. The kernel alone decides the contact phase.
fn passive_side_pair(w:&mut Sandbox,fa:f64,fb:f64)->(u32,u32){
 let a=w.add_vessel(VesselKind::Beaker).unwrap();let b=w.add_vessel(VesselKind::Beaker).unwrap();
 assert!(w.connect(a,3,b,2));assert!(w.set_link_port_geometry(0,fa,8.,fb,8.));assert!(w.set_link_geometry(0,0.12,0.,true));(a,b)
}
#[test]
fn ordinary_dry_side_ports_diffuse_at_equal_pressure_without_bulk_flow(){
 let mut w=Sandbox::default();let (a,b)=passive_side_pair(&mut w,0.3,0.3);
 w.add(a,"Nitrogen",Phase::Gas,10.);w.add(b,"Oxygen",Phase::Gas,10.);
 assert!(w.set_valve(0,false));w.step(0.1);assert!(w.links[0].last_species.is_empty());
 assert!(w.set_valve(0,true));w.step(0.1);
 let l=&w.links[0];assert!(l.transport_gas());near(l.last_gas_mmol_s,0.,1e-10);near(l.last_liquid_ml_s,0.,1e-10);
 assert!(l.last_species["Nitrogen"][2]>0.);assert!(l.last_species["Oxygen"][2]<0.);
 near(total(&w,"Nitrogen"),0.,1e-10);near(total(&w,"Oxygen"),0.,1e-10);
}
#[test]
fn dry_side_ports_equalize_pressure_and_valve_holds_inventory(){
 let mut w=Sandbox::default();let (a,b)=passive_side_pair(&mut w,0.3,0.3);
 w.add(a,"Nitrogen",Phase::Gas,20.);w.add(b,"Nitrogen",Phase::Gas,5.);
 w.step(0.1);assert!(w.links[0].last_gas_mmol_s>0.);assert!(w.vessels[&b].inv.get("Nitrogen",Phase::Gas)>5.);
 assert!(w.set_valve(0,false));let n=w.vessels[&b].inv.get("Nitrogen",Phase::Gas);w.step(2.);
 near(w.vessels[&b].inv.get("Nitrogen",Phase::Gas),n,1e-10);assert!(w.links[0].last_species.is_empty());
 assert!(w.set_valve(0,true));for _ in 0..30{w.step(0.5);}
 near(w.vessels[&a].gas_pressure(),w.vessels[&b].gas_pressure(),1e-5);near(total(&w,"Nitrogen"),0.,1e-10);
}
#[test]
fn ordinary_submerged_side_drives_liquid_without_sweeping_headspace_gas(){
 let mut w=Sandbox::default();let (a,b)=passive_side_pair(&mut w,0.32,0.32);
 w.add(a,"Water",Phase::Liquid,120.*WATER_MMOL_PER_ML);w.add(a,"Nitrogen",Phase::Gas,20.);w.add(b,"Nitrogen",Phase::Gas,3.);
 assert!(w.set_valve(0,false));w.step(0.1);assert!(w.links[0].last_species.is_empty());assert_eq!(w.vessels[&b].inv.total("Water"),0.);
 assert!(w.set_valve(0,true));w.step(0.1);let l=&w.links[0];assert!(!l.transport_gas());assert!(l.last_liquid_ml_s>0.);
 assert!(l.last_species["Water"][0]>0.);near(l.last_species["Water"][2],0.,1e-10);near(l.last_species.get("Nitrogen").map_or(0.,|p|p[2]),0.,1e-10); // dissolved nitrogen may legitimately travel with liquid
 let mut saw_gas=false;let mut received=0.;for _ in 0..100{w.step(0.2);let l=&w.links[0];if l.transport_gas(){saw_gas=true;break;}received+=l.last_liquid_ml_s*0.2;}
 assert!(saw_gas,"source port should emerge and open a gas path");assert!(received<=8.01);near(total(&w,"Water"),0.,1e-8);near(total(&w,"Nitrogen"),0.,1e-8);
 w.step(0.1);assert!(w.links[0].last_gas_mmol_s>0.);assert_eq!(w.links[0].last_liquid_ml_s,0.);
}
#[test]
fn wetted_side_ports_can_flow_under_gravity_at_equal_headspace_pressure(){
 let mut w=Sandbox::default();let (a,b)=passive_side_pair(&mut w,0.2,0.2);
 w.add(a,"Water",Phase::Liquid,150.*WATER_MMOL_PER_ML);w.add(b,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
 // Both heads begin vacuum at the same pressure. Their water levels differ.
 w.step(0.1);assert!(w.links[0].last_liquid_ml_s>0.);assert!(!w.links[0].transport_gas());
 near(total(&w,"Water"),0.,1e-8);
}
