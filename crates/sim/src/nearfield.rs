 //! A tiny, open diagnostic cube around an atmospheric vent. Baseline air
 //! is fixed at a stated reference; only emitted excess species are advected
 //! and diffused. Escaped tracer is accounted separately and never returned
 //! to the authoritative vessel or environmental boundary ledger.
use std::collections::BTreeMap;
use crate::atmosphere::{DRY_AIR_MOLE_FRACTIONS,IDEAL_GAS_R_J_MOL_K};
pub const N:usize=5;
pub const CELLS:usize=N*N*N;
pub const SIDE_M:f64=0.10;
pub const REFERENCE_KPA:f64=crate::atmosphere::AIR_REFERENCE_PRESSURE_PA/1000.;
pub const REFERENCE_TEMP_K:f64=crate::atmosphere::AIR_REFERENCE_TEMP_C+273.15;
const WATER_VAPOR_KPA:f64=crate::atmosphere::AIR_REFERENCE_WATER_VAPOR_PA/1000.;
const CELL_M3:f64=(SIDE_M/N as f64)*(SIDE_M/N as f64)*(SIDE_M/N as f64);
const DX:f64=SIDE_M/N as f64;
/// Representative gas-phase diffusivity in air at room conditions; no
/// species-resolved convection or calibration is implied.
const D_M2_S:f64=2.0e-5;
#[derive(Clone,Debug,Default)]
pub struct NearField{
 pub excess:BTreeMap<String,Vec<f64>>,
 pub emitted:BTreeMap<String,f64>,
 pub escaped:BTreeMap<String,f64>,
}
impl NearField{
 pub fn source()->usize { N/2+N*N*(N/2) }
 pub fn cell_reference_mmol()->f64{REFERENCE_KPA*CELL_M3*1e6/(IDEAL_GAS_R_J_MOL_K*REFERENCE_TEMP_K)}
 pub fn background()->BTreeMap<String,f64>{
 let mut out=BTreeMap::new();let total=Self::cell_reference_mmol();let water=WATER_VAPOR_KPA/REFERENCE_KPA;
 for (name,f) in crate::atmosphere::AIR_COMPONENT_NAMES.into_iter().zip(DRY_AIR_MOLE_FRACTIONS){
 out.insert(name.to_string(),total*(1.-water)*f);
 }
 out.insert("Water".into(),total*water);out
 }
 pub fn active(&self)->bool{!self.excess.is_empty()}
 pub fn total(&self,name:&str)->f64{self.excess.get(name).map_or(0.,|c|c.iter().sum())}
 pub fn cell_excess(&self,index:usize)->f64{
 if index>=CELLS{return 0.;}self.excess.values().map(|f|f[index]).sum()
 }
 /// Fractions normalized to a reference cell amount at the fixed background
 /// pressure/temperature; the excess tracer ledger itself is preserved.
 pub fn cell_reference_composition(&self,index:usize)->BTreeMap<String,f64>{
 if index>=CELLS{return BTreeMap::new();}
 let mut out=Self::background();
 for(s,c)in &self.excess{*out.entry(s.clone()).or_default()+=c[index];}
 let sum=out.values().sum::<f64>();let ref_mmol=Self::cell_reference_mmol();
 if sum>0.{for q in out.values_mut(){*q*=ref_mmol/sum;}}out
 }
 /// Signed ambient flow rates (positive into the vessel, negative emitted).
 /// Outflow alone creates excess tracer. Inflow stays fixed baseline air.
 pub fn advance(&mut self,dt:f64,rates:&BTreeMap<String,f64>){
 if !dt.is_finite()||dt<=0.{return;}let dt=dt.min(2.);
 let outgoing=rates.values().filter(|x|x.is_finite()&&**x<0.).map(|q|-q).sum::<f64>();
 if outgoing<=0.&&!self.active(){return;}
 let q_ref_m3_s=outgoing*IDEAL_GAS_R_J_MOL_K*REFERENCE_TEMP_K/REFERENCE_KPA*1e-6;
 // Bounded work even for a sudden strong outlet pulse. The exponential
 // upwind exchange per substep cannot remove more than a cell contains.
 let steps=((D_M2_S*dt/(DX*DX)/0.12).max(q_ref_m3_s*dt/CELL_M3/0.8).ceil() as usize).clamp(1,12);
 let sub=dt/steps as f64;
 let diffusion=(D_M2_S*sub/(DX*DX)).min(0.14);
 let advection=-(-q_ref_m3_s*sub/CELL_M3).exp_m1();
 for (name,&rate) in rates{
 if rate.is_finite()&&rate<0. {
 *self.emitted.entry(name.clone()).or_default()+=-rate*dt;
 self.excess.entry(name.clone()).or_insert_with(||vec![0.;CELLS]);
 }
 }
 for _ in 0..steps{
 for (name,field) in &mut self.excess {
 let out_rate=-rates.get(name).copied().unwrap_or(0.).min(0.);
 if out_rate.is_finite(){field[Self::source()]+=out_rate*sub;}
 // Conservative donor-cell advection in the outward (+Y) direction;
 // the top boundary escapes this tiny grid.
 let mut advected=vec![0.;CELLS];let mut escaped=0.;
 for z in 0..N{for y in 0..N{for x in 0..N{
 let i=x+N*(y+N*z);let q=field[i];let moved=q*advection;
 advected[i]+=q-moved;if y+1<N{advected[i+N]+=moved;}else{escaped+=moved;}
 }}}
 // Conservative fractional donor transport on every face, including
 // open boundaries. Nonnegative by construction since 6*d <= 0.84.
 let mut next=vec![0.;CELLS];
 for z in 0..N{for y in 0..N{for x in 0..N{
 let i=x+N*(y+N*z);let q=advected[i];let moved=q*diffusion;
 next[i]+=q-6.*moved;
 for (a,b,c) in [(x as isize-1,y as isize,z as isize),(x as isize+1,y as isize,z as isize),(x as isize,y as isize-1,z as isize),(x as isize,y as isize+1,z as isize),(x as isize,y as isize,z as isize-1),(x as isize,y as isize,z as isize+1)]{
 if a>=0&&a<N as isize&&b>=0&&b<N as isize&&c>=0&&c<N as isize{next[a as usize+N*(b as usize+N*c as usize)]+=moved;}else{escaped+=moved;}
 }
 }}}
 *field=next;
 *self.escaped.entry(name.clone()).or_default()+=escaped;
 }
 }
 // Any insignificant residual is explicitly moved to the escape ledger.
 let gone:Vec<_>=self.excess.iter().filter(|(_,f)|f.iter().sum::<f64>()<1e-12).map(|(s,_)|s.clone()).collect();
 for name in gone{if let Some(f)=self.excess.remove(&name){*self.escaped.entry(name).or_default()+=f.iter().sum::<f64>();}}
 }
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn diagnostic_conserves_only_emitted_excess_and_has_fixed_reference(){
 let mut f=NearField::default();let mut rates=BTreeMap::new();rates.insert("Carbon dioxide".into(),-0.2);rates.insert("Oxygen".into(),0.1);
 f.advance(0.2,&rates);assert!(f.total("Carbon dioxide")>0.);assert_eq!(f.total("Oxygen"),0.);
 for _ in 0..50{f.advance(0.2,&BTreeMap::new());}
 let source=f.emitted["Carbon dioxide"];let escaped=f.escaped["Carbon dioxide"];
 assert!((source-f.total("Carbon dioxide")-escaped).abs()<1e-12);assert!(escaped>0.);
 for i in 0..CELLS{let c=f.cell_reference_composition(i);assert!((c.values().sum::<f64>()-NearField::cell_reference_mmol()).abs()<1e-12);}
 }
 #[test]fn high_flow_is_bounded_nonnegative_and_conservative(){
 let mut f=NearField::default();let rates=BTreeMap::from([("Water".to_string(),-100.)]);
 f.advance(2.,&rates);assert!(f.excess.values().flatten().all(|q|q.is_finite()&&*q>=0.));
 assert!((f.emitted["Water"]-f.total("Water")-f.escaped["Water"]).abs()<1e-9);
 assert!(f.escaped["Water"]>100.);
 }
}
