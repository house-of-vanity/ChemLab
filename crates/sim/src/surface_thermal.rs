//! Diagnostic reduced surface heat model. The wall is a lumped thermal RC,
//! and a flowing stream loses sensible heat along the line. No latent heat or
//! feedback into the bulk energy balance is represented here.
use std::collections::BTreeMap;
pub const BANDS: usize = 8;
pub const ROOM_C: f64 = 25.;
// SCHOTT BOROFLOAT 33 technical data (density, cp, conductivity).
const GLASS_RHO: f64 = 2230.;
const GLASS_CP: f64 = 830.;
const GLASS_K: f64 = 1.2;
const WALL_M: f64 = 0.0015;
const GAS_CP_J_PER_MMOL: f64 = 0.0336;
const WATER_CP_J_PER_ML: f64 = 4.18;
const H_AIR: f64 = 10.; // W/m^2/K, assumed natural convection incl. radiation surrogate
const H_GAS: f64 = 25.; // illustrative internal convection
const H_LIQUID: f64 = 180.; // illustrative wetted convection
const H_COOLANT: f64 = 55.; // illustrative jacket conductance
pub type Bands=[f64; BANDS];
pub type LinkKey=(u32,u8,u32,u8);
fn ambient_bands()->Bands{[ROOM_C; BANDS]}
fn relax(old:f64,target:f64,dt:f64,tau:f64)->f64{target+(old-target)*(-dt.max(0.)/tau.max(0.01)).exp()}
fn series_h(h:f64)->f64{1./(1./h+WALL_M/GLASS_K)}
/// Outer glass temperature from inner fluid contact through wall and outside air.
/// Geometry factors cancel for sheet-style local RC; each band is vertically resolved.
pub fn wall_step(prior:Bands,medium:Bands,wet:[bool;BANDS],gas_present:bool,dt:f64)->Bands{
 let glass=crate::wall_materials::thermal_properties();
 let conductance=|h:f64|1./(1./h+WALL_M/glass.conductivity_w_m_k);
 let mut next=prior;
 for i in 0..BANDS{
  let h=if wet[i]{conductance(H_LIQUID)}else if gas_present{conductance(H_GAS)}else{0.};
  let target=(h*medium[i]+H_AIR*ROOM_C)/(h+H_AIR);
  next[i]=relax(prior[i],target,dt,glass.density_kg_m3*WALL_M*glass.heat_capacity_j_kg_k/(h+H_AIR));
 }
 next
}
/// One-dimensional constant-environment heat-transfer solution, dT/dx = -UA(T-Tsink)/(m_dot cp).
/// Used only as a diagnostic, not as a second energy source or transfer.
fn flowing_profile(inlet:f64,capac_w_k:f64,sink:f64,length_m:f64,radius_m:f64,h_inner:f64,h_external:f64)->Bands{
 if capac_w_k<=1e-8||length_m<=1e-6{return [sink;BANDS];}
 let per_m=2.*std::f64::consts::PI*radius_m/(1./h_inner+WALL_M/GLASS_K+1./h_external);
 std::array::from_fn(|i|sink+(inlet-sink)*(-per_m*length_m*(i as f64/(BANDS-1) as f64)/capac_w_k).exp())
}
/// RC lag on hose and condenser wall, weighted by two adjacent fluid reservoirs.
fn line_wall(prior:Bands,fluid:Bands,sink:f64,h_inner:f64,h_out:f64,flowing:bool,dt:f64)->Bands{
 let h=if flowing{series_h(h_inner)}else{0.};
 std::array::from_fn(|i|relax(prior[i],(h*fluid[i]+h_out*sink)/(h+h_out),dt,GLASS_RHO*WALL_M*GLASS_CP/(h+h_out)))
}
#[derive(Clone,Debug)]
pub struct SurfaceModel{
 pub walls:BTreeMap<u32,Bands>,pub plates:BTreeMap<u32,f64>,pub hoses:BTreeMap<LinkKey,Bands>,pub fractions:BTreeMap<u32,Bands>,
}
impl Default for SurfaceModel{fn default()->Self{Self{walls:Default::default(),plates:Default::default(),hoses:Default::default(),fractions:Default::default()}}}
impl SurfaceModel{
 pub fn wall(&self,id:u32)->Bands{self.walls.get(&id).copied().unwrap_or_else(ambient_bands)}
 pub fn plate(&self,id:u32)->f64{self.plates.get(&id).copied().unwrap_or(ROOM_C)}
 pub fn hose(&self,key:LinkKey)->Bands{self.hoses.get(&key).copied().unwrap_or_else(ambient_bands)}
 pub fn set_fractions(&mut self,id:u32,fractions:Bands){if fractions.iter().all(|v|v.is_finite()&&(0. ..=1.).contains(v)){self.fractions.insert(id,fractions);}}
 pub fn update_wall(&mut self,id:u32,local_liquid:Bands,fill:f64,gas_temp:f64,gas_present:bool,heater:Option<f64>,dt:f64){
  let f=self.fractions.get(&id).copied().unwrap_or_else(||std::array::from_fn(|i|i as f64/(BANDS-1) as f64));
  let wet=std::array::from_fn(|i|fill>0.00001&&f[i]<=fill);
  let medium=std::array::from_fn(|i|{if !wet[i]{gas_temp}else{let p=(f[i]/fill*BANDS as f64-0.5).clamp(0.,(BANDS-1) as f64);let lo=p.floor() as usize;let hi=(lo+1).min(BANDS-1);local_liquid[lo]+(local_liquid[hi]-local_liquid[lo])*(p-lo as f64)}});
  self.walls.insert(id,wall_step(self.wall(id),medium,wet,gas_present,dt));
  self.plates.insert(id,relax(self.plate(id),heater.unwrap_or(ROOM_C),dt,7.));
 }
 pub fn update_hose(&mut self,key:LinkKey,inlet:f64,rate:f64,gas:bool,length_m:f64,open:bool,dt:f64)->Bands{
  let flowing=open&&rate.abs()>1e-8&&length_m>0.;
  let h=if gas{H_GAS}else{H_LIQUID};
  let cp=rate.abs()*if gas{GAS_CP_J_PER_MMOL}else{WATER_CP_J_PER_ML};
  let mut path=flowing_profile(inlet,if flowing{cp}else{0.},ROOM_C,length_m,0.0025,h,H_AIR);
  if rate<0.{path.reverse();}
  self.hoses.insert(key,line_wall(self.hose(key),path,ROOM_C,h,H_AIR,flowing,dt));
  path
 }
 pub fn update_condenser(&mut self,id:u32,inlet:f64,rate_mmol:f64,from_left:bool,coolant:Option<f64>,dt:f64){
  let sink=coolant.unwrap_or(ROOM_C);
  let flowing=rate_mmol>1e-8;
  let mut medium=flowing_profile(inlet,rate_mmol.max(0.)*GAS_CP_J_PER_MMOL,sink,0.14,0.003,H_GAS,H_COOLANT);
  if !from_left{medium.reverse();}
  let ext=if coolant.is_some(){H_COOLANT}else{H_AIR};
  self.walls.insert(id,line_wall(self.wall(id),medium,sink,H_GAS,ext,flowing,dt));
 }
 pub fn retain(&mut self,ids:&[u32],keys:&[LinkKey]){
  self.walls.retain(|id,_|ids.contains(id));self.plates.retain(|id,_|ids.contains(id));self.fractions.retain(|id,_|ids.contains(id));self.hoses.retain(|key,_|keys.contains(key));
 }
}
/// Conservative admission gate for a passive, unprimed small gravity drain.
/// No uphill/siphon flow is assumed. The inventory remains at the source if blocked.
pub fn gravity_rate_ml_s(head_m:f64,route_ok:bool)->f64{
 if !head_m.is_finite()||!route_ok||head_m<=0.{return 0.;}
 // Torricelli discharge with an explicit nominal bore and illustrative Cd=0.6.
 (0.6*std::f64::consts::PI*0.0025_f64.powi(2)*(2.*9.80665*head_m).sqrt()*1e6).min(20.)
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn wall_lags_hot_liquid_and_cools(){let hot=[80.;BANDS];let wet=[true;BANDS];let first=wall_step(ambient_bands(),hot,wet,true,1.);assert!(first[0]>25.&&first[0]<80.);let cooled=wall_step(first,[25.;BANDS],[false;BANDS],false,6000.);assert!((cooled[0]-25.).abs()<1e-6);}
 #[test]fn wall_respects_local_liquid_and_empty_headspace(){let mut m=SurfaceModel::default();m.update_wall(0,[65.,60.,50.,45.,40.,35.,30.,25.],0.5,25.,false,None,20.);let w=m.wall(0);assert!(w[0]>w[2]&&w[2]>w[7]);assert_eq!(w[7],25.);}
 #[test]fn condenser_gradient_only_with_flow_and_reverses(){let mut m=SurfaceModel::default();m.update_condenser(0,80.,2.,true,Some(15.),200.);let p=m.wall(0);assert!(p[0]>p[7]&&p[7]>=15.);m.update_condenser(0,80.,0.,true,None,6000.);assert!(m.wall(0).iter().all(|x|(x-25.).abs()<1e-6));m.update_condenser(0,80.,2.,false,Some(15.),200.);assert!(m.wall(0)[7]>m.wall(0)[0]);}
 #[test]fn hoses_track_real_direction_and_no_flow(){let mut m=SurfaceModel::default();let key=(0,0,1,1);m.update_hose(key,80.,-2.,true,0.2,true,200.);assert!(m.hose(key)[7]>m.hose(key)[0]);m.update_hose(key,80.,0.,true,0.2,true,6000.);assert!((m.hose(key)[7]-25.).abs()<1e-6);}
 #[test]fn gravity_requires_downhill(){assert!(gravity_rate_ml_s(0.02,true)>0.);assert_eq!(gravity_rate_ml_s(-0.02,true),0.);assert_eq!(gravity_rate_ml_s(0.02,false),0.);}
}
