//! Reduced-order warm-air impingement experiment: excess sensible energy in
//! an open 5^3 air cube and a thin 9^2 stainless sheet, SI units.
//! Finite-volume donor transport and bounded pair exchanges, no CFD or calibration.
pub const N:usize=5;
pub const P:usize=9;
pub const SIDE:f64=0.10;
pub const FOIL_SIDE:f64=0.072;
pub const AMBIENT:f64=25.;
pub const SOURCE_TEMP:f64=200.;
pub const FLOW_M3_S:f64=0.000020; // prescribed low-pressure educational source
const DX:f64=SIDE/N as f64;
const CELL_VOL:f64=DX*DX*DX;
const AIR_CAP_V:f64=1.18*1005.;
const GAS_CAP:f64=AIR_CAP_V*CELL_VOL;
const FD:f64=FOIL_SIDE/P as f64;
const F_AREA:f64=FD*FD;
const THICK:f64=0.00005;
const FOIL_CAP:f64=7900.*500.*THICK*F_AREA;
const K_FOIL:f64=15.;
const K_AIR_EFFECTIVE:f64=8e-5; // stated mixing closure (m²/s), not measured
const H_JET:f64=25.; // effective convection assumption, W/(m² K), not a fit
const H_AMBIENT:f64=9.; // lumped convection/radiation to room, two faces
const MAX_DT:f64=0.02;
const WALL_CAP:f64=15.0; // 18 g borosilicate equivalent, 830 J/kg/K
const WALL_UA:f64=0.055; // effective wall-to-air conductance W/K
const WALL_LOSS:f64=0.12; // wall-to-room lumped conductance W/K
#[derive(Clone,Debug)]
pub struct JetFoil{
 pub gas:[f64;N*N*N],
 pub foil:[f64;P*P],
 pub source_on:bool,
 pub pump_power:f64,
 pub direction:f64,
 pub heater_target:Option<f64>,
 pub flow_allowed:bool,
 pub wall_j:f64,
 pub jet_input_j:f64,
 pub outlet_c:f64,
 pub actual_flow:f64,
 pub plate:[f64;3], // x,y,z relative to nozzle at bottom center (m)
 pub input_j:f64,
 pub exhaust_j:f64,
 pub room_j:f64,
 pub into_foil_j:f64,
 pub last_plate_w:f64,
}
impl Default for JetFoil{
 fn default()->Self{Self{gas:[0.;N*N*N],foil:[0.;P*P],source_on:false,pump_power:1.,direction:1.,heater_target:None,flow_allowed:true,wall_j:0.,jet_input_j:0.,outlet_c:AMBIENT,actual_flow:0.,plate:[0.,0.07,0.],input_j:0.,exhaust_j:0.,room_j:0.,into_foil_j:0.,last_plate_w:0.}}
}
fn gas_index(x:usize,y:usize,z:usize)->usize{x+N*(y+N*z)}
fn inside(i:isize)->bool {i>=0 && i<N as isize}
/// Exact two finite heat capacities coupled by a conductance over dt.
fn exchange(a:f64,b:f64,ca:f64,cb:f64,g:f64,dt:f64)->f64{
 (a/ca-b/cb)*(-(-dt*g*(1./ca+1./cb)).exp_m1())/(1./ca+1./cb)
}
impl JetFoil{
 pub fn move_plate(&mut self,x:f64,y:f64,z:f64){
  if [x,y,z].iter().all(|v|v.is_finite()){self.plate=[x.clamp(-0.3,0.3),y.clamp(-0.3,0.3),z.clamp(-0.3,0.3)];}
 }
 pub fn temperatures(&self)->[f64;P*P]{std::array::from_fn(|i|AMBIENT+self.foil[i]/FOIL_CAP)}
 pub fn gas_temperatures(&self)->[f64;N*N*N]{std::array::from_fn(|i|AMBIENT+self.gas[i]/GAS_CAP)}
 pub fn wall_c(&self)->f64{AMBIENT+self.wall_j/WALL_CAP}
 pub fn set_pump(&mut self,on:bool,direction:f64,power:f64){self.source_on=on;self.direction=if direction<0.{-1.}else{1.};self.pump_power=if power.is_finite(){power.clamp(0.,1.)}else{0.};}
 pub fn stored_j(&self)->f64{self.wall_j+self.gas.iter().sum::<f64>()+self.foil.iter().sum::<f64>()}
 pub fn balance_j(&self)->f64{self.input_j-self.exhaust_j-self.room_j-self.stored_j()}
 pub fn step(&mut self,dt:f64){
  if !dt.is_finite()||dt<=0.{return;}
  let dt=dt.min(2.);
  let steps=(dt/MAX_DT).ceil() as usize;
  let sub=dt/steps as f64;let before=self.into_foil_j;
  for _ in 0..steps{self.substep(sub);}
  self.last_plate_w=(self.into_foil_j-before)/dt;
 }
 fn substep(&mut self,dt:f64){
  // Wall heat is paid for by a bounded electric regulator; gas gains
  // precisely the sensible energy that the finite wall loses.
  if let Some(target)=self.heater_target{
   let target=target.clamp(AMBIENT,SOURCE_TEMP);
   let desired=((target-self.wall_c())*1.1).clamp(0.,80.);
   let q=(desired*dt).min(((target-AMBIENT)*WALL_CAP-self.wall_j).max(0.));
   self.wall_j+=q;self.input_j+=q;
  }
  let loss=self.wall_j*(-(-WALL_LOSS*dt/WALL_CAP).exp_m1());
  self.wall_j-=loss;self.room_j+=loss;
  let volume=if self.source_on&&self.flow_allowed{FLOW_M3_S*self.pump_power}else{0.};
  self.actual_flow=volume*self.direction;
  let cp_flow=volume*AIR_CAP_V;
  // Constant-wall temperature heat exchanger effectiveness,
  // then wall energy debit (bounded by finite stored sensible heat).
  let stream_j=if cp_flow>0.{(cp_flow*(self.wall_c()-AMBIENT)*(-(-WALL_UA/cp_flow).exp_m1())*dt).min(self.wall_j)}else{0.};
  self.wall_j-=stream_j;
  self.outlet_c=if cp_flow>0.{AMBIENT+stream_j/(cp_flow*dt)}else{AMBIENT};
  let flow=if self.direction>0.{volume}else{0.};
  let source_j=if self.direction>0.{stream_j}else{self.exhaust_j+=stream_j;0.};
  self.jet_input_j+=source_j;
  let a=flow*dt/CELL_VOL;let d=K_AIR_EFFECTIVE*dt/(DX*DX);
  // Upward effective plume flow; slower away from its center. The side
  // room air is a zero-excess reservoir. This transports energy, not mass.
  let mut next=[0.;N*N*N];
  let mut exhausted=0.;
  for z in 0..N{for y in 0..N{for x in 0..N{
   let i=gas_index(x,y,z);
   let r2=(x as f64-2.).powi(2)+(z as f64-2.).powi(2);
   let q=self.gas[i]*a*(-0.55*r2).exp();
   next[i]+=self.gas[i]-q;
   if y+1<N{next[gas_index(x,y+1,z)]+=q;}else{exhausted+=q;}
  }}}
  next[gas_index(N/2,0,N/2)]+=source_j;
  self.gas.fill(0.);
  for z in 0..N{for y in 0..N{for x in 0..N{
   let i=gas_index(x,y,z);
   let q=next[i]*d;
   self.gas[i]+=next[i]-6.*q;
   for (xx,yy,zz) in [(x as isize-1,y as isize,z as isize),(x as isize+1,y as isize,z as isize),(x as isize,y as isize-1,z as isize),(x as isize,y as isize+1,z as isize),(x as isize,y as isize,z as isize-1),(x as isize,y as isize,z as isize+1)]{
    if inside(xx)&&inside(yy)&&inside(zz){self.gas[gas_index(xx as usize,yy as usize,zz as usize)]+=q;}else{exhausted+=q;}
   }
  }}}
  self.exhaust_j+=exhausted;
  // Intersect foil cell centers with the local air cube. Only contact
  // cells exchange; leaving the cube disables coupling. The gas passing
  // plane is interpreted as downstream lateral exhaust, no obstacle CFD.
  let yy=(self.plate[1]/DX).floor() as isize;
  if inside(yy){
   for z in 0..P{for x in 0..P{
    let xx=((self.plate[0]+(x as f64+0.5)*FD-FOIL_SIDE*0.5+SIDE*0.5)/DX).floor() as isize;
    let zz=((self.plate[2]+(z as f64+0.5)*FD-FOIL_SIDE*0.5+SIDE*0.5)/DX).floor() as isize;
    if inside(xx)&&inside(zz){
     let a=gas_index(xx as usize,yy as usize,zz as usize);let b=x+P*z;
     let flux=exchange(self.gas[a],self.foil[b],GAS_CAP,FOIL_CAP,H_JET*F_AREA,dt);
     self.gas[a]-=flux;self.foil[b]+=flux;self.into_foil_j+=flux;
    }
   }}
  }
  // Square cells: k*t*edge/distance = k*t. Pairwise conservation.
  let g=K_FOIL*THICK;
  for z in 0..P{for x in 0..P{
   let i=x+P*z;
   for j in [if x+1<P{Some(i+1)}else{None},if z+1<P{Some(i+P)}else{None}].into_iter().flatten(){
    let q=exchange(self.foil[i],self.foil[j],FOIL_CAP,FOIL_CAP,g,dt);
    self.foil[i]-=q;self.foil[j]+=q;
   }
  }}
  let decay=(-H_AMBIENT*F_AREA*dt/FOIL_CAP).exp();
  for t in &mut self.foil{let q=*t*(1.-decay);*t-=q;self.room_j+=q;}
 }
}
#[cfg(test)]
mod tests{
 use super::*;
 fn run(m:&mut JetFoil,dt:f64,seconds:f64){for _ in 0..(seconds/dt).round() as usize{m.step(dt);}}
 #[test]fn idle_is_ambient(){let mut m=JetFoil::default();run(&mut m,0.1,10.);assert_eq!(m.stored_j(),0.);assert_eq!(m.input_j,0.);}
 #[test]fn heat_then_cool_and_conserve(){let mut m=JetFoil::default();m.source_on=true;m.heater_target=Some(110.);run(&mut m,0.1,15.);let t=m.temperatures();assert!(t[40]>t[0]+0.1,"{t:?}");assert!(t[40]>AMBIENT+1.);assert!(t[39]>AMBIENT);assert!(t.iter().all(|&x|x>=AMBIENT&&x<=SOURCE_TEMP));assert!(m.balance_j().abs()<1e-8);let previous=m.foil.iter().sum::<f64>();m.source_on=false;m.heater_target=None;run(&mut m,0.1,100.);assert!(m.foil.iter().sum::<f64>()<previous);assert!(m.balance_j().abs()<1e-8);}
 #[test]fn high_target_is_bounded_conservative_and_has_gradient(){
  let mut m=JetFoil::default();m.source_on=true;m.heater_target=Some(200.);run(&mut m,0.1,100.);
  let t=m.temperatures();assert!(m.wall_c()>120.&&m.wall_c()<=SOURCE_TEMP);assert!(m.outlet_c<m.wall_c()&&m.outlet_c>AMBIENT);
  assert!(t[40]>t[0]+1.&&t[40]>AMBIENT);assert!(t.iter().chain(m.gas_temperatures().iter()).all(|&x|x>=AMBIENT&&x<=SOURCE_TEMP+1e-6));
  assert!(m.balance_j().abs()<1e-7);assert!(m.input_j<=8000.+1e-8);
 }
 #[test]fn move_outside_and_return(){let mut m=JetFoil::default();m.source_on=true;m.heater_target=Some(110.);m.move_plate(0.2,0.07,0.);run(&mut m,0.1,15.);assert_eq!(m.into_foil_j,0.);assert!(m.gas.iter().sum::<f64>()>0.);m.move_plate(0.,0.07,0.);run(&mut m,0.1,10.);assert!(m.into_foil_j>0.);assert!(m.balance_j().abs()<1e-8);}
 #[test]fn timestep_refinement_and_source_budget(){let mut a=JetFoil::default();a.source_on=true;a.heater_target=Some(110.);let mut b=a.clone();run(&mut a,0.1,15.);run(&mut b,0.01,15.);assert!((a.temperatures()[40]-b.temperatures()[40]).abs()<0.2);assert!(a.input_j<=15.*80.+1e-8);assert!(a.jet_input_j<a.input_j);assert!(a.foil.iter().sum::<f64>()<a.input_j);}
 #[test]fn pump_and_heater_are_both_required_and_suction_is_not_upward(){
 let mut m=JetFoil::default();m.set_pump(true,1.,1.);run(&mut m,0.1,10.);assert_eq!(m.stored_j(),0.);
 m.set_pump(false,1.,1.);m.heater_target=Some(110.);run(&mut m,0.1,20.);assert!(m.wall_c()>AMBIENT);assert_eq!(m.jet_input_j,0.);
 m.set_pump(true,-1.,1.);run(&mut m,0.1,10.);assert!(m.actual_flow<0.);assert_eq!(m.jet_input_j,0.);assert_eq!(m.into_foil_j,0.);
 m.set_pump(true,1.,0.5);run(&mut m,0.1,15.);assert!(m.actual_flow>0.);assert!(m.into_foil_j>0.);assert!(m.balance_j().abs()<1e-7);
 }
}
