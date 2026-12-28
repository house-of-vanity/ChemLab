//! Finite ideal vapor/liquid split for a small, explicitly registered benign mixture.
//! No activity-coefficient fit, energy duty, or general organic VLE is claimed.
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
 #[test]fn valid_and_bounded_pg_pressure(){assert!(pg_psat_kpa(5.).unwrap()>0.);assert!((pg_psat_kpa(20.).unwrap()-PG_ROOM_KPA).abs()<1e-10);assert!(pg_psat_kpa(80.).unwrap()>pg_psat_kpa(40.).unwrap());assert!(pg_psat_kpa(200.).is_none());}
 #[test]fn finite_split_conserves_and_enriches(){let (g,x)=ideal_split([10.,10.],[2.,0.1]).unwrap();assert!(g[0]>g[1]&&x[1]>x[0]);assert!((x.iter().sum::<f64>()-1.).abs()<1e-10);assert!(g[0]<=10.&&g[1]<=10.);assert_eq!(ideal_split([0.01,0.01],[2.,0.1]).unwrap().0,[0.01,0.01]);assert_eq!(ideal_split([0.,1.],[0.,0.]).unwrap().0,[0.,0.]);}
}
