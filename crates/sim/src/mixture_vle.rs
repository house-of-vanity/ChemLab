//! Finite ideal vapor/liquid split for a small, explicitly registered benign mixture.
//! NRTL for explicitly fitted binary pairs; no universal mixture, latent heat or energy duty claimed.
//! Bulk gas shares pressure; column stage capacities are integrated externally.
//! PG pure saturation: NIST WebBook Stull (1947), 318.7..461.4 K,
//! https://webbook.nist.gov/cgi/cbook.cgi?ID=C57556&Mask=4&Type=ANTOINE&Units=SI
//! Below range, log(P)-1/T interpolation to the ATSDR 293.15 K reference
//! (0.07 mmHg); below that point extrapolate the same slope only in Sandbox
//! 5..20 C domain, explicitly approximate. Binary measurements in
//! https://trc.nist.gov/ThermoML/10.1021/je4009014.html use nonideal NRTL;
//! the ideal teaching approximation here is NOT their calibrated model.
const MIN_ANTOINE_K:f64=318.7;
const MAX_ANTOINE_K:f64=461.4;
const PG_ROOM_K:f64=293.15;
const PG_ROOM_KPA:f64=0.07*0.133322368;
fn pg_antoine(k:f64)->f64{100.*10f64.powf(6.07936-2692.187/(k-17.94))}
pub fn pg_psat_kpa(temp_c:f64)->Option<f64>{
 let k=temp_c+273.15;if !k.is_finite()||!(278.15..=MAX_ANTOINE_K).contains(&k){return None;}
 if k>=MIN_ANTOINE_K{return Some(pg_antoine(k));}
 let fraction=(1./k-1./PG_ROOM_K)/(1./MIN_ANTOINE_K-1./PG_ROOM_K);
 Some((PG_ROOM_KPA.ln()+fraction*(pg_antoine(MIN_ANTOINE_K).ln()-PG_ROOM_KPA.ln())).exp())
}
/// Pure liquid saturation data: NIST Chemistry WebBook SRD 69 Antoine
/// fits; P in bar, T in K. No universal extrapolation to reactive mixtures.
/// https://webbook.nist.gov/cgi/cbook.cgi?ID=C64175&Type=ANTOINE
/// Other references use their respective CAS ID as indexed in the registry.
/// A bounded 15 K end continuation only covers small source gaps.
#[derive(Clone,Debug,nanoserde::DeJson)]
pub struct PureVaporSpec{
 pub name:String,pub method:String,pub status:String,pub source:String,pub segments:Vec<Vec<f64>>,
 pub t_min_k:f64,pub t_max_k:f64,pub continuation_k:f64,pub anchor_k:Option<f64>,pub anchor_kpa:Option<f64>,pub enthalpy_j_mol:Option<f64>,
}
#[derive(Clone,Debug,nanoserde::DeJson)]
pub struct BinaryVleSpec{
 pub components:Vec<String>,pub method:String,pub status:String,pub alpha:Option<f64>,pub coefficients:Vec<f64>,pub reference_temperature_k:Option<f64>,
 pub t_min_k:f64,pub t_max_k:f64,pub p_min_kpa:f64,pub p_max_kpa:f64,pub continuation_k:f64,pub source:String,
}
#[derive(Debug,nanoserde::DeJson)]
pub struct PhaseEquilibria{pub schema_version:u32,pub pure:Vec<PureVaporSpec>,pub pairs:Vec<BinaryVleSpec>}
pub const PHASE_EQUILIBRIA_JSON:&str=include_str!("../data/phase_equilibria.json");
pub fn phase_registry()->Option<&'static PhaseEquilibria>{
 static REG:std::sync::OnceLock<Option<PhaseEquilibria>>=std::sync::OnceLock::new();
 REG.get_or_init(||<PhaseEquilibria as nanoserde::DeJson>::deserialize_json(PHASE_EQUILIBRIA_JSON).ok().filter(|r|r.schema_version==1)).as_ref()
}
pub fn pure_psat_kpa(name:&str,t:f64)->Option<f64>{
 let k=t+273.15;let m=phase_registry()?.pure.iter().find(|m|m.name==name)?;
 if !k.is_finite()||!(m.t_min_k..=m.t_max_k).contains(&k){return None;}
 match m.method.as_str(){
 "iapws"=>Some(crate::sandbox::Vessel::water_vapor_pressure(t)),
 "antoine_anchor"=>pg_psat_kpa(t),
 "clausius_clapeyron"=>Some(m.anchor_kpa?*(-m.enthalpy_j_mol?/8.314462618*(1./k-1./m.anchor_k?)).exp()),
 "antoine"=>{
 let gap=|f:&&Vec<f64>|(f[0]-k).max(k-f[1]).max(0.);
 let f=m.segments.iter().filter(|f|f.len()==5).min_by(|a,b|gap(a).total_cmp(&gap(b)))?;
 if gap(&f)>m.continuation_k{return None;}
 Some(100.*10f64.powf(f[2]-f[3]/(k+f[4])))
 },_=>None}
}
pub fn binary_model(names:[&str;2])->Option<&'static BinaryVleSpec>{
 phase_registry()?.pairs.iter().find(|m|m.components.len()==2&&m.components.iter().any(|s|s==names[0])&&m.components.iter().any(|s|s==names[1])&&names[0]!=names[1])
}
impl BinaryVleSpec{
 pub fn pressure_supported(&self,p:f64)->bool{p.is_finite()&&p>=self.p_min_kpa-0.01&&p<=self.p_max_kpa+1.0}
 pub fn activity_coefficients(&self,names:[&str;2],x:[f64;2],t:f64)->Option<[f64;2]>{
  if self.method=="ideal"{return Some([1.;2]);}
  let k=t+273.15;if self.method!="nrtl"||self.coefficients.len()!=4||!(self.t_min_k-self.continuation_k..=self.t_max_k+self.continuation_k).contains(&k){return None;}
  let alpha=self.alpha?;let ref_k=self.reference_temperature_k?;
  let z=1000.*(1./k.clamp(self.t_min_k,self.t_max_k)-1./ref_k);
  let t12=self.coefficients[0]+self.coefficients[2]*z;let t21=self.coefficients[1]+self.coefficients[3]*z;
  let g12=(-alpha*t12).exp();let g21=(-alpha*t21).exp();
  let reversed=names[0]!=self.components[0];let e=if reversed{x[1]}else{x[0]};let w=1.-e;
  let l1=w*w*(t21*(g21/(e+w*g21)).powi(2)+t12*g12/(w+e*g12).powi(2));
  let l2=e*e*(t12*(g12/(w+e*g12)).powi(2)+t21*g21/(e+w*g21).powi(2));
  Some(if reversed{[l2.exp(),l1.exp()]}else{[l1.exp(),l2.exp()]})
 }
}
/// Modified Raoult equilibrium. No activity model means no mixed-solvent result.
pub fn equilibrium_partial_pressures(names:[&str;2],x:[f64;2],t:f64)->Option<[f64;2]>{
 let m=binary_model(names)?;
 let g=m.activity_coefficients(names,x,t)?;
 Some([x[0]*g[0]*pure_psat_kpa(names[0],t)?,x[1]*g[1]*pure_psat_kpa(names[1],t)?])
}
/// Finite binary split conserving both component inventories. Solve a single
/// scalar composition equation, not an expensive iterative multicomponent flash.
pub fn finite_binary_split(names:[&str;2],total:[f64;2],capacity:[f64;2],t:f64)->Option<([f64;2],[f64;2])>{
 let m=binary_model(names)?;
 if m.method=="ideal"||total.iter().any(|v|*v<=1e-12){return ideal_split(total,capacity);}
 if total.iter().chain(capacity.iter()).any(|x|!x.is_finite()||*x<0.){return None;}
 let calc=|x:f64|->Option<[f64;2]>{let g=m.activity_coefficients(names,[x,1.-x],t)?;Some([x*g[0]*capacity[0],(1.-x)*g[1]*capacity[1]])};
 let mut lo=0.;let mut hi=1.;
 for _ in 0..36{let x=(lo+hi)*0.5;let g=calc(x)?;let f=(total[0]-g[0])*(1.-x)-(total[1]-g[1])*x;if f>0.{lo=x;}else{hi=x;}}
 let x=(lo+hi)*0.5;let gas=calc(x)?;
 if gas.iter().sum::<f64>()>=total.iter().sum::<f64>(){return Some((total,[0.;2]));}
 Some(([gas[0].clamp(0.,total[0]),gas[1].clamp(0.,total[1])],[x,1.-x]))
}
/// Bubble-point and solvent-only vapor mole fraction at specified pressure.
/// This is an equilibrium diagnostic, not a distillation recipe.
pub fn bubble_point(names:[&str;2],x:[f64;2],pressure:f64)->Option<(f64,[f64;2])>{
 let m=binary_model(names)?;
 if !m.pressure_supported(pressure){return None;}
 let mut lo=m.t_min_k-273.15;let mut hi=m.t_max_k-273.15+1.;
 let f=|t:f64|->Option<f64>{Some(equilibrium_partial_pressures(names,x,t)?.iter().sum::<f64>()-pressure)};
 // At the boundary, accept tiny source/reference rounding only.
 if f(lo)?>0.5 || f(hi)? < -0.5{return None;}
 for _ in 0..28{let mid=(lo+hi)*0.5;if f(mid)? > 0.{hi=mid;}else{lo=mid;}}
 let t=(lo+hi)*0.5;let p=equilibrium_partial_pressures(names,x,t)?;let sum=p.iter().sum::<f64>();
 Some((t,[p[0]/sum,p[1]/sum]))
}

/// Reduced conditional nucleation cue. Gross bubble creation can occur at a
/// superheated bottom even when net vapor accumulation is nearly zero
/// (bubbles condense in cooler liquid). No vessel-specific nucleation rate.
pub fn boiling_cue(psat_bottom:f64,psat_bulk:f64,pressure:f64,heated:bool,evap:f64,liquid_ml:f64)->f64{
 if !heated||liquid_ml<0.05||pressure<=0.||!pressure.is_finite(){return 0.;}
 let ratio=psat_bottom.max(psat_bulk)/pressure.max(0.01);
 let x=((ratio-1.0)/0.055).clamp(0.,1.);let gate=x*x*(3.-2.*x);
 let turnover=1.-(-evap.max(0.)/(0.001+liquid_ml*0.00035)).exp();
 // Finite numerical/display onset: when the local saturation pressure
 // just reaches mechanical pressure during heating, permit one rare
 // marker instead of abruptly suppressing nucleation. Below saturation
 // remains exactly zero; this is a visual cue, not a measured rate.
 let onset:f64=if ratio>=1.{0.020}else{0.};
 onset.max(gate*(0.32+0.68*turnover))
}
/// Invert only the registered pure saturation curve and thermal domain.
pub fn saturation_temperature(name:&str,p_kpa:f64)->Option<f64>{
 if !p_kpa.is_finite()||p_kpa<=0.{return None;}
 let spec=phase_registry()?.pure.iter().find(|r|r.name==name)?;
 let mut lo=spec.t_min_k-273.15;let model_limit=if name=="Water"{200.}else{110.};let mut hi=(spec.t_max_k-273.15).min(model_limit);
 if pure_psat_kpa(name,lo)?>p_kpa||pure_psat_kpa(name,hi)?<p_kpa{return None;}
 for _ in 0..28{let mid=(lo+hi)*0.5;if pure_psat_kpa(name,mid)?>p_kpa{hi=mid;}else{lo=mid;}}
 Some((lo+hi)*0.5)
}
/// NISTIR 5078 Table 1: IAPWS-95 saturated liquid-vapor enthalpy
/// difference in kJ/kg. 40-200 C, interpolate between 10 C table entries.
/// https://doi.org/10.6028/NIST.IR.5078
pub fn water_latent_j_mmol(t_c:f64)->Option<f64>{
 const TABLE:[(f64,f64);17]=[(40.,2406.0),(50.,2381.9),(60.,2357.7),(70.,2333.0),(80.,2308.0),(90.,2282.5),(100.,2256.4),(110.,2229.6),(120.,2202.1),(130.,2173.7),(140.,2144.3),(150.,2113.7),(160.,2082.0),(170.,2048.8),(180.,2014.2),(190.,1977.9),(200.,1939.7)];
 Some(crate::mixture::tabulated_solubility(t_c,&TABLE)?*1000.*crate::mixture::WATER_KG_PER_MMOL)
}
/// For finite totals N_i and pure-saturation gas capacities C_i, ideal
/// Raoult's law gives gas_i=x_i*C_i. If liquid exists, sum(N_i/(L+C_i))=1.
/// Solve the monotonic scalar equation without inventing component mass.
/// All-gas cases and zero vapor-capacity components have explicit limits.
pub fn ideal_split<const N:usize>(total:[f64;N],capacity:[f64;N])->Option<([f64;N],[f64;N])>{
 if total.iter().chain(capacity.iter()).any(|x|!x.is_finite()||*x<0.){return None;}
 let sum:f64=total.iter().sum();if sum<=1e-14{return Some(([0.;N],[0.;N]));}
 let residual=|l:f64| (0..N).filter(|&i|total[i]>0.).map(|i|total[i]/(l+capacity[i])).sum::<f64>();
 if residual(0.)<=1.{return Some((total,[0.;N]));}
 let mut lo=0.;let mut hi=sum;
 for _ in 0..44{let m=(lo+hi)*0.5;if residual(m)>1.{lo=m;}else{hi=m;}}
 let liquid=(lo+hi)*0.5;
 let x:[f64;N]=std::array::from_fn(|i|if total[i]>0.{total[i]/(liquid+capacity[i])}else{0.});
 let gas=std::array::from_fn(|i|(x[i]*capacity[i]).clamp(0.,total[i]));
 Some((gas,x))
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn pure_liquid_saturation_and_boil_gate(){
  assert!((pure_psat_kpa("Ethanol",78.35).unwrap()-101.325).abs()<2.);
  assert!((pure_psat_kpa("Water",100.).unwrap()-101.325).abs()<1.);
  assert_eq!(boiling_cue(3.2,3.2,0.0,false,1.,100.),0.);
  assert_eq!(boiling_cue(15.,10.,101.325,true,1.,100.),0.);
  assert!(boiling_cue(125.,100.,101.325,true,0.1,100.)>0.5);
 }
 #[test]fn valid_and_bounded_pg_pressure(){assert!(pg_psat_kpa(5.).unwrap()>0.);assert!((pg_psat_kpa(20.).unwrap()-PG_ROOM_KPA).abs()<1e-10);assert!(pg_psat_kpa(80.).unwrap()>pg_psat_kpa(40.).unwrap());assert!(pg_psat_kpa(200.).is_none());}
 #[test]fn finite_split_conserves_and_enriches(){let (g,x)=ideal_split([10.,10.],[2.,0.1]).unwrap();assert!(g[0]>g[1]&&x[1]>x[0]);assert!((x.iter().sum::<f64>()-1.).abs()<1e-10);assert!(g[0]<=10.&&g[1]<=10.);assert_eq!(ideal_split([0.01,0.01],[2.,0.1]).unwrap().0,[0.01,0.01]);assert_eq!(ideal_split([0.,1.],[0.,0.]).unwrap().0,[0.,0.]);}
}

#[cfg(test)]
mod azeotrope_tests {
 use super::*;
 #[test] fn ethanol_water_azeotropic_crossing() {
  let ns=["Ethanol","Water"];
  let (t,y)=bubble_point(ns,[0.891,0.109],101.325).unwrap();
  assert!((t-78.17).abs()<0.5 && (y[0]-0.891).abs()<0.012,"{t} {y:?}");
  assert!(bubble_point(ns,[0.3,0.7],101.325).unwrap().1[0]>0.3);
  assert!(bubble_point(ns,[0.95,0.05],101.325).unwrap().1[0]<0.95);
  assert!(bubble_point(ns,[0.5,0.5],200.).is_none());
  let g=equilibrium_partial_pressures(ns,[0.3,0.7],85.).unwrap();
  let reverse=equilibrium_partial_pressures(["Water","Ethanol"],[0.7,0.3],85.).unwrap();
  assert!((reverse[1]-g[0]).abs()<1e-10);
  let (gas,x)=finite_binary_split(ns,[100.,50.],[2.,1.],80.).unwrap();
  assert!(gas[0]>=0. && gas[0]<=100. && gas[1]>=0. && gas[1]<=50.);
  assert!((x[0]-(100.-gas[0])/(150.-gas[0]-gas[1])).abs()<1e-7);
 }
 #[test] fn registered_binary_models() {
  for names in [["Acetone","Ethanol"],["Ethyl acetate","Ethanol"]] {
   let (t,y)=bubble_point(names,[0.5,0.5],101.325).unwrap();
   assert!(t.is_finite() && y.iter().all(|v|*v>=0.&&*v<=1.));
   assert!(bubble_point(names,[0.5,0.5],50.).is_none());
  }
  assert!(binary_model(["Benzene","Water"]).is_none());
 }
}
