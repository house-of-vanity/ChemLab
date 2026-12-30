//! Equal-volume 8-slab sensible-heat finite volume approximation.
//! Room-temperature water reference: IAPWS SR6-08(2011), 0.1 MPa;
//! NIST reference correlations doi:10.1063/1.3043575 Table 8 at 298.15 K:
//! conductivity 0.607198237 W/m/K; cp 4181.44618 J/kg/K; rho ~997 kg/m³.
//! The constant water-equivalent heat capacity is a declared sensible proxy throughout the virtual range, including high-temperature water; it is not a temperature-dependent enthalpy model.
//! No resolved buoyancy flow, heat losses or reaction enthalpy. Water and the bounded dilute aqueous limit have a bounded latent debit when boiling; other matrices retain the sensible proxy.
//! The existing external thermostat is a sensible-energy boundary reservoir.
pub const N:usize=8;
const CP_VOL:f64=997.*4181.44618;
const K:f64=0.607198237;
const ALPHA:f64=K/CP_VOL;
#[derive(Clone,Debug)]
pub struct ThermalColumn{
    pub temperatures:[f64;N],
    pub flux_w:[f64;N-1], // signed upward through internal faces
    pub boundary_j:f64, // cumulative net sensible heat from thermostat
    pub volume_ml:f64,
}
impl Default for ThermalColumn{
 fn default()->Self{Self{temperatures:[25.;N],flux_w:[0.;N-1],boundary_j:0.,volume_ml:0.}}
}
impl ThermalColumn{
 pub fn mean(&self)->f64{self.temperatures.iter().sum::<f64>()/N as f64}
 pub fn sensible_j(&self)->f64{self.volume_ml*1e-6*CP_VOL*self.mean()}
 /// Liquid additions are treated as instant equal-volume mixing of the
 /// incoming sensible heat into each slab; removal samples all slabs uniformly.
 /// This matches the bulk inventory transfer closure.
 pub fn resize(&mut self,volume_ml:f64,incoming_c:f64){
  let new=volume_ml.max(0.);
  if new<=1e-9||self.volume_ml<=1e-9 {self.temperatures=[incoming_c;N];}
  else if new>self.volume_ml{
   let frac=self.volume_ml/new;
   for t in &mut self.temperatures{*t=*t*frac+incoming_c*(1.-frac);}
  }
  self.volume_ml=new;
 }
 /// Available sensible energy above the current saturation temperature.
 /// This is a reduced liquid-energy reservoir, not a pressure vessel model.
 pub fn superheat_j(&self,saturation_c:f64)->f64{
  let capacity=self.volume_ml*1e-6*CP_VOL/N as f64;
  self.temperatures.iter().map(|t|(t-saturation_c).max(0.)*capacity).sum()
 }
 /// Remove no more energy than superheat can supply, sharing the debit
 /// across the hot slabs. Cool slabs are not driven below saturation.
 pub fn debit_phase_heat(&mut self,joules:f64,saturation_c:f64)->f64{
  let available=self.superheat_j(saturation_c);
  if available<=1e-12||joules<=0.{return 0.;}
  let frac=(joules/available).clamp(0.,1.);
  for t in &mut self.temperatures{*t-=(*t-saturation_c).max(0.)*frac;}
  available*frac
 }
 pub fn step(&mut self,dt:f64,area:f64,target:Option<f64>,mixing:f64){
  self.flux_w=[0.;N-1];
  if self.volume_ml<0.05||dt<=0.{return;}
  let volume=self.volume_ml*1e-6;
  // Equal-volume effective slab thickness; geometry is approximate when curved.
  let height=(volume/area.max(1e-6)).max(0.003);
  let dy=height/N as f64;
  let capacity=volume*CP_VOL/N as f64;
  // Effective turbulent enhancement is a bounded educational closure, NOT
  // a measured material property. Only unstable warm-below-cold gradients
  // induce buoyant exchange; stirring/turnover is the existing motion proxy.
  let dt=dt.min(2.);
  let max_alpha=ALPHA+2e-4*mixing.clamp(0.,1.)+6e-5;
  let steps=((dt*max_alpha/(dy*dy)/0.24).ceil() as usize).max((dt/0.12).ceil() as usize).clamp(1,4096);
  let h=dt/steps as f64;
  for _ in 0..steps{
   if let Some(t)=target{
    // Bounded first-order contact thermostat directly on the bottom slab.
    let before=self.temperatures[0];
    let max_delta=250.*h/capacity; // illustrative 250 W regulator bound, not a burner calibration
    self.temperatures[0]+=((t-before)*(-(-h/2.).exp_m1())).clamp(-max_delta,max_delta);
    self.boundary_j+=(self.temperatures[0]-before)*capacity;
   }
   let old=self.temperatures;
   let mut delta=[0.;N];
   for i in 0..N-1{
    let grad=old[i]-old[i+1];
    let buoyancy=6e-5*(grad.max(0.)/8.).clamp(0.,1.);
    let alpha=ALPHA+2e-4*mixing.clamp(0.,1.)+buoyancy;
    let transfer=(alpha*h/(dy*dy)).min(0.24)*grad;
    delta[i]-=transfer;delta[i+1]+=transfer;
    self.flux_w[i]+=transfer*capacity/dt;
   }
   for i in 0..N{self.temperatures[i]+=delta[i];}
  }
 }
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn uniform_without_boundary(){let mut c=ThermalColumn::default();c.resize(100.,25.);c.step(2.,0.004,None,1.);assert_eq!(c.temperatures,[25.;N]);assert_eq!(c.boundary_j,0.);}
 #[test]fn bottom_first_conserves_sensible_heat_and_no_overshoot(){
  let mut c=ThermalColumn::default();c.resize(100.,25.);let e=c.sensible_j();let mut last=c.mean();
  for _ in 0..100{c.step(0.1,0.004,Some(80.),0.);assert!(c.mean()>=last-1e-10);last=c.mean();assert!(c.temperatures.iter().all(|t|*t>=25.&&*t<=80.));}
  assert!(c.temperatures[0]>c.temperatures[7]+1.);assert!(c.flux_w[0]>0.);
  assert!((c.sensible_j()-e-c.boundary_j).abs()<1e-7);assert!(c.boundary_j<=2500.000001);
  let e=c.sensible_j();c.step(1.,0.004,None,1.);assert!((c.sensible_j()-e).abs()<1e-7);
 }
 #[test]fn stir_and_refinement(){
  let mut a=ThermalColumn::default();a.resize(200.,25.);let mut b=a.clone();let mut fine=a.clone();
  for _ in 0..100{a.step(0.1,0.004,Some(80.),0.);b.step(0.1,0.004,Some(80.),1.);}
  for _ in 0..200{fine.step(0.05,0.004,Some(80.),0.);}
  assert!(b.temperatures[7]>a.temperatures[7]);assert!((fine.mean()-a.mean()).abs()<0.4);
 }
 #[test]fn addition_and_removal_ledger(){let mut c=ThermalColumn::default();c.resize(100.,25.);c.step(2.,0.004,Some(80.),0.);let e=c.sensible_j();c.resize(120.,10.);assert!((c.sensible_j()-e-20e-6*CP_VOL*10.).abs()<1e-7);let e=c.sensible_j();c.resize(60.,10.);assert!((c.sensible_j()-e*0.5).abs()<1e-7);}
}
