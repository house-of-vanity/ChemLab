use chemlab_sim::{mixture::*,sandbox::*};

fn near(x:f64,y:f64,tol:f64){assert!((x-y).abs()<=tol,"{x} != {y}, tol {tol}");}
fn ledger(w:&Sandbox,s:&str)->f64{
    w.vessels.values().map(|v|v.inv.total(s)).sum::<f64>()+
    w.boundary.get(s).copied().unwrap_or_default()
}
fn advance(w:&mut Sandbox,seconds:usize){for _ in 0..seconds*10{w.step(0.1);}}

#[test]
fn sucrose_saturates_redissolves_and_precipitates_conservatively() {
    let mut w=Sandbox::default();
    let a=w.add_vessel(VesselKind::Beaker).unwrap();
    w.add(a,"Water",Phase::Liquid,50.*WATER_MMOL_PER_ML);
    near(w.add(a,"Sucrose",Phase::Solid,400.),400.,1e-9);
    advance(&mut w,30);
    let v=&w.vessels[&a];
    let cap=binary_solubility_target(400.,v.inv.get("Water",Phase::Liquid)*WATER_KG_PER_MMOL,
           tabulated_solubility(v.temperature,&SUCROSE_WATER_KG_KG).unwrap(),SUCROSE_MOLAR_MASS_KG_MOL).unwrap();
    near(v.inv.get("Sucrose",Phase::Liquid),cap,0.002);
    assert!(v.inv.get("Sucrose",Phase::Solid)>0.);
    near(ledger(&w,"Sucrose"),0.,1e-9);
    near(v.field.total("Sucrose"),v.inv.get("Sucrose",Phase::Liquid),0.002);

    w.add(a,"Water",Phase::Liquid,50.*WATER_MMOL_PER_ML);
    advance(&mut w,30);
    assert!(w.vessels[&a].inv.get("Sucrose",Phase::Solid)<0.001);
    w.take(a,"Water",Phase::Liquid,50.*WATER_MMOL_PER_ML);
    advance(&mut w,30);
    assert!(w.vessels[&a].inv.get("Sucrose",Phase::Solid)>80.);
    near(ledger(&w,"Sucrose"),0.,1e-9);
    near(ledger(&w,"Water"),0.,1e-9);
}

#[test]
fn safe_dilute_multi_component_partition_and_unsupported_matrix() {
    let mut w=Sandbox::default();
    let a=w.add_vessel(VesselKind::Beaker).unwrap();
    w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
    w.add(a,"Sucrose",Phase::Solid,0.1);
    w.add(a,"Sodium chloride",Phase::Solid,0.1);
    w.add(a,"Helium",Phase::Gas,1.);
    w.add(a,"Neon",Phase::Gas,0.5);
    w.add(a,"Nitrogen",Phase::Gas,0.3);
    advance(&mut w,20);
    let v=&w.vessels[&a];
    assert!(v.inv.get("Sucrose",Phase::Liquid)>0.099);
    assert!(v.inv.get("Sodium chloride",Phase::Liquid)>0.099);
    assert!(v.inv.get("Helium",Phase::Liquid)>0.);
    assert!(v.inv.get("Neon",Phase::Liquid)>0.);
    assert!(v.inv.get("Nitrogen",Phase::Liquid)>0.);
    for s in ["Water","Sucrose","Sodium chloride","Helium","Neon","Nitrogen"]{near(ledger(&w,s),0.,1e-8);}
    // Adding a benign but unmodeled cosolvent blocks automatic use of the
    // new binary references; do not pretend its activity coefficient is known.
    let he_before=v.inv.get("Helium",Phase::Liquid);
    w.add(a,"Propylene glycol",Phase::Liquid,0.1);
    w.step(0.1);
    near(w.vessels[&a].inv.get("Helium",Phase::Liquid),he_before,1e-14);
    assert!(w.vessels[&a].notice.contains("unsupported"));
    near(ledger(&w,"Propylene glycol"),0.,1e-12);
}

#[test]
fn inert_gas_reversibility_on_evacuating() {
    let mut w=Sandbox::default();
    let a=w.add_vessel(VesselKind::Beaker).unwrap();
    w.add(a,"Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
    w.add(a,"Helium",Phase::Gas,1.);
    w.add(a,"Neon",Phase::Gas,1.);
    advance(&mut w,30);
    let before=w.vessels[&a].inv.get("Helium",Phase::Liquid);
    assert!(before>0.);
    w.closure(a,Closure::Vacuum);
    advance(&mut w,30);
    assert!(w.vessels[&a].inv.get("Helium",Phase::Liquid)<before);
    near(ledger(&w,"Helium"),0.,1e-8);
    near(ledger(&w,"Neon"),0.,1e-8);
}

#[test]
fn synthetic_many_component_transport_conserves_each_tracer() {
    // Abstract passive tracers, not a combination of real chemicals.
    let mut inv=Inventory::default();
    inv.add("Water",Phase::Liquid,100.*WATER_MMOL_PER_ML);
    let mut field=VesselField::default();
    field.initialize_uniform(&inv);
    for i in 0..74 {inv.add(&format!("virtual tracer {i}"),Phase::Liquid,1.);}
    field.sync(&inv,true);
    let start=std::time::Instant::now();
    for _ in 0..100 {field.advance(100.,0.1,0.4);}
    eprintln!("synthetic transport: 74 tracers x 512 grid cells, 100 steps; {:?} total",start.elapsed());
    for i in 0..74{
        let name=format!("virtual tracer {i}");
        near(field.total(&name),1.,1e-5);
        assert!(field.values[&name].iter().all(|x|*x>=0.));
    }
}
