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

#[test]
fn binary_column_selectively_returns_pg_and_delivers_water_rich_top(){
 let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Flask).unwrap();let c=w.add_vessel(VesselKind::Column).unwrap();let d=w.add_vessel(VesselKind::Condenser).unwrap();let r=w.add_vessel(VesselKind::Receiver).unwrap();
 let names=["Water","Propylene glycol"];let initial=[w.add(a,names[0],Phase::Liquid,3200.),w.add(a,names[1],Phase::Liquid,900.)];
 w.vessels.get_mut(&a).unwrap().heat_target=Some(80.);w.vessels.get_mut(&c).unwrap().heat_target=Some(40.);
 assert!(w.connect(a,1,c,0));assert!(w.connect(c,1,d,0));assert!(w.connect(d,3,r,2));assert!(w.connect(c,3,a,2));
 w.set_link_geometry(2,0.2,0.02,true);w.set_link_geometry(3,0.2,0.02,true);
 let mut inlet=[0.;2];let mut top=[0.;2];let mut reflux=[0.;2];let mut max_pg_deposition:f64=0.;
 for _ in 0..2400{w.step(0.1);for i in 0..2{
  inlet[i]+=w.links[0].last_species.get(names[i]).map_or(0.,|v|v[2])*0.1;
  top[i]+=w.links[1].last_species.get(names[i]).map_or(0.,|v|v[2])*0.1;
  reflux[i]+=w.links[3].last_species.get(names[i]).map_or(0.,|v|v[0])*0.1;
 }max_pg_deposition=max_pg_deposition.max(w.vessels[&c].vapor_phase_rates[1]);}
 for i in 0..2{let total=w.vessels.values().map(|v|v.inv.total(names[i])).sum::<f64>();assert!((total-initial[i]).abs()<1e-6)}
 let fraction=|q:[f64;2]|q[1]/q.iter().sum::<f64>();let residue=names.map(|n|w.vessels[&a].inv.total(n));
 let receiver=names.map(|n|w.vessels[&r].inv.total(n));
 println!("in={inlet:?} top={top:?} return={reflux:?} receiver={receiver:?} PG mol shares in={} top={} reflux={} receiver={} residue={} peak deposition={max_pg_deposition}",fraction(inlet),fraction(top),fraction(reflux),fraction(receiver),fraction(residue));
 assert!(inlet[1]>0.&&top[1]>0.&&reflux[1]>0.&&receiver[1]>0.&&max_pg_deposition>0.);
 assert!(fraction(top)<fraction(inlet)&&fraction(reflux)>fraction(inlet));
 assert!(fraction(receiver)<fraction(initial)&&fraction(residue)>fraction(initial));
 // Opening the collection boundary admits room water and can remove PG
 // vapor. Both component ledgers must still close including the environment.
 let pg_before=w.boundary["Propylene glycol"];
 assert!(w.closure(r,Closure::Open));for _ in 0..400{w.step(0.1);}
 assert!(w.boundary["Propylene glycol"]>pg_before);
 for name in names{let inside=w.vessels.values().map(|v|v.inv.total(name)).sum::<f64>();assert!((inside+w.boundary[name]).abs()<1e-6);}
}

#[test]
fn dry_cooled_stage_condenses_both_supported_binary_vapors(){
 let mut w=Sandbox::default();let id=w.add_vessel(VesselKind::Condenser).unwrap();
 let water=w.add(id,"Water",Phase::Gas,1.);let pg=w.add(id,"Propylene glycol",Phase::Gas,0.05);
 assert!(water>0.&&pg>0.);
 let initial=&w.vessels[&id];assert_eq!(initial.inv.get("Water",Phase::Liquid),0.);assert_eq!(initial.inv.get("Propylene glycol",Phase::Liquid),0.);
 w.step(0.1);
 let after=&w.vessels[&id];
 assert!(after.inv.get("Water",Phase::Liquid)>0.&&after.inv.get("Propylene glycol",Phase::Liquid)>0.);
 assert!(after.vapor_phase_rates[0]>0.&&after.vapor_phase_rates[1]>0.);
 assert!((after.inv.total("Water")-water).abs()<1e-9);
 assert!((after.inv.total("Propylene glycol")-pg).abs()<1e-9);
}
