//! Registry-defined dilute educational fluorescence; no radiometric calibration.
use crate::substance_registry::Substance;
#[derive(Clone, Copy, Debug)]
pub struct Profile {pub excitation:f64,pub emission:f64,pub width:f64,pub yield_ref:f64,pub dim:f64,pub pka:Option<f64>,pub pka_upper:Option<f64>}
impl Profile {
 pub fn from_substance(s:&Substance)->Option<Self>{
  let get=|k|s.properties.get(k).map(|p|p.value);
  Some(Self{excitation:get("fluorescence_excitation_nm")?,emission:get("fluorescence_emission_nm")?,width:get("fluorescence_excitation_width_nm")?,yield_ref:get("fluorescence_yield")?,dim:get("fluorescence_dim_relative_yield").unwrap_or(1.),pka:get("fluorescence_pka"),pka_upper:get("fluorescence_pka_upper")})
 }
 /// Neutral, singly and doubly protonated ground-state fractions.
 pub fn forms(self,ph:f64)->[f64;3]{
  match (self.pka,self.pka_upper){
   (Some(a),Some(b))=>{let q=10f64.powf(b-ph);let r=q*10f64.powf(a-ph);let z=1.+q+r;[1./z,q/z,r/z]},
   (Some(a),None)=>{let q=10f64.powf(a-ph);[1./(1.+q),q/(1.+q),0.]},
   _=>[1.,0.,0.]
  }
 }
 pub fn charge(self,ph:f64)->f64{let f=self.forms(ph);f[1]+2.*f[2]}
 pub fn intensity(self,ph:f64,concentration_mol_l:f64,wavelength:f64)->f64{
  if !ph.is_finite() || !wavelength.is_finite() || !concentration_mol_l.is_finite() || concentration_mol_l<=0.{return 0.;}
  let f=self.forms(ph);let bright=if self.pka_upper.is_some(){f[2]}else if self.pka.is_some(){f[1]}else{1.};
  let qe=self.yield_ref*(self.dim+(1.-self.dim)*bright);
  // Bounded educational exposure mapping, not an extinction coefficient.
  let concentration=1.-(-concentration_mol_l/0.000015).exp();
  let spectral=(-0.5*((wavelength-self.excitation)/self.width).powi(2)).exp();
  concentration*qe*spectral
 }
 /// Approximate display RGB of a narrow visible spectral band.
 pub fn color(self)->[f64;3]{let w=self.emission;let c=if w<440.{[(440.-w)/60.,0.,1.]}else if w<490.{[0.,(w-440.)/50.,1.]}else if w<510.{[0.,1.,(510.-w)/20.]}else if w<580.{[(w-510.)/70.,1.,0.]}else if w<645.{[1.,(645.-w)/65.,0.]}else{[1.,0.,0.]};c.map(|x|x.clamp(0.,1.))}
}
/// The registry is immutable, so chemistry can discover fluorescent bases
/// without scanning all substance records for every local pH solve.
pub fn registered_profiles()->&'static Vec<(&'static str,Profile)>{
 static CACHE:std::sync::OnceLock<Vec<(&'static str,Profile)>>=std::sync::OnceLock::new();
 CACHE.get_or_init(||crate::substance_registry::registry().ok().map(|r|r.substances().iter().filter_map(|s|Profile::from_substance(s).map(|p|(s.name.as_str(),p))).collect()).unwrap_or_default())
}
#[cfg(test)]mod tests{use super::*;#[test]fn acidic_response_is_bright_and_uv_specific(){let reg=crate::substance_registry::registry().unwrap();let p=Profile::from_substance(reg.by_name("Quinine").unwrap()).unwrap();let a=p.intensity(3.,0.00002,365.);let b=p.intensity(7.,0.00002,365.);assert!(a>b*8.);assert!(a>p.intensity(3.,0.00002,590.)*100.);assert_eq!(p.intensity(3.,0.,365.),0.);assert!((p.forms(4.33).iter().sum::<f64>()-1.).abs()<1e-10);assert!(p.color()[2]>p.color()[0]);}}
