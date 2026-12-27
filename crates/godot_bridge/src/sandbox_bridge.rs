use chemlab_sim::sandbox::{Sandbox,VesselKind,Closure,Phase};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct SandboxWorld {base:Base<RefCounted>,world:Sandbox}
#[godot_api]
impl IRefCounted for SandboxWorld{
 fn init(base:Base<RefCounted>)->Self{Self{base,world:Sandbox::default()}}
}
#[godot_api]
impl SandboxWorld{
 #[func]fn add_vessel(&mut self,kind:i32)->i32{VesselKind::from_index(kind as usize).and_then(|k|self.world.add_vessel(k)).map_or(-1,|i|i as i32)}
 #[func]fn prepare_uniform(&mut self,id:i32)->bool{
 let Some(v)=self.world.vessels.get_mut(&(id as u32))else{return false;};
 v.field.initialize_uniform(&v.inv);v.motion=Default::default();true
 }
 #[func]fn liquid_connected(&self,a:i32,b:i32)->bool{self.world.liquid_link_open(a as u32,b as u32)}
 #[func]fn set_valve(&mut self,index:i32,open:bool)->bool{index>=0&&self.world.set_valve(index as usize,open)}
 #[func]fn link_valves(&self)->PackedInt32Array{let f:Vec<_>=self.world.links.iter().map(|l|i32::from(l.open)).collect();PackedInt32Array::from(f.as_slice())}
 #[func]fn remove_vessel(&mut self,id:i32)->bool{self.world.remove(id as u32)}
 #[func]fn closure(&mut self,id:i32,c:i32)->bool{let c=match c{0=>Closure::Open,1=>Closure::Sealed,2=>Closure::Vacuum,_=>return false};self.world.closure(id as u32,c)}
 #[func]fn dose(&mut self,id:i32,name:GString,phase:i32,mmol:f64)->f64{Phase::from_index(phase as usize).map_or(0.,|p|self.world.add(id as u32,&name.to_string(),p,mmol))}
 #[func]fn take(&mut self,id:i32,name:GString,phase:i32,mmol:f64)->f64{Phase::from_index(phase as usize).map_or(0.,|p|self.world.take(id as u32,&name.to_string(),p,mmol))}
 #[func]fn connect_ports(&mut self,a:i32,pa:i32,b:i32,pb:i32)->bool{if !(0..=3).contains(&pa)||!(0..=3).contains(&pb){return false;}self.world.connect(a as u32,pa as u8,b as u32,pb as u8)}
 #[func]fn disconnect_link(&mut self,i:i32)->bool{self.world.disconnect(i as usize)}
 #[func]fn pump(&mut self,i:i32,rate:f64)->bool{self.world.set_pump(i as usize,rate)}
 #[func]fn pour(&mut self,a:i32,b:i32,ml:f64,sealed:bool)->f64{if sealed{self.world.transfer_liquid(a as u32,b as u32,ml)}else{self.world.pour_open(a as u32,b as u32,ml)}}
 #[func]fn transfer_limit(&self,a:i32,b:i32,sealed:bool)->f64{self.world.transfer_limit(a as u32,b as u32,sealed)}
 #[func]fn molar_volume(&self,name:GString)->f64{chemlab_sim::sandbox::liquid_volume(&name.to_string()).unwrap_or(0.)}
 #[func]fn equipment(&mut self,id:i32,heat:bool,temp:f64,stir:f64,react:bool)->bool{
 let Some(v)=self.world.vessels.get_mut(&(id as u32))else{return false;};
 if !temp.is_finite()||!stir.is_finite(){return false;}v.heat_target=heat.then_some(temp.clamp(5.,95.));v.stir=stir.clamp(0.,1.);v.chemistry=react;true
 }
 #[func]fn step(&mut self,dt:f64){self.world.step(dt);}
 #[func]fn time(&self)->f64{self.world.time}
 #[func]fn links(&self)->PackedFloat32Array{let mut f=Vec::new();for l in &self.world.links{f.extend([l.a as f32,l.port_a as f32,l.b as f32,l.port_b as f32,l.pump_ml_s as f32]);}PackedFloat32Array::from(f.as_slice())}
 #[func]fn link_flows(&self)->PackedFloat32Array{let mut f=Vec::new();for l in &self.world.links{f.extend([l.last_gas_mmol_s as f32,l.last_liquid_ml_s as f32]);}PackedFloat32Array::from(f.as_slice())}
 #[func]fn field(&self,id:i32)->PackedFloat32Array{self.world.vessels.get(&(id as u32)).map_or_else(PackedFloat32Array::new,|v|PackedFloat32Array::from(v.field_preview().as_slice()))}
 #[func]fn snapshots(&self)->Array<VarDictionary>{
 let mut rows=Array::new();
 for v in self.world.vessels.values(){
 let mut d=VarDictionary::new();d.set("id",v.id as i32);d.set("kind",v.kind as i32);d.set("title",&GString::from(&format!("{} {}",v.kind.name(),v.id+1)));
 d.set("capacity",v.kind.capacity());d.set("volume",v.volume());d.set("liquid_ml",v.liquid_ml());d.set("temperature",v.temperature);d.set("pressure",v.gas_pressure());d.set("closure",v.closure as i32);
 d.set("ph",v.ph.unwrap_or(-1.));d.set("ph_outside",v.ph_outside);d.set("indicator",v.indicator);d.set("heat",v.heat_target.is_some());d.set("target",v.heat_target.unwrap_or(v.temperature));d.set("stir",v.stir);d.set("swirl",v.motion.swirl);d.set("turnover",v.motion.turnover);d.set("ambient_flow",v.ambient_flow_mmol_s);d.set("condensing",v.condensing_mmol_s);d.set("react",v.chemistry);d.set("notice",&GString::from(v.notice.as_str()));
 let mut names=PackedStringArray::new();let mut keys=PackedStringArray::new();let mut amounts=PackedFloat32Array::new();let mut phases=PackedInt32Array::new();
 for (s,a) in &v.inv.species{for (i,&q) in a.iter().enumerate(){if q>1e-9{
 names.push(&format!("{} ({})",s,["l/aq","s","g"][i]));keys.push(s.as_str());amounts.push(q as f32);phases.push(i as i32);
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
 d.set("forms",&forms);
 d.set("names",&names);d.set("keys",&keys);d.set("amounts",&amounts);d.set("phases",&phases);d.set("basis","mmol, all phases");
 let mut grains=PackedFloat32Array::new();
 for (i,&m) in v.salt.masses().iter().enumerate(){if m>0.{let s=v.salt.dimension_m(m);for x in [i as f32,s[0] as f32,s[1] as f32,s[2] as f32]{grains.push(x);}}}
 d.set("grains",&grains);
 rows.push(&d);
 }
 rows
 }
}
