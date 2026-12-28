//! Reduced eight equal-volume water-vapor stages. Gas pressure is lumped;
//! no volatile-organic VLE, hydraulic trays or calibrated energy balance.
//! Each stage has a local water saturation capacity at its temperature, and
//! the graph owns the conserved water inventory and real return/drain links.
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
pub fn saturation_capacity(t:[f64;N],headspace_ml:f64,psat:impl Fn(f64)->f64)->f64{
 t.into_iter().map(|temp|psat(temp)*headspace_ml/N as f64/(IDEAL_GAS_R_J_MOL_K*(temp+273.15))).sum()
}
#[cfg(test)]mod tests{use super::*;
 #[test]fn gradient_and_no_flow(){let t=advance_temperatures([25.;N],70.,0.4,15.,60.);assert!(t.windows(2).all(|x|x[0]>x[1]));assert!(t[0]<70.&&t[N-1]>15.);let quiet=advance_temperatures(t,70.,0.,15.,60.);assert!(quiet.iter().all(|v|(*v-15.).abs()<1e-6));}
 #[test]fn capacity_monotone_for_positive_psat(){let f=|t:f64|10f64.powf(t/30.);let a=saturation_capacity([20.;N],50.,f);let b=saturation_capacity([40.;N],50.,f);assert!(b>a&&a>0.);}
}
