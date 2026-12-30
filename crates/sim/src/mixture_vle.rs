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
/// Shared evaluator for registered pure pressure curves. Dispatch only on an
/// explicit evidence-backed method; missing/unsupported inputs return None.
/// The solver sees the same SI result regardless of formula/table/estimate.
pub fn pure_psat_kpa(name:&str,t:f64)->Option<f64>{
 let k=t+273.15;let m=phase_registry()?.pure.iter().find(|m|m.name==name)?;
 if !k.is_finite()||!(m.t_min_k..=m.t_max_k).contains(&k){return None;}
 match m.method.as_str(){
 "iapws"=>Some(crate::sandbox::Vessel::water_vapor_pressure(t)),
 "antoine_anchor"=>{
 let first=m.segments.first().filter(|f|f.len()==5)?;
 if k>=first[0] {
  if k>first[1]+m.continuation_k{return None;}
  Some(100.*10f64.powf(first[2]-first[3]/(k+first[4])))
 }else{
  let a=m.anchor_k?;let pa=m.anchor_kpa?;
  let pf=100.*10f64.powf(first[2]-first[3]/(first[0]+first[4]));
  let f=(1./k-1./a)/(1./first[0]-1./a);
  Some((pa.ln()+f*(pf.ln()-pa.ln())).exp())
 }
 },
 "log_temperature"=>{
  let f=m.segments.iter().find(|f|f.len()==5&&(f[0]..=f[1]).contains(&k))?;
  Some(0.133322368*10f64.powf(f[2]-f[3]/k-f[4]*k.log10()))
 },
 "heat_capacity_clapeyron"=>{
 let f=m.segments.iter().find(|f|f.len()==5&&((f[0]-k).max(k-f[1]).max(0.))<=m.continuation_k+0.001)?;
 Some(((f[2]-f[3]/k+f[4]*(k/298.15).ln())/8.314462618).exp()/1000.)
 },
 "tabulated"=>crate::property_curve::interpolate_rows(k,&m.segments,|r|if r.len()==2{Some((r[0],r[1]))}else{None},crate::property_curve::Interpolation::LogReciprocal),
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
/// Bounded virtual pure solvent heater domain, not a laboratory equipment
/// recommendation. Legacy low-boiling solvents retain their 110 C ceiling.
pub fn pure_thermal_limit_c(name:&str)->Option<f64>{
 // The reference registry is immutable for the life of this binary.
 // Cache the exact limit, including unsupported/unknown cases.
 static LIMITS:std::sync::OnceLock<std::collections::BTreeMap<&'static str,Option<f64>>>=std::sync::OnceLock::new();
 LIMITS.get_or_init(||phase_registry().into_iter().flat_map(|r|r.pure.iter()).map(|r|(r.name.as_str(),compute_pure_thermal_limit_c(&r.name))).collect()).get(name).copied().flatten()
}
fn compute_pure_thermal_limit_c(name:&str)->Option<f64>{
 let spec=phase_registry()?.pure.iter().find(|r|r.name==name)?;
 if spec.method=="unavailable"{return None;}
 let bp=crate::substance_registry::registry().ok()?.property(name,"boiling_point_k")?.value-273.15;
 let top=(spec.t_max_k-273.15).min(200.).min(if name=="Water"{200.}else if bp<110.{110.}else{bp+12.});
 if pure_psat_kpa(name,top).is_some(){return Some(top);}
 // Some legacy declarations have a broad outer window but gaps at edges.
 (0..=200).map(|i|top-i as f64).take_while(|t|*t>=5.).find(|t|pure_psat_kpa(name,*t).is_some())
}
/// Invert the registered pure saturation curve within its bounded domain.
/// A scan is used only if the legacy outer window has an unsupported endpoint.
pub fn saturation_temperature(name:&str,p_kpa:f64)->Option<f64>{
 if !p_kpa.is_finite()||p_kpa<=0.{return None;}
 // Atmospheric pressure is exact and constant for every open vessel.
 // Cache the actual inversion, not the rounded catalog boiling point.
 // Closed-vessel pressure still uses the original bounded solver.
 if p_kpa==101.325{
  static NORMAL:std::sync::OnceLock<std::collections::BTreeMap<&'static str,Option<f64>>>=std::sync::OnceLock::new();
  return NORMAL.get_or_init(||phase_registry().into_iter().flat_map(|r|r.pure.iter()).map(|r|(r.name.as_str(),solve_saturation_temperature(&r.name,101.325))).collect()).get(name).copied().flatten();
 }
 solve_saturation_temperature(name,p_kpa)
}
fn solve_saturation_temperature(name:&str,p_kpa:f64)->Option<f64>{
 let spec=phase_registry()?.pure.iter().find(|r|r.name==name)?;
 let mut lo=(spec.t_min_k-273.15).max(5.);let mut hi=pure_thermal_limit_c(name)?;
 if hi<lo{return None;}
 // Most data have a contiguous domain; skip invalid low-temperature ends.
 while lo<hi&&pure_psat_kpa(name,lo).is_none(){lo=(lo+1.).min(hi);}
 let p_lo=pure_psat_kpa(name,lo)?;let p_hi=pure_psat_kpa(name,hi)?;
 if p_lo>p_kpa||p_hi<p_kpa{return None;}
 for _ in 0..28{let mid=(lo+hi)*0.5;if pure_psat_kpa(name,mid)?>p_kpa{hi=mid;}else{lo=mid;}}
 Some((lo+hi)*0.5)
}
/// Reduced pure phase latent estimate. Prefer the evaluated reference near
/// its reported temperature; otherwise derive a local Clausius-Clapeyron
/// slope from the registered saturation curve at low pressure only.
/// This does not claim a calibrated high-pressure or mixture enthalpy.
pub fn pure_latent_j_mmol(name:&str,t_c:f64)->Option<f64>{
 if name=="Water"{return water_latent_j_mmol(t_c);}
 let psat=pure_psat_kpa(name,t_c)?;
 if !(0.001..=200.).contains(&psat){return None;}
 let t=t_c+273.15;
 if let Some(p)=crate::substance_registry::registry().ok()?.property(name,"enthalpy_vaporization_j_mol"){
  if p.temperature_k.is_some_and(|k|(k-t).abs()<=10.){return Some(p.value/1000.);}
 }
 // Acetic acid has strongly associated vapor; a generic ideal vapor
 // Clausius-Clapeyron slope is not a defensible latent enthalpy there.
 if name=="Acetic acid"{return None;}
 let p0=pure_psat_kpa(name,t_c-0.1)?;let p1=pure_psat_kpa(name,t_c+0.1)?;
 let h=8.314462618*t*t*(p1.ln()-p0.ln())/0.2/1000.;
 (h.is_finite()&&h>0.).then_some(h)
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


#[cfg(test)]
mod registry_liquid_tests{
 use super::*;
 #[test]fn cached_atmospheric_inversion_is_exact_and_pressure_specific(){
  for spec in &phase_registry().unwrap().pure{
   let name=spec.name.as_str();
   assert_eq!(pure_thermal_limit_c(name).map(f64::to_bits),compute_pure_thermal_limit_c(name).map(f64::to_bits));
   for pressure in [101.325,35.,130.,101.325]{
    assert_eq!(saturation_temperature(name,pressure).map(f64::to_bits),solve_saturation_temperature(name,pressure).map(f64::to_bits));
   }
  }
  assert!(saturation_temperature("not registered",101.325).is_none());
  assert!(saturation_temperature("Water",f64::NAN).is_none());
 }
 #[test]fn ordinary_liquids_have_explicit_saturation_domains_and_latent_references(){
  let registry=crate::substance_registry::registry().unwrap();
  let state=phase_registry().unwrap();
  let mut normal=0;let mut restricted=0;
  for spec in &state.pure{
   let name=spec.name.as_str();
   if spec.method=="unavailable"{
    assert!(!spec.source.is_empty());
    assert!(pure_psat_kpa(name,25.).is_none());
    restricted+=1;continue;
   }
   let bp=registry.property(name,"boiling_point_k").unwrap().value-273.15;
   assert!(registry.property(name,"enthalpy_vaporization_j_mol").unwrap().value>0.);
   let cap=pure_thermal_limit_c(name).unwrap();
   assert!(cap<=200.);
   if bp>cap{
    assert!(saturation_temperature(name,101.325).is_none());
    assert!(pure_psat_kpa(name,cap).unwrap()>0.);
    restricted+=1;continue;
   }
   let t=saturation_temperature(name,101.325).unwrap_or_else(||panic!("{name}: normal boiling outside curve limit {cap}"));
   assert!((t-bp).abs()<3., "{name}: model {t} reference {bp}");
   assert!(t<cap,"{name}: insufficient heater range");
   let latent=pure_latent_j_mmol(name,t).unwrap();
   assert!((10. ..120.).contains(&latent),"{name}: {latent} J/mmol");
   assert!(pure_psat_kpa(name,spec.t_max_k-273.15+1.).is_none());
   normal+=1;
  }
  assert!(normal>=15);assert_eq!(normal+restricted,state.pure.len());
 }
 #[test]fn glycerol_measured_ambient_curve_and_tri_acetin_local_estimate(){
  // Cammenga et al. (1977), Table I: 0.187 mTorr at 298.75 K and
  // 14.8 mTorr at 341.35 K. Check the paper's broad correlation against
  // these observed points at the low-temperature end.
  for (k,mtorr) in [(298.75,0.187),(341.35,14.8)]{
   let actual=mtorr*0.000133322368;
   let predicted=pure_psat_kpa("Glycerol",k-273.15).unwrap();
   assert!((predicted/actual-1.).abs()<0.20,"{k}: {predicted} vs {actual}");
  }
  // Verevkin & Nagrimanov (2022), Table S1 independent observations.
  for (k,pa) in [(318.1,2.13),(335.9,9.58),(347.9,24.62),(362.9,75.74)]{
   assert!((pure_psat_kpa("Triacetin",k-273.15).unwrap()*1000./pa-1.).abs()<0.05);
  }
  assert!((pure_psat_kpa("Triacetin",25.).unwrap()/0.00033-1.).abs()<0.20);
  assert!((pure_psat_kpa("Triacetin",100.).unwrap()/0.133322368-1.).abs()<0.20);
  assert!(pure_psat_kpa("Triacetin",101.).is_none());
 }
}
