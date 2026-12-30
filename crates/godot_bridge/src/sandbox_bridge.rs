use chemlab_sim::sandbox::{Sandbox,VesselKind,Closure,Phase,Inventory,ScenarioState,ScenarioVessel,ScenarioLink};
use godot::prelude::*;
use chemlab_sim::solid_material::{GrainStoryboard,SolidContactGrid,MaterialPhase};
// The shared presentation schema uses absolute quantities for phase shares
// and an explicit direction on signed transit rates.
#[derive(Default)]
struct FlowRows{names:PackedStringArray,keys:PackedStringArray,amounts:PackedFloat32Array,phases:PackedInt32Array,directions:PackedStringArray,generated_fraction:PackedFloat32Array}
impl FlowRows{
 fn add(&mut self,s:&str,p:i32,q:f64,direction:&str){
 self.add_origin(s,p,q,direction,-1.);
 }
 fn add_origin(&mut self,s:&str,p:i32,q:f64,direction:&str,g:f64){
 if !q.is_finite()||q.abs()<=1e-12{return;}
 let label=if s=="Water"&&p==2{"Water vapor"}else{s};
 self.names.push(label);self.keys.push(s);self.amounts.push(q.abs() as f32);self.phases.push(p);self.directions.push(direction);self.generated_fraction.push(g as f32);
 }
 fn sample(self,title:&str,basis:&str,summary:&str,kind:&str,id:i32)->VarDictionary{
 let mut d=VarDictionary::new();d.set("title",title);d.set("basis",basis);d.set("summary",summary);d.set("probe_kind",kind);d.set("probe_id",id);
 d.set("names",&self.names);d.set("keys",&self.keys);d.set("amounts",&self.amounts);d.set("phases",&self.phases);d.set("directions",&self.directions);d.set("generated_fraction",&self.generated_fraction);d
 }
}
fn directional_rates(rows:&mut FlowRows,rates:&std::collections::BTreeMap<String,[f64;3]>,positive:&str,negative:&str,provenance:&std::collections::BTreeMap<String,[f64;3]>){
 for (name,a) in rates{for (i,&q) in a.iter().enumerate(){rows.add_origin(name,i as i32,q,if q>=0.{positive}else{negative},provenance.get(name).map_or(-1.,|g|g[i]));}}
}
fn rate_text(r:f64)->String{
 if r.abs()<0.001{format!("{:+0.2} umol/s",r*1000.)}else{format!("{:+0.3} mmol/s",r)}
}
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct SandboxWorld {base:Base<RefCounted>,world:Sandbox,grain_storyboard:GrainStoryboard,solid_contact:Option<SolidContactGrid>,jet:Option<chemlab_sim::jet_foil::JetFoil>,jet_id:Option<u32>,scenario_revision:i64,source_settings:std::collections::BTreeMap<u32,f64>,wall_game:Option<chemlab_sim::wall_gameplay::WallGameDemo>}
#[godot_api]
impl IRefCounted for SandboxWorld{
 fn init(base:Base<RefCounted>)->Self{Self{base,world:Sandbox::default(),grain_storyboard:GrainStoryboard::default(),solid_contact:None,jet:None,jet_id:None,scenario_revision:0,source_settings:Default::default(),wall_game:None}}
}
fn scenario_num(value:&Variant)->Option<f64>{value.try_to::<f64>().ok().or_else(||value.try_to::<i64>().ok().map(|n|n as f64)).filter(|n|n.is_finite())}
fn scenario_int(value:&Variant)->Option<u32>{scenario_num(value).filter(|n|*n>=0.&&*n<=u32::MAX as f64&&n.fract()==0.).map(|n|n as u32)}
fn scenario_array(values:&[f64])->VarArray{let mut out=VarArray::new();for &v in values{out.push(&v.to_variant());}out}
fn scenario_fixed<const N:usize>(value:&Variant)->Option<[f64;N]>{let a=value.try_to::<VarArray>().ok()?;if a.len()!=N{return None;}let mut out=[0.;N];for (i,v) in a.iter_shared().enumerate(){out[i]=scenario_num(&v)?;}Some(out)}
fn decode_scenario(data:&VarDictionary)->Option<ScenarioState>{
 let vessels=data.get("vessels")?.try_to::<VarArray>().ok()?;let links=data.get("links")?.try_to::<VarArray>().ok()?;
 if vessels.len()>chemlab_sim::sandbox::MAX_VESSELS||links.len()>chemlab_sim::sandbox::MAX_VESSELS*2{return None;}
 let mut result=ScenarioState{time:scenario_num(&data.get("time")?)?,vessels:Vec::new(),links:Vec::new()};
 for value in vessels.iter_shared(){let d=value.try_to::<VarDictionary>().ok()?;let inventory=d.get("inventory")?.try_to::<VarDictionary>().ok()?;let mut inv=Inventory::default();if inventory.len()>256{return None;}
  for(k,v)in inventory.iter_shared(){let name=k.try_to::<GString>().ok()?.to_string();let amounts=scenario_fixed::<3>(&v)?;inv.species.insert(name,amounts);}
  if let Some(value)=d.get("generated"){let provenance=value.try_to::<VarDictionary>().ok()?;if provenance.len()>256{return None;}for(k,v)in provenance.iter_shared(){let name=k.try_to::<GString>().ok()?.to_string();let amounts=scenario_fixed::<3>(&v)?;inv.generated.insert(name,amounts);}}
  if let Some(value)=d.get("formal_released"){let released=value.try_to::<VarDictionary>().ok()?;if released.len()>256{return None;}for(k,v)in released.iter_shared(){let name=k.try_to::<GString>().ok()?.to_string();inv.formal_released.insert(name,scenario_num(&v)?);}}
  let closure=match scenario_int(&d.get("closure")?)?{0=>Closure::Open,1=>Closure::Sealed,2=>Closure::Vacuum,_=>return None};
  let heat=d.get("heat")?;let heat_target=if heat.is_nil(){None}else{Some(scenario_num(&heat)?)};
  result.vessels.push(ScenarioVessel{id:scenario_int(&d.get("id")?)?,kind:VesselKind::from_index(scenario_int(&d.get("kind")?)? as usize)?,closure,inv,temperature:scenario_num(&d.get("temperature")?)?,slabs:scenario_fixed::<8>(&d.get("slabs")?)?,heat_target,stir:scenario_num(&d.get("stir")?)?,chemistry:d.get("react")?.try_to::<bool>().ok()?,layered:if let Some(value)=d.get("layered"){let a=value.try_to::<VarArray>().ok()?;if a.len()!=3+chemlab_sim::layered_liquid::N*5{return None;}Some(a.iter_shared().map(|v|scenario_num(&v)).collect::<Option<Vec<_>>>()?)}else{None}});
 }
 for value in links.iter_shared(){let d=value.try_to::<VarDictionary>().ok()?;result.links.push(ScenarioLink{a:scenario_int(&d.get("a")?)?,port_a:u8::try_from(scenario_int(&d.get("pa")?)?).ok()?,b:scenario_int(&d.get("b")?)?,port_b:u8::try_from(scenario_int(&d.get("pb")?)?).ok()?,pump_ml_s:scenario_num(&d.get("pump")?)?,open:d.get("open")?.try_to::<bool>().ok()?});}
 Some(result)
}
#[godot_api]
impl SandboxWorld{
 fn edited(&mut self,changed:bool)->bool{if changed{self.scenario_revision=self.scenario_revision.wrapping_add(1);}changed}
 #[func]fn app_version(&self)->GString{GString::from(env!("CARGO_PKG_VERSION"))}
 /// Expose exactly the same validated, bundled evidence used by Rust.
 #[func]fn substance_registry_json(&self)->GString{if chemlab_sim::substance_registry::registry().is_ok(){GString::from(chemlab_sim::substance_registry::REGISTRY_JSON)}else{GString::new()}}
 #[func]fn wall_material_registry_json(&self)->GString{if chemlab_sim::wall_materials::registry().is_some(){GString::from(chemlab_sim::wall_materials::WALL_MATERIALS_JSON)}else{GString::new()}}
 #[func]fn ambient_air_registry_json(&self)->GString{GString::from(chemlab_sim::atmosphere::ambient_reference_json().as_str())}
 // On-demand wall diagnostic; no allocation on every render frame.
 #[func]fn start_wall_game_demo(&mut self,id:i32)->bool{
  if id<0||self.wall_game.is_some(){return false;}
  let Some(demo)=chemlab_sim::wall_gameplay::WallGameDemo::start(&self.world,id as u32)else{return false;};self.wall_game=Some(demo);true
 }
 #[func]fn wall_game_snapshot(&self)->VarDictionary{
  let mut d=VarDictionary::new();let Some(game)=&self.wall_game else{return d;};if !self.world.vessels.contains_key(&game.id){return d;}
  d.set("id",game.id as i32);d.set("stage",game.stage as i32);d.set("elapsed",game.elapsed);d.set("active",game.active);d.set("flowing",game.last_debit>0.);d.set("external_water_mmol",game.exterior);d.set("interpretation","Fictional symbolic openings; external debit is part of the existing boundary ledger, not additional mass");
  let mut outlets=Array::<VarDictionary>::new();for o in game.outlets(){let mut row=VarDictionary::new();row.set("row",o.row);row.set("column",o.column);row.set("cells",o.cells as i32);outlets.push(&row);}d.set("outlets",&outlets);d
 }
 #[func]fn vessel_wall_contacts(&self,id:i32)->VarDictionary{
  let mut d=VarDictionary::new();if id<0{return d;};let Some(v)=self.world.vessels.get(&(id as u32))else{return d;};
  d.set("material_id",v.wall_material_id());d.set("chemical_exchange",chemlab_sim::wall_materials::NO_CHEMICAL_EXCHANGE);d.set("interpretation","Potential contact by present phase; not a compatibility or chemical reaction prediction");
  let mut rows=Array::<VarDictionary>::new();for c in v.wall_contacts(){let mut row=VarDictionary::new();row.set("name",c.name);row.set("phase",c.phase as i32);row.set("status",c.status);if let Some(id)=c.substance_id{row.set("substance_id",id);}if let Some(r)=c.reference{row.set("reference_status",r.status.as_str());row.set("reference_class",r.reference_class.as_str());row.set("note",r.note.as_str());if let Some(src)=&r.source{row.set("source",src.as_str());}}rows.push(&row);}
  d.set("contacts",&rows);d
 }
 #[func]fn physics_coverage_json(&self)->GString{GString::from(include_str!("../../sim/data/physics_coverage.json"))}
 #[func]fn phase_equilibria_json(&self)->GString{GString::from(chemlab_sim::mixture_vle::PHASE_EQUILIBRIA_JSON)}
 #[func]fn scenario_revision(&self)->i64{self.scenario_revision}
 #[func]fn scenario_snapshot(&self)->VarDictionary{
  let state=self.world.scenario_state();let mut result=VarDictionary::new();let mut vessels=VarArray::new();let mut links=VarArray::new();
  for v in state.vessels{let mut d=VarDictionary::new();let mut inv=VarDictionary::new();for(name,a)in v.inv.species{if a.iter().any(|q|*q>0.){inv.set(name.as_str(),&scenario_array(&a));}}
   let mut generated=VarDictionary::new();for(name,a)in v.inv.generated{if a.iter().any(|q|*q>0.){generated.set(name.as_str(),&scenario_array(&a));}}d.set("generated",&generated);
   let mut released=VarDictionary::new();for(name,q)in v.inv.formal_released{released.set(name.as_str(),q);}d.set("formal_released",&released);
   d.set("id",v.id as i64);d.set("kind",v.kind as i32);d.set("closure",v.closure as i32);d.set("inventory",&inv);d.set("temperature",v.temperature);d.set("slabs",&scenario_array(&v.slabs));d.set("heat",&v.heat_target.map(|v|v.to_variant()).unwrap_or(Variant::nil()));d.set("stir",v.stir);d.set("react",v.chemistry);if let Some(layered)=v.layered{d.set("layered",&scenario_array(&layered));}vessels.push(&d.to_variant());}
  for l in state.links{let mut d=VarDictionary::new();d.set("a",l.a as i64);d.set("pa",l.port_a as i64);d.set("b",l.b as i64);d.set("pb",l.port_b as i64);d.set("pump",l.pump_ml_s);d.set("open",l.open);links.push(&d.to_variant());}
  result.set("time",state.time);result.set("vessels",&vessels);result.set("links",&links);result
 }
 /// Returns empty string on success, otherwise a validation error. No live
 /// state changes unless the complete graph passed validation.
 #[func]fn restore_scenario(&mut self,data:VarDictionary,jet_id:i32)->GString{
  let Some(state)=decode_scenario(&data)else{return GString::from("Malformed experiment state");};
  let jet=if jet_id<0{None}else{Some(jet_id as u32)};
  match Sandbox::from_scenario(state,jet){Ok(world)=>{self.world=world;self.source_settings.clear();self.jet_id=None;self.jet=None;self.grain_storyboard=Default::default();self.solid_contact=None;self.wall_game=None;self.edited(true);GString::new()},Err(msg)=>GString::from(msg)}
 }
 #[func]fn add_vessel(&mut self,kind:i32)->i32{let id=VesselKind::from_index(kind as usize).and_then(|k|self.world.add_vessel(k)).map_or(-1,|i|i as i32);self.edited(id>=0);id}
 #[func]fn prepare_uniform(&mut self,id:i32)->bool{
 let Some(v)=self.world.vessels.get_mut(&(id as u32))else{return false;};
 v.field.initialize_uniform(&v.inv);v.motion=Default::default();true
 }
 #[func]fn liquid_connected(&self,a:i32,b:i32)->bool{self.world.liquid_link_open(a as u32,b as u32)}
 #[func]fn set_valve(&mut self,index:i32,open:bool)->bool{let ok=index>=0&&self.world.set_valve(index as usize,open);self.edited(ok)}
 #[func]fn link_valves(&self)->PackedInt32Array{let f:Vec<_>=self.world.links.iter().map(|l|i32::from(l.open)).collect();PackedInt32Array::from(f.as_slice())}
 #[func]fn remove_vessel(&mut self,id:i32)->bool{let ok=self.world.remove(id as u32);if ok{self.source_settings.remove(&(id as u32));}self.edited(ok)}
 #[func]fn closure(&mut self,id:i32,c:i32)->bool{let c=match c{0=>Closure::Open,1=>Closure::Sealed,2=>Closure::Vacuum,_=>return false};let ok=self.world.closure(id as u32,c);self.edited(ok)}
 #[func]fn dose(&mut self,id:i32,name:GString,phase:i32,mmol:f64)->f64{let q=Phase::from_index(phase as usize).map_or(0.,|p|self.world.add(id as u32,&name.to_string(),p,mmol));self.edited(q>0.);q}
 #[func]fn take(&mut self,id:i32,name:GString,phase:i32,mmol:f64)->f64{let q=Phase::from_index(phase as usize).map_or(0.,|p|self.world.take(id as u32,&name.to_string(),p,mmol));self.edited(q>0.);q}
 #[func]fn connect_ports(&mut self,a:i32,pa:i32,b:i32,pb:i32)->bool{if !(0..=3).contains(&pa)||!(0..=3).contains(&pb){return false;}let ok=self.world.connect(a as u32,pa as u8,b as u32,pb as u8);self.edited(ok)}
 #[func]fn disconnect_link(&mut self,i:i32)->bool{let ok=self.world.disconnect(i as usize);self.edited(ok)}
 #[func]fn pump(&mut self,i:i32,rate:f64)->bool{let ok=self.world.set_pump(i as usize,rate);self.edited(ok)}
 #[func]fn pour(&mut self,a:i32,b:i32,ml:f64,sealed:bool)->f64{let q=if sealed{self.world.transfer_liquid(a as u32,b as u32,ml)}else{self.world.pour_open(a as u32,b as u32,ml)};self.edited(q>0.);q}
 #[func]fn pour_with_flux(&mut self,a:i32,b:i32,ml:f64,sealed:bool,dt:f64)->VarDictionary{
 let mut result=VarDictionary::new();let before=self.world.vessels.get(&(b as u32)).map(|v|v.inv.clone());
 let accepted=if sealed{self.world.transfer_liquid(a as u32,b as u32,ml)}else{self.world.pour_open(a as u32,b as u32,ml)};
 result.set("accepted",accepted);
 let mut rows=FlowRows::default();
 if let (Some(before),Some(after))=(before,self.world.vessels.get(&(b as u32))){
 let rates=after.inv.delta_rates(&before,dt);
 let mut fractions=std::collections::BTreeMap::new();for (name,q) in &rates{let old=before.generated.get(name).copied().unwrap_or([0.;3]);let new=after.inv.generated.get(name).copied().unwrap_or([0.;3]);fractions.insert(name.clone(),std::array::from_fn(|i|if q[i].abs()>1e-12{((new[i]-old[i])/dt/q[i]).clamp(0.,1.)}else{0.}));}
 directional_rates(&mut rows,&rates,&format!("{}->{}",a+1,b+1),&format!("{}->{}",b+1,a+1),&fractions);
 }
 result.set("flux",&rows.sample("Manual transfer","mmol/s","Actual accepted dose","manual",-1));self.edited(accepted>0.);result
 }
 #[func]fn transfer_limit(&self,a:i32,b:i32,sealed:bool)->f64{self.world.transfer_limit(a as u32,b as u32,sealed)}
 #[func]fn molar_volume(&self,name:GString)->f64{chemlab_sim::sandbox::liquid_volume(&name.to_string()).unwrap_or(0.)}
 #[func]fn equipment(&mut self,id:i32,heat:bool,temp:f64,stir:f64,react:bool)->bool{
 let jet=self.jet_id==Some(id as u32)&&self.jet_source_valid();
 let Some(v)=self.world.vessels.get_mut(&(id as u32))else{return false;};
 let max_temp=if jet{chemlab_sim::jet_foil::SOURCE_TEMP}else{v.thermal_source_limit()};
 if !temp.is_finite()||!stir.is_finite(){return false;}let requested=temp.clamp(0.,200.);self.source_settings.insert(id as u32,requested);v.heat_target=(heat&&requested>0.).then_some(requested.clamp(5.,max_temp));v.stir=stir.clamp(0.,1.);v.chemistry=react;self.edited(true)
 }
 #[func]fn restore_source_setting(&mut self,id:i32,temp:f64)->bool{
 if !temp.is_finite()||!(0. ..=200.).contains(&temp)||!self.world.vessels.contains_key(&(id as u32)){return false;}self.source_settings.insert(id as u32,temp);true
 }
 #[func]fn set_link_geometry(&mut self,i:i32,length_m:f64,head_m:f64,route_ok:bool)->bool{i>=0&&self.world.set_link_geometry(i as usize,length_m,head_m,route_ok)}
 #[func]fn set_link_port_geometry(&mut self,i:i32,fa:f64,sa:f64,fb:f64,sb:f64)->bool{i>=0&&self.world.set_link_port_geometry(i as usize,fa,sa,fb,sb)}
 #[func]fn set_wall_geometry(&mut self,id:i32,values:PackedFloat32Array){if values.len()==8{self.world.surface.set_fractions(id as u32,std::array::from_fn(|i|values[i] as f64));}}
 #[func]fn surface_wall(&self,id:i32)->PackedFloat32Array{if self.jet_id==Some(id as u32)&&self.jet_source_valid(){if let Some(j)=self.jet.as_ref(){return PackedFloat32Array::from([j.wall_c() as f32;8].as_slice());}}let p:Vec<_>=self.world.surface.wall(id as u32).into_iter().map(|x|x as f32).collect();PackedFloat32Array::from(p.as_slice())}
 #[func]fn surface_plate(&self,id:i32)->f64{if self.jet_id==Some(id as u32)&&self.jet_source_valid(){if let Some(j)=self.jet.as_ref(){return j.wall_c();}}self.world.surface.plate(id as u32)}
 #[func]fn surface_hose(&self,i:i32)->PackedFloat32Array{let a=self.world.links.get(i as usize).map(|l|self.world.surface.hose((l.a,l.port_a,l.b,l.port_b))).unwrap_or([25.;8]);let p:Vec<_>=a.into_iter().map(|x|x as f32).collect();PackedFloat32Array::from(p.as_slice())}
 #[func]fn gravity_drain_state(&self,i:i32)->i32{let Some(l)=self.world.links.get(i as usize)else{return 0;};if l.gas()||l.pump_ml_s!=0.{return 0;}let sign=if self.world.vessels[&l.a].kind.cooled()&&l.port_a==3{1.}else if self.world.vessels[&l.b].kind.cooled()&&l.port_b==3{-1.}else{return 0;};if l.drain_route_ok&&l.drain_head_m*sign>0.{1}else{-1}}
 // Generic normalized passive tracer; intentionally not a strength / material-damage model.
 #[func]fn create_solid_contact(&mut self,nx:i32,ny:i32,nz:i32,capacity:f64,tracer:f64)->bool{
 let Some(grid)=SolidContactGrid::new([nx as usize,ny as usize,nz as usize],capacity,tracer)else{return false;};
 self.solid_contact=Some(grid);true
 }
 #[func]fn step_solid_contact(&mut self,internal:f64,contact:f64){if let Some(g)=self.solid_contact.as_mut(){g.advance(internal,contact);}}
 #[func]fn solid_contact_field(&self)->PackedFloat32Array{
 let Some(g)=self.solid_contact.as_ref()else{return PackedFloat32Array::new();};
 let cells:Vec<_>=g.cells().iter().map(|&v|v as f32).collect();PackedFloat32Array::from(cells.as_slice())
 }
 #[func]fn solid_contact_inventory(&self)->PackedFloat32Array{
 let Some(g)=self.solid_contact.as_ref()else{return PackedFloat32Array::new();};
 PackedFloat32Array::from(&[g.inventory(MaterialPhase::Liquid) as f32,g.inventory(MaterialPhase::Solid) as f32][..])
 }
 #[func]fn start_grain_storyboard(&mut self){self.grain_storyboard.start();self.edited(true);}
 #[func]fn advance_grain_storyboard(&mut self, fraction:f64){self.grain_storyboard.play(fraction);}
 #[func]fn grain_storyboard_progress(&self)->f64{self.grain_storyboard.progress()}
 #[func]fn grain_storyboard_running(&self)->bool{self.grain_storyboard.running()}

 #[func]fn jet_enable(&mut self,id:i32){self.jet_id=Some(id as u32);self.jet=Some(chemlab_sim::jet_foil::JetFoil::default());}
 #[func]fn jet_pump(&mut self,on:bool,direction:f64,power:f64){if let Some(j)=self.jet.as_mut(){j.set_pump(on,direction,power);self.edited(true);}}
 #[func]fn jet_running(&mut self,on:bool){if let Some(j)=self.jet.as_mut(){j.source_on=on;self.edited(true);}}
 #[func]fn jet_move(&mut self,x:f64,y:f64,z:f64){if let Some(j)=self.jet.as_mut(){j.move_plate(x,y,z);}}
 #[func]fn jet_snapshot(&self)->VarDictionary{
 let mut d=VarDictionary::new();let Some(j)=self.jet.as_ref()else{return d;};
 let t=j.temperatures().map(|t|t as f32);let g=j.gas_temperatures().map(|t|t as f32);
 d.set("foil",&PackedFloat32Array::from(t.as_slice()));d.set("gas",&PackedFloat32Array::from(g.as_slice()));
 d.set("on",j.source_on);d.set("direction",j.direction);d.set("power",j.pump_power);d.set("actual_flow",j.actual_flow);d.set("outlet_c",j.outlet_c);d.set("wall_c",j.wall_c());d.set("jet_input_j",j.jet_input_j);d.set("valid",self.jet_source_valid());d.set("input_j",j.input_j);d.set("foil_j",j.foil.iter().sum::<f64>());d.set("gas_j",j.gas.iter().sum::<f64>());d.set("exhaust_j",j.exhaust_j);d.set("room_j",j.room_j);d.set("balance_j",j.balance_j());d.set("plate_power",j.last_plate_w);d
 }
 // Only the explicit, empty, open dry-air demonstration has the extended
 // setpoint. Regular chemistry proceeds through the unchanged Sandbox.
 #[func]fn step(&mut self,dt:f64){
 let valid=self.jet_source_valid();let id=self.jet_id;
 let target=id.and_then(|i|self.world.vessels.get(&i)).and_then(|v|v.heat_target);
 if let Some(i)=id{if let Some(v)=self.world.vessels.get_mut(&i){v.heat_target=if valid{None}else{target.map(|t|t.min(95.))};}}
 self.world.step(dt);
 if let Some(g)=self.wall_game.as_mut(){g.step(&mut self.world,dt);}
 if let Some(j)=self.jet.as_mut(){j.flow_allowed=valid;j.heater_target=if valid{target}else{None};j.step(dt);
 if valid{if let Some(v)=id.and_then(|i|self.world.vessels.get_mut(&i)){v.heat_target=target;}}
 }
 }
 fn jet_source_valid(&self)->bool{
 let Some(v)=self.jet_id.and_then(|i|self.world.vessels.get(&i))else{return false;};
 !self.world.links.iter().any(|l|l.a==v.id||l.b==v.id)&&v.closure==Closure::Open&&v.kind==VesselKind::Flask&&v.inv.phase_total(Phase::Liquid)<1e-9&&v.inv.phase_total(Phase::Solid)<1e-9&&v.inv.species.iter().all(|(name,a)|a[2]<1e-9||matches!(name.as_str(),"Nitrogen"|"Oxygen"|"Argon"|"Carbon dioxide"|"Water"))
 }
 #[func]fn time(&self)->f64{self.world.time}
 #[func]fn links(&self)->PackedFloat32Array{let mut f=Vec::new();for l in &self.world.links{f.extend([l.a as f32,l.port_a as f32,l.b as f32,l.port_b as f32,l.pump_ml_s as f32]);}PackedFloat32Array::from(f.as_slice())}
 #[func]fn link_flows(&self)->PackedFloat32Array{let mut f=Vec::new();for l in &self.world.links{f.extend([l.last_gas_mmol_s as f32,l.last_liquid_ml_s as f32]);}PackedFloat32Array::from(f.as_slice())}
 #[func]fn link_transport_phases(&self)->PackedInt32Array{let f:Vec<i32>=self.world.links.iter().map(|l|if l.transport_gas(){2}else{0}).collect();PackedInt32Array::from(f.as_slice())}
 #[func]fn transit_snapshots(&self)->Array<VarDictionary>{
 let mut out=Array::new();
 for (i,l) in self.world.links.iter().enumerate(){
 let mut rows=FlowRows::default();
 directional_rates(&mut rows,&l.last_species,&format!("{}->{}",l.a+1,l.b+1),&format!("{}->{}",l.b+1,l.a+1),&l.last_generated);
 let summary=if !l.open{"Closed - no flow".to_string()}else if l.transport_gas(){format!("Open | gas net {}",rate_text(l.last_gas_mmol_s))}else{format!("Open | liquid {:+0.3} mL/s",l.last_liquid_ml_s)};
 out.push(&rows.sample(&format!("{} line {}-{}",if l.transport_gas(){"Gas"}else{"Liquid"},l.a+1,l.b+1),"mmol/s", &summary,"link",i as i32));
 }
 for v in self.world.vessels.values(){
 if v.closure==Closure::Open||v.nearfield.active(){
 let mut rows=FlowRows::default();for(s,&q)in &v.ambient_species{rows.add(s,2,q,if q>=0.{"IN"}else{"OUT"});}
 let summary=if v.closure==Closure::Open{format!("Room air reference | net {}",rate_text(v.ambient_flow_mmol_s))}else{"Closed vent | remaining excess disperses".into()};
 out.push(&rows.sample(&format!("Vent {} / ambient",v.id+1),"mmol/s",&summary,"vent",v.id as i32));
 }
 if v.kind.cooled(){
 let mut rows=FlowRows::default();
 for l in &self.world.links{
 if l.a==v.id{directional_rates(&mut rows,&l.last_species,"OUT","IN",&l.last_generated);}
 else if l.b==v.id{directional_rates(&mut rows,&l.last_species,"IN","OUT",&l.last_generated);}
 }
 for (name,&q) in &v.volatile_rates{if q>0.{rows.add(name,0,q,"G->L");}else if q<0.{rows.add(name,2,q,"L->G");}}
 out.push(&rows.sample(&format!("Condenser {} transit",v.id+1),"mmol/s",&format!("Net phase exchange {}",rate_text(v.condensing_mmol_s)),"condenser",v.id as i32));
 }
 }
 if self.world.vessels.values().any(|v|v.closure==Closure::Open||v.nearfield.active()){
 let mut rows=FlowRows::default();for(s,q)in chemlab_sim::nearfield::NearField::background(){rows.add(&s,2,q,"");}
 out.push(&rows.sample("Fixed external air reference","mmol, reference cell","101.325 kPa | 25 C | humid air","ambient_reference",-1));
 }
 out
 }
 #[func]fn nearfield_preview(&self,id:i32)->PackedFloat32Array{
 use chemlab_sim::nearfield::{CELLS,NearField};
 let Some(v)=self.world.vessels.get(&(id as u32))else{return PackedFloat32Array::new();};
 let base=NearField::cell_reference_mmol();let f:Vec<_>=(0..CELLS).map(|i|{let q=v.nearfield.cell_excess(i);(q/(base+q)) as f32}).collect();PackedFloat32Array::from(f.as_slice())
 }
 #[func]fn nearfield_sample(&self,id:i32,cell:i32)->VarDictionary{
 use chemlab_sim::nearfield::CELLS;
 let Some(v)=self.world.vessels.get(&(id as u32))else{return VarDictionary::new();};
 if cell<0||cell as usize>=CELLS{return VarDictionary::new();}
 let mut rows=FlowRows::default();
 for (s,q) in v.nearfield.cell_reference_composition(cell as usize){rows.add(&s,2,q,"");}
 let x=v.nearfield.cell_excess(cell as usize);let summary=format!("Ref air + {:0.3} mmol excess | vent {}",x,rate_text(v.ambient_flow_mmol_s));
 let mut sample=rows.sample(&format!("Near vent {} / cell {}",v.id+1,cell+1),"mmol, 25 C / 101.325 kPa reference; reduced local mixture proxy",&summary,"nearfield",id);
 let mut excess:Vec<_>=v.nearfield.excess.iter().filter(|(_,f)|f[cell as usize]>1e-12).collect();
 excess.sort_by(|a,b|b.1[cell as usize].total_cmp(&a.1[cell as usize]));
 let mut highlights=PackedStringArray::new();for (name,_) in excess.into_iter().take(2){highlights.push(name.as_str());}
 sample.set("highlight_keys",&highlights);sample
 }
 #[func]fn spatial_transport(&self,id:i32)->VarDictionary{
 let mut d=VarDictionary::new();let Some(v)=self.world.vessels.get(&(id as u32))else{return d;};
 let t:Vec<_>=v.thermal.temperatures.iter().map(|q|*q as f32).collect();
 let q:Vec<_>=v.thermal.flux_w.iter().map(|q|*q as f32).collect();
 d.set("temperatures",&PackedFloat32Array::from(t.as_slice()));d.set("heat_flux",&PackedFloat32Array::from(q.as_slice()));
 let dominant=v.field.vertical_flux.iter().max_by(|a,b|a.1.iter().map(|x|x.abs()).sum::<f64>().total_cmp(&b.1.iter().map(|x|x.abs()).sum::<f64>()));
 if let Some((name,f))=dominant{let vals:Vec<_>=f.iter().map(|q|*q as f32).collect();d.set("species_flux",&PackedFloat32Array::from(vals.as_slice()));d.set("species",name.as_str());}
 d
 }
 #[func]fn init_acyl_lesson(&mut self,id:i32)->bool{
  if self.world.links.iter().any(|l|l.a==id as u32||l.b==id as u32){return false;}
  let Some(v)=self.world.vessels.get_mut(&(id as u32))else{return false;};
  if v.inv.phase_total(Phase::Liquid)>0. || v.inv.phase_total(Phase::Solid)>0. {return false;}
  v.acyl_lesson=Some(chemlab_sim::chemistry::reference_acyl::AcylLesson::new(&v.field.mask));true
 }
 #[func]fn start_acyl_lesson(&mut self,id:i32)->bool{
  let Some(m)=self.world.vessels.get_mut(&(id as u32)).and_then(|v|v.acyl_lesson.as_mut())else{return false;};
  let a=m.add_component(0);let b=m.add_component(1);a||b
 }
 #[func]fn dose_acyl_lesson(&mut self,id:i32,component:i32)->bool{
  let Some(m)=self.world.vessels.get_mut(&(id as u32)).and_then(|v|v.acyl_lesson.as_mut())else{return false;};
  if component<0{return false;}
  m.add_component(component as usize)
 }
 #[func]fn acid_balance_field(&self,id:i32)->PackedFloat32Array{
  self.world.vessels.get(&(id as u32)).and_then(|v|v.acyl_lesson.as_ref())
   .map_or_else(PackedFloat32Array::new,|m|PackedFloat32Array::from(m.acid_balance_samples().as_slice()))
 }
 #[func]fn fluorescence_field(&self,id:i32,wavelength:f64)->PackedFloat32Array{self.world.vessels.get(&(id as u32)).map_or_else(PackedFloat32Array::new,|v|PackedFloat32Array::from(v.fluorescence_field(wavelength).as_slice()))}
 #[func]fn indicator_field(&self,id:i32)->PackedFloat32Array{self.world.vessels.get(&(id as u32)).map_or_else(PackedFloat32Array::new,|v|PackedFloat32Array::from(chemlab_sim::phase_visual::indicator_field(v).as_slice()))}
 #[func]fn field(&self,id:i32)->PackedFloat32Array{self.world.vessels.get(&(id as u32)).map_or_else(PackedFloat32Array::new,|v|PackedFloat32Array::from(v.field_preview().as_slice()))}
 #[func]fn snapshots(&self)->Array<VarDictionary>{
 let mut rows=Array::new();
 for v in self.world.vessels.values(){
 let mut d=VarDictionary::new();d.set("id",v.id as i32);d.set("kind",v.kind as i32);d.set("title",&GString::from(&format!("{} {}",v.kind.name(),v.id+1)));d.set("wall_material_id",v.wall_material_id());
 d.set("jet_source",self.jet_id==Some(v.id)&&self.jet_source_valid());d.set("temp_limit",if self.jet_id==Some(v.id)&&self.jet_source_valid(){chemlab_sim::jet_foil::SOURCE_TEMP}else{v.thermal_source_limit()});d.set("boiling_visual",v.boiling_visual());d.set("reaction_gas_mmol_s",v.classroom_gas_mmol_s);d.set("evaporation_mmol_s",v.volatile_rates.values().map(|q|(-q).max(0.)).sum::<f64>());d.set("liquid_viscosity_pa_s",v.liquid_viscosity_pa_s().unwrap_or(-1.));if let Some((t,y))=v.bubble_diagnostic(){d.set("bubble_point_c",t);if let Some(y)=y{d.set("vapor_ethanol_pct",y);}}d.set("capacity",v.kind.capacity());d.set("volume",v.volume());d.set("liquid_ml",v.liquid_ml());d.set("temperature",if self.jet_id==Some(v.id)&&self.jet_source_valid(){self.jet.as_ref().map_or(v.temperature,|j|j.outlet_c)}else{v.temperature});d.set("pressure",v.gas_pressure());d.set("closure",v.closure as i32);
 let physical_visual=chemlab_sim::phase_visual::PhaseVisual::from_vessel(v,self.world.surface.wall(v.id));
 let mut visual=VarDictionary::new();visual.set("bands",&PackedFloat32Array::from(physical_visual.wall_saturation.as_slice()));
 visual.set("gas_ml",physical_visual.vapor_liquid_ml);visual.set("supersaturation",physical_visual.max_saturation_ratio);
 visual.set("dominant",physical_visual.dominant_vapor.as_str());visual.set("condensing_material",physical_visual.condensing_material.as_str());
 visual.set("water_partial_kpa",physical_visual.water_partial_kpa);visual.set("vent_out_mmol_s",physical_visual.vent_out_mmol_s);
 visual.set("vent_water_mmol_s",physical_visual.vent_water_mmol_s);visual.set("headspace_water_mist",physical_visual.headspace_water_mist);
 visual.set("vent_water_mist",physical_visual.vent_water_mist);d.set("phase_visual",&visual);
 if let Some(film)=chemlab_sim::thin_film::surface_film(v){let mut f=VarDictionary::new();f.set("material",film.material.as_str());f.set("ml",film.millilitres);f.set("ior",film.ior);f.set("substrate_ior",film.substrate_ior);f.set("spreading_n_m",film.spreading_n_m);f.set("coherence",film.coherence);d.set("surface_film",&f);}
 let mut born=PackedStringArray::new();
 for (name,a) in &v.inv.generated{if a.iter().any(|q|*q>1e-10){born.push(name.as_str());}}
 d.set("generated_species",&born);
 let mut released=VarDictionary::new();for(name,q)in &v.inv.formal_released{released.set(name.as_str(),*q);}d.set("formal_released",&released);
 d.set("ph",v.ph.unwrap_or(-1.));if let Some(m)=&v.acyl_lesson{
  d.set("acyl_model",true);d.set("model_fill",0.15*(m.added.iter().filter(|&&b|b).count() as f64));d.set("model_progress",m.progress()*100.);d.set("model_contact",m.contact*100.);d.set("model_started",m.started);
  d.set("model_rate",m.illustrative_rate);d.set("model_acid_eq",m.acid_equivalent());d.set("model_acid_balance",m.acid_balance());
  if let Some(delta)=m.delta_x{d.set("model_delta_x",delta);}
  // Reference metadata; a scale identity check is not a prediction for the
  // requested pair. No E/k is asserted unless there is independent evidence.
  if let Ok(reg)=chemlab_sim::substance_registry::registry(){
   if let Some(r)=reg.by_name("Diethylamine").and_then(|x|x.mayr.as_ref())
       .and_then(|rs|rs.iter().find(|x|x.solvent=="Acetonitrile" && x.scale=="solute-second-order")){
    if let (Some(n),Some(sn))=(r.n,r.s_n){d.set("mayr_n",n);d.set("mayr_sn",sn);
      d.set("mayr_scale_check",10_f64.powf(sn*(n-n)));
    }
   }
  }
  // The generic inspector reads this optional composition snapshot. No
  // symbolic amount becomes physical inventory.
  let p=m.progress();
  let labels=PackedStringArray::from(&[GString::from("Acetyl chloride"),GString::from("Diethylamine"),GString::from("N,N-diethylacetamide"),GString::from("HCl (formal equivalent)")]);
  let keys=PackedStringArray::from(&[GString::from("Acetyl chloride"),GString::from("Diethylamine"),GString::from("N,N-Diethylacetamide"),GString::from("Hydrochloric acid")]);
  let amounts=PackedFloat32Array::from(&m.shares());
  let mut generated=PackedStringArray::new();
  if p>1e-9{generated.push("N,N-Diethylacetamide");generated.push("Hydrochloric acid");}
  let mut reaction=VarDictionary::new();reaction.set("conversion",p);reaction.set("reactant","Acetyl chloride");reaction.set("acid_balance",m.acid_balance());
  let mut comp=VarDictionary::new();comp.set("names",&labels);comp.set("keys",&keys);comp.set("amounts",&amounts);comp.set("phases",&PackedInt32Array::new());comp.set("relative_composition",true);comp.set("basis","Model fraction");
  comp.set("summary",&GString::from(&format!("X {:.1}% | {}",p*100.,if m.started{"Running"}else if m.added.iter().any(|&a|a){"One component"}else{"Empty"})));comp.set("generated_species",&generated);comp.set("generated_fraction",&PackedFloat32Array::from(&[0.,0.,1.,1.]));comp.set("reaction_metrics",&reaction);
  d.set("inspection_composition",&comp);
 }if let Some((acetate,contact))=v.acetate_contact(){d.set("local_acetate_mmol",acetate);d.set("acid_base_contact_mmol",contact);}let (gas_ph,gas_direction)=v.wet_gas_probe();d.set("gas_wet_ph",gas_ph.unwrap_or(-1.));d.set("gas_wet_direction",gas_direction);d.set("ph_outside",v.ph_outside);d.set("indicator",v.indicator);d.set("heat",v.heat_target.is_some());d.set("target",v.heat_target.unwrap_or(v.temperature));d.set("source_target",self.source_settings.get(&v.id).copied().unwrap_or(v.heat_target.unwrap_or(25.)));d.set("stir",v.stir);d.set("swirl",v.motion.swirl);d.set("turnover",v.motion.turnover);d.set("ambient_flow",v.ambient_flow_mmol_s);d.set("condensing",v.condensing_mmol_s);d.set("condensing_ml_s",v.condensing_ml_s());d.set("nearfield_active",v.nearfield.active());d.set("react",v.chemistry);d.set("notice",&GString::from(v.notice.as_str()));
 if v.kind==VesselKind::Column{
  let bands:Vec<_>=v.thermal.temperatures.into_iter().map(|t|t as f32).collect();
  d.set("column_bands",&PackedFloat32Array::from(bands.as_slice()));
  let bottom=self.world.links.iter().filter(|l|l.gas()&&l.open).map(|l|if l.a==v.id&&l.port_a==0{-l.last_gas_mmol_s}else if l.b==v.id&&l.port_b==0{l.last_gas_mmol_s}else{0.}).sum::<f64>();
  d.set("column_bottom_flow",bottom);
  let top=self.world.links.iter().filter(|l|l.gas()&&l.open).map(|l|if l.a==v.id&&l.port_a==1{l.last_gas_mmol_s}else if l.b==v.id&&l.port_b==1{-l.last_gas_mmol_s}else{0.}).sum::<f64>();
  d.set("column_top_flow",top);
  let deposition:Vec<_>=v.column_deposition.into_iter().map(|v|v as f32).collect();d.set("column_deposition",&PackedFloat32Array::from(deposition.as_slice()));
  let water:Vec<_>=chemlab_sim::stage_column::apportioned_gas(v.thermal.temperatures,v.inv.get("Water",Phase::Gas)).into_iter().map(|v|v as f32).collect();d.set("column_water_gas",&PackedFloat32Array::from(water.as_slice()));
  let pg:Vec<_>=chemlab_sim::stage_column::apportioned_gas(v.thermal.temperatures,v.inv.get("Propylene glycol",Phase::Gas)).into_iter().map(|v|v as f32).collect();d.set("column_pg_gas",&PackedFloat32Array::from(pg.as_slice()));
  // Instantaneous solvent-only directional shares from accepted link rates.
  // Empty/reversed streams omit the field rather than manufacturing 0%.
  let mut streams=[[0.;2];3];
  for l in &self.world.links{if !l.open{continue;}
   let (port,into)=if l.b==v.id{(l.port_b,1.)}else if l.a==v.id{(l.port_a,-1.)}else{continue;};
   let (slot,phase,sign)=match(port,l.gas()){(0,true)=>(0,2,into),(1,true)=>(1,2,-into),(3,false)=>(2,0,-into),_=>continue};
   for (i,name) in ["Water","Propylene glycol"].into_iter().enumerate(){streams[slot][i]+=l.last_species.get(name).map_or(0.,|a|(a[phase]*sign).max(0.));}
  }
  for (key,q) in ["column_pg_in","column_pg_top","column_pg_reflux"].into_iter().zip(streams){let sum=q[0]+q[1];if sum>1e-10{d.set(key,q[1]*100./sum);}}

 }
 let mut names=PackedStringArray::new();let mut keys=PackedStringArray::new();let mut amounts=PackedFloat32Array::new();let mut phases=PackedInt32Array::new();let mut origin=PackedFloat32Array::new();
 for (s,a) in &v.inv.species{for (i,&q) in a.iter().enumerate(){if q>1e-9{
 names.push(&format!("{} ({})",s,["l/aq","s","g"][i]));keys.push(s.as_str());amounts.push(q as f32);phases.push(i as i32);origin.push((v.inv.generated.get(s).map_or(0.,|a|a[i])/q).clamp(0.,1.) as f32);
 }}}
 let mut forms=VarDictionary::new();
 if let Some(ph)=v.ph{
 for f in chemlab_sim::chemistry::organic::FAMILIES{
 if v.inv.get(f.name,Phase::Liquid)>0.{
 if let Some(p)=chemlab_sim::chemistry::organic::fractions(f.forms,ph){
 let mut items=VarDictionary::new();for(i,form)in f.forms.iter().enumerate(){items.set(form.name,p[i]);}forms.set(f.name,&items);
 }
 }
 }
 }
 if let Some(ph)=v.ph{for (name,p) in chemlab_sim::chemistry::fluorescence::registered_profiles(){if p.pka.is_some()&&v.inv.get(name,Phase::Liquid)>0.{let f=p.forms(ph);let mut q=VarDictionary::new();let labels=if *name=="Quinine"{["Q","QH+","QH2++"]}else{["Neutral","Monoprotonated","Diprotonated"]};for(i,label) in labels.iter().enumerate(){q.set(*label,f[i]);}forms.set(*name,&q);}}}
 if let Some(m)=&v.layered{let (mix,sep,dispersed)=m.metrics();let bins=m.visual(v.temperature);d.set("liquid_layers",&PackedFloat32Array::from(bins.as_slice()));d.set("aqueous_mix_pct",mix*100.);d.set("oil_separation_pct",sep*100.);d.set("dispersed_pct",dispersed*100.);d.set("mixing_time",m.time);d.set("mixing_t95",m.t95.unwrap_or(-1.));}
 d.set("forms",&forms);
 d.set("names",&names);d.set("keys",&keys);d.set("amounts",&amounts);d.set("phases",&phases);d.set("basis","mmol, all phases");d.set("generated_fraction",&origin);
 let mut grains=PackedFloat32Array::new();
 for (i,&m) in v.salt.masses().iter().enumerate(){if m>0.{let s=v.salt.dimension_m(m);for x in [i as f32,s[0] as f32,s[1] as f32,s[2] as f32]{grains.push(x);}}}
 d.set("grains",&grains);
 let mut extra=VarDictionary::new();
 for (name,pop) in &v.extra_crystals{let mut grain=PackedFloat32Array::new();for(i,&m)in pop.masses().iter().enumerate(){if m>0.{let size=pop.dimension_m(m);for x in [i as f32,size[0]as f32,size[1]as f32,size[2]as f32]{grain.push(x);}}}extra.set(name.as_str(),&grain);}
 d.set("extra_grains",&extra);
 rows.push(&d);
 }
 rows
 }
}
