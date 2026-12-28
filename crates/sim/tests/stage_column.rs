use chemlab_sim::sandbox::*;
#[test]
fn column_graph_preserves_inventory_and_returns_only_actual_liquid(){
 let mut world=Sandbox::default();
 let source=world.add_vessel(VesselKind::Flask).unwrap();
 let column=world.add_vessel(VesselKind::Column).unwrap();
 let receiver=world.add_vessel(VesselKind::Receiver).unwrap();
 let initial=world.add(source,"Water",Phase::Liquid,2500.);
 world.add(source,"Sodium chloride",Phase::Liquid,20.);
 world.vessels.get_mut(&source).unwrap().heat_target=Some(75.);
 assert!(world.connect(source,1,column,0));
 assert!(world.connect(column,1,receiver,0));
 assert!(world.connect(column,3,source,2));
 assert!(world.set_link_geometry(2,0.2,0.02,true));
 let mut reflux=0.;let mut saw_gradient=false;
 for _ in 0..2000{world.step(0.1);reflux+=world.links[2].last_liquid_ml_s*0.1;let t=world.vessels[&column].thermal.temperatures;saw_gradient|=t[0]>t[7]+0.1;}
 assert!(saw_gradient,"no stage gradient");assert!(reflux>0.,"no genuine return");
 assert!(world.vessels[&receiver].inv.total("Water")>0.);
 assert_eq!(world.vessels[&column].inv.total("Sodium chloride"),0.);
 let total=world.vessels.values().map(|v|v.inv.total("Water")).sum::<f64>();
 assert!((total-initial).abs()<1e-6,"water changed by {}",total-initial);
 assert!(world.set_valve(0,false));assert!(world.set_valve(1,false));assert!(world.set_valve(2,false));
 for _ in 0..300{world.step(0.1);}
 assert_eq!(world.links[2].last_liquid_ml_s,0.);
 assert!(world.vessels[&column].thermal.temperatures.iter().all(|t|(*t-15.).abs()<0.1));
 assert!(Sandbox::from_scenario(world.scenario_state(),None).is_ok());
}
