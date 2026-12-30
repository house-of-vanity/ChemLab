//! Reduced eight equal-volume thermal stages. Gas pressure is lumped;
//! no independent hydraulic trays or calibrated energy balance.
//! Each stage has local component saturation capacities at its temperature;
//! the graph owns conserved component inventories and real return/drain links.
//! External cooler supplies the thermal boundary (not a solved heat duty).
use crate::atmosphere::IDEAL_GAS_R_J_MOL_K;
use crate::sandbox_thermal::N;
/// Heat loss along a flowing gas path, dT/dx=-UA(T-Tsink)/(n_dot cp).
/// Conductance and lag are illustrative game parameters, not apparatus design.
pub fn advance_temperatures(prior:[f64;N],inlet:f64,flow:f64,sink:f64,dt:f64)->[f64;N]{
 let cp=0.0336*flow.max(0.);
 let relax=-(-dt.max(0.)/3.).exp_m1();
 std::array::from_fn(|i|{let x=(i as f64+0.5)/N as f64;
 let target=if cp>1e-9{sink+(inlet-sink)*(-0.02*x/cp).exp()}else{sink};
 prior[i]+(target-prior[i])*relax})
}
/// Water-vapor equilibrium capacity of the equal-volume stages. The single
/// finite gas pool exchanges mass toward the integrated stage capacity.
pub fn capacities(t:[f64;N],headspace_ml:f64,psat:impl Fn(f64)->f64)->[f64;N]{
 // The common non-column path supplies eight identical temperatures.
 // Reuse the exact per-stage value and retain the original sum order.
 let eval=|temp:f64|psat(temp)*headspace_ml/N as f64/(IDEAL_GAS_R_J_MOL_K*(temp+273.15));
 if t.iter().all(|&temp|temp==t[0]){[eval(t[0]);N]}else{t.map(eval)}
}
pub fn saturation_capacity(t:[f64;N],headspace_ml:f64,psat:impl Fn(f64)->f64)->f64{
 capacities(t,headspace_ml,psat).into_iter().sum()
}
/// Equal pressure, equal stage volume implies n_i proportional to 1/T_i.
/// Distributes the real gas inventory; no axial composition profile invented.
pub fn apportioned_gas(t:[f64;N],gas_mmol:f64)->[f64;N]{
 let weights=t.map(|temp|1./(temp+273.15));let sum=weights.iter().sum::<f64>();
 weights.map(|w|gas_mmol*w/sum)
}
/// Assign the actual integrated phase exchange to locally supersaturated
/// stages (or undersaturated, on net evaporation). No independent hydraulic
/// tray kinetics claimed. The sum is always the accepted graph exchange.
pub fn deposition(t:[f64;N],headspace:f64,gas_before:f64,actual_condensing:f64,psat:impl Fn(f64)->f64)->[f64;N]{
 let gas=apportioned_gas(t,gas_before);let cap=capacities(t,headspace,psat);
 let sign=actual_condensing.signum();let weight:[f64;N]=std::array::from_fn(|i|((gas[i]-cap[i])*sign).max(0.));let sum=weight.iter().sum::<f64>();
 if sum<=1e-14{[0.;N]}else{weight.map(|w|actual_condensing*w/sum)}
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn uniform_capacity_reuses_exact_value_without_changing_sum(){
  let calls=std::cell::Cell::new(0);
  let p=|t:f64|{calls.set(calls.get()+1);t.exp()};
  let t=[20.;N];let cap=saturation_capacity(t,50.,p);
  let old=t.map(|temp:f64|temp.exp()*50./N as f64/(IDEAL_GAS_R_J_MOL_K*(temp+273.15))).into_iter().sum::<f64>();
  assert_eq!(cap.to_bits(),old.to_bits());assert_eq!(calls.get(),1);
  let t=std::array::from_fn(|i|20.+i as f64);
  let caps=capacities(t,50.,p);assert_eq!(calls.get(),1+N);
  assert!(caps.windows(2).all(|a|a[0]<a[1]));
 }
 #[test]fn gradient_and_no_flow(){let t=advance_temperatures([25.;N],70.,0.4,15.,60.);assert!(t.windows(2).all(|x|x[0]>x[1]));assert!(t[0]<70.&&t[N-1]>15.);let quiet=advance_temperatures(t,70.,0.,15.,60.);assert!(quiet.iter().all(|v|(*v-15.).abs()<1e-6));}
 #[test]fn distributed_flux_closes(){let t=[65.,60.,50.,45.,40.,35.,30.,25.]; let f=|v:f64|10f64.powf(v/30.);let gas=apportioned_gas(t,5.);assert!((gas.iter().sum::<f64>()-5.).abs()<1e-12);let r=deposition(t,20.,5.,0.4,f);assert!(r.iter().all(|v|*v>=0.));assert!((r.iter().sum::<f64>()-0.4).abs()<1e-12);assert!(r[7]>r[0]);}
 #[test]fn capacity_monotone_for_positive_psat(){let f=|t:f64|10f64.powf(t/30.);let a=saturation_capacity([20.;N],50.,f);let b=saturation_capacity([40.;N],50.,f);assert!(b>a&&a>0.);}
}
