//! Conservative, bounded liquid-column/dispersion closure in reference mL.
//! See docs/layered-mixing.md: no chemical miscibility inferred from density.
use crate::sandbox::{Inventory,Phase,VesselKind,liquid_volume};
pub const N:usize=16;
pub const NAMES:[&str;3]=["Water","Glycerol","Silicone oil"];
const EPS:f64=1e-8;
#[derive(Clone, Copy, Debug)]
pub struct Layer {pub ml:[f64;3],pub agitation:f64,pub diameter:f64}
impl Default for Layer{fn default()->Self{Self{ml:[0.;3],agitation:0.,diameter:0.0012}}}
impl Layer{
 fn total(self)->f64{self.ml.iter().sum()}
 fn aqueous(self)->f64{self.ml[0]+self.ml[1]}
 fn gly_w(self)->f64{
  let w=self.ml[0]*997.;let g=self.ml[1]*1260.;
  if w+g>EPS{g/(w+g)}else{0.}
 }
 fn oil_x(self)->f64{self.ml[2]/self.total().max(EPS)}
}
#[derive(Clone, Debug)]
pub struct LayeredLiquid{pub cells:[Layer;N],pub time:f64,pub t95:Option<f64>,parity:usize}
impl Default for LayeredLiquid{fn default()->Self{Self{cells:[Layer::default();N],time:0.,t95:None,parity:0}}}
#[derive(Clone, Copy)]
struct Props{rho:f64,mu:f64,ior:f64}
fn property(name:&str,key:&str)->f64{crate::substance_registry::registry().unwrap().property(name,key).unwrap().value}
fn dispersion_reference()->(f64,f64){
 let r=crate::substance_registry::registry().unwrap();
 let pair=r.candidates(&["Water","Silicone oil"]).into_iter().find(|v|v.model_kind.as_deref()==Some("liquid-dispersion")).expect("registered dispersion model");
 (pair.interfacial_tension_n_m.expect("registered reference tension"),pair.emulsion_stability.unwrap_or(0.))
}
fn pure_oil()->Props{Props{rho:property(NAMES[2],"density_kg_m3"),mu:property(NAMES[2],"dynamic_viscosity_pa_s"),ior:property(NAMES[2],"refractive_index")}}
fn aq(cell:Layer,t:f64)->Props{
 let x=cell.ml[1]/cell.aqueous().max(EPS);
 let p=crate::materials::glycerol_water_properties(t+273.15,cell.gly_w()).unwrap();
 Props{rho:p.density_kg_m3,mu:p.dynamic_viscosity_pa_s,ior:lorentz(property(NAMES[0],"refractive_index"),property(NAMES[1],"refractive_index"),x)}
}
fn lorentz(n0:f64,n1:f64,f:f64)->f64{
 let l=|n:f64|(n*n-1.)/(n*n+2.);
 let z=l(n0)*(1.-f)+l(n1)*f;
 ((1.+2.*z)/(1.-z)).sqrt()
}
fn supported(inv:&Inventory)->bool{
 inv.species.iter().all(|(name,a)|NAMES.contains(&name.as_str())||a[0]<=1e-7||
  (matches!(name.as_str(),"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide")&&a[0]<=0.001*inv.phase_total(Phase::Liquid)))
}
pub fn eligible(inv:&Inventory,kind:VesselKind,t:f64)->bool{
 !kind.cooled()&&(20.0..=30.).contains(&t)&&supported(inv)&&(kind==VesselKind::TallMixer||
 inv.get(NAMES[2],Phase::Liquid)>EPS)
}
fn reference_amounts(inv:&Inventory)->[f64;3]{NAMES.map(|s|inv.get(s,Phase::Liquid)*liquid_volume(s).unwrap())}
fn half_time(rate:f64,dt:f64)->f64{-(-rate.max(0.)*dt).exp_m1()}
fn area_radius(kind:VesselKind)->f64{match kind{VesselKind::OpenTray=>0.09,VesselKind::TallMixer=>0.02,VesselKind::Beaker=>0.035,VesselKind::Flask=>0.049,VesselKind::Tube=>0.012,VesselKind::Receiver=>0.033,_=>0.025}}
impl LayeredLiquid{
 pub fn totals(&self)->[f64;3]{let mut a=[0.;3];for c in self.cells{for (v,q) in a.iter_mut().zip(c.ml){*v+=q;}}a}
 fn append(cells:&mut [Layer;N],mut m:[f64;3],agitation:f64,d:f64,cap:f64){
  let mut total=m.iter().sum::<f64>();
  for c in cells{if total<=EPS{break;}
   let q=total.min((cap-c.total()).max(0.));if q<=EPS{continue;}
   let f=q/total;let old=c.total();
   for j in 0..3{let v=m[j]*f;c.ml[j]+=v;m[j]-=v;}
   c.agitation=(c.agitation*old+agitation*q)/(old+q);
   c.diameter=(c.diameter*old+d*q)/(old+q);
   total-=q;
  }
 }
 /// Match the existing ledger. Top additions are laid down in received order.
 /// Removed inventory is debited proportionally and remaining parcels repacked
 /// in their previous vertical order. Not a port-selective withdrawal model.
 pub fn sync(&mut self,inv:&Inventory,kind:VesselKind){
  let wanted=reference_amounts(inv);let old=self.totals();
  if (0..3).all(|j|(wanted[j]-old[j]).abs()<EPS){return;}
  let cap=kind.capacity()/N as f64;
  let mut next=[Layer::default();N];
  for c in self.cells{
   let m=std::array::from_fn(|j|if old[j]>EPS{c.ml[j]*(wanted[j]/old[j]).min(1.)}else{0.});
   Self::append(&mut next,m,c.agitation,c.diameter,cap);
  }
  for j in 0..3{
   if wanted[j]>old[j]{let mut a=[0.;3];a[j]=wanted[j]-old[j];Self::append(&mut next,a,0.,0.0012,cap);}
  }
  self.cells=next;if (0..3).any(|j|(wanted[j]-old[j]).abs()>0.01){self.t95=None;self.time=0.;}
 }
 /// Mixing is a variance metric only across the miscible aqueous phase.
 pub fn metrics(&self)->(f64,f64,f64){
  let [w,g,o]=self.totals();let a=w+g;let x=g/a.max(EPS);
  let mut var=0.;let mut inv=0.;let mut below_oil=0.;let mut disperse=0.;
  for c in self.cells{
   if c.aqueous()>EPS{var+=c.aqueous()*(c.ml[1]/c.aqueous()-x).powi(2);}
   inv+=c.aqueous()*(below_oil+0.5*c.ml[2]);below_oil+=c.ml[2];
   disperse+=c.ml[2].min(c.aqueous());
  }
  let mix=if a*x*(1.-x)>EPS{(1.-var/(a*x*(1.-x))).clamp(0.,1.)}else{1.};
  let sep=if a*o>EPS{(1.-2.*inv/(a*o)).clamp(0.,1.)}else{1.};
  (mix,sep,if o.min(a)>EPS{(disperse/o.min(a)).clamp(0.,1.)}else{0.})
 }
 pub fn advance(&mut self,dt:f64,stir:f64,kind:VesselKind,t:f64){
  if !dt.is_finite()||dt<=0.||!(20.0..=30.).contains(&t){return;}
  let steps=(dt/0.20).ceil().clamp(1.,16.) as usize;let h=dt/steps as f64;
  let oil=pure_oil();let (sigma,stability)=dispersion_reference();let dz=kind.capacity()*1e-6/(std::f64::consts::PI*area_radius(kind).powi(2)*N as f64);
  for _ in 0..steps{
   let old=self.cells;
   for i in 0..N{
    let c=&mut self.cells[i];if c.total()<=EPS{continue;}
    let aq=aq(*c,t);
    let mu=(aq.mu.ln()*(1.-c.oil_x())+oil.mu.ln()*c.oil_x()).exp();
    let mobile=1./(1.+mu/0.045);
    let coupling=0.10/dz*mobile;
    let sink=0.18+0.65*(1.-mobile);
    let source=if i==0{stir.clamp(0.,1.)*mobile}else{old[i-1].agitation};
    let target=source*coupling/(coupling+sink);
    c.agitation+=(target-c.agitation)*half_time(coupling+sink,h);
    // Hinze-type diameter proxy from dissipation ~ U^3/L. 600 RPM is NOT
    // asserted: bounded teaching velocity scale, not measured impeller power.
    let velocity=0.80*c.agitation;let epsilon=(velocity.powi(3)/area_radius(kind)).max(1e-6);
    // 38 mN/m reference estimate for PDMS 20cSt-water: Peters & Arabali 2013.
    let d=(0.725*(sigma/aq.rho).powf(0.6)*epsilon.powf(-0.4)).clamp(0.00005,0.0018);
    let target=if c.agitation>0.15{d}else{0.0018};
    c.diameter+=(target-c.diameter)*half_time(if target<c.diameter{2.*c.agitation}else{0.12*(1.-c.agitation)*(1.-0.99*stability)},h);
   }
   for pass in 0..2{for i in ((pass+self.parity)%2..N-1).step_by(2){
    let (lo,hi)=self.cells.split_at_mut(i+1);let a=&mut lo[i];let b=&mut hi[0];
    let va=a.total();let vb=b.total();if va<=EPS||vb<=EPS{continue;}
    let pa=aq(*a,t);let pb=aq(*b,t);
    let ra=pa.rho*(1.-a.oil_x())+oil.rho*a.oil_x();let rb=pb.rho*(1.-b.oil_x())+oil.rho*b.oil_x();
    let activity=a.agitation.min(b.agitation);
    // Richardson-style damping of stable density stratification.
    let u=0.80*activity;let ri=9.80665*(ra-rb).max(0.)/ra.max(rb)*dz/(u*u+1e-6);
    let q=va.min(vb)*0.5*half_time(2.*(0.10/dz)*activity/(1.+4.*ri),h);
    if q>EPS{
     let aa=a.ml;let bb=b.ml;
     for j in 0..3{let move_q=q*(aa[j]/va-bb[j]/vb);a.ml[j]-=move_q;b.ml[j]+=move_q;}
    }
    let resistance=(1.-activity).powi(2);
    // Creaming exchanges only phase volumes; oil never becomes dissolved.
    let d=0.5*(a.diameter+b.diameter);let delta=(pb.rho-oil.rho).max(0.);
    let stokes=9.80665*delta*d*d/(18.*pb.mu);
    let vel=stokes.min(0.5*pb.mu/(pb.rho*d));
    let q=a.ml[2].min(b.aqueous()).max(0.)*half_time(vel/dz*resistance*(1.-0.99*stability),h);
    if q>EPS{
     let x=b.ml[0]/b.aqueous();a.ml[2]-=q;b.ml[2]+=q;
     a.ml[0]+=q*x;b.ml[0]-=q*x;a.ml[1]+=q*(1.-x);b.ml[1]-=q*(1.-x);
    }
    let va=a.aqueous();let vb=b.aqueous();
    if va>EPS&&vb>EPS{
     let pa=aq(*a,t);let pb=aq(*b,t);
     let d_m=crate::layers::aqueous_diffusivity(t,(a.gly_w()+b.gly_w())*0.5).unwrap_or(0.);
     // Unstable miscible gradients overturn; stable ones diffuse.
     let overturn=(9.80665*(pb.rho-pa.rho).max(0.)/(pa.rho+pb.rho)*dz).sqrt();
     let f=0.5*half_time(2.*(d_m/(dz*dz)+overturn/dz*resistance),h);
     let delta=(va.min(vb)*f*(a.ml[1]/va-b.ml[1]/vb)).clamp(-a.ml[0].min(b.ml[1]),a.ml[1].min(b.ml[0]));
     a.ml[1]-=delta;b.ml[1]+=delta;a.ml[0]+=delta;b.ml[0]-=delta;
    }
   }}
   self.parity=1-self.parity;self.time+=h;
   if self.t95.is_none()&&self.metrics().0>=0.95&&self.totals()[0]>EPS&&self.totals()[1]>EPS{self.t95=Some(self.time);}
  }
 }
 /// Grouped display bins (actual parcel fractions), IOR, and separate
 /// emulsion transport-scattering coefficient in 1/m. No solid turbidity.
 pub fn visual(&self,t:f64)->Vec<f32>{
  let oil=pure_oil();let mut out=Vec::new();
  for c in self.cells{
   if c.total()<=EPS{continue;}
   let a=aq(c,t);let f=c.oil_x().clamp(0.,1.);
   let n=lorentz(a.ior,oil.ior,f);
   let phi=f.min(1.-f);
   // Reduced optical transport Q from relative index contrast; no Mie fit.
   // Finite cells with a sharp boundary are not automatically milky.
   let q=(0.035+12.*(a.ior-oil.ior).powi(2)).clamp(0.0,0.35)*c.agitation.max((1.-c.diameter/0.0018).clamp(0.,1.));
   let scatter=3.*phi*q/(2.*c.diameter.max(0.00005));
   out.extend([c.total(),c.ml[0]/c.total(),c.ml[1]/c.total(),f,n,scatter,c.agitation,c.diameter].map(|v|v as f32));
  }
  out
 }
 pub fn state(&self)->Vec<f64>{
  let mut out=vec![self.time,self.t95.unwrap_or(-1.),self.parity as f64];
  for c in self.cells{out.extend(c.ml);out.push(c.agitation);out.push(c.diameter);}
  out
 }
 pub fn restore(data:&[f64],inv:&Inventory,kind:VesselKind)->Option<Self>{
  if data.len()!=3+N*5||data.iter().any(|x|!x.is_finite())||data[0]<0.||data[1]< -1.||data[1]>data[0]||!(data[2]==0.||data[2]==1.){return None;}
  let mut s=Self{time:data[0],t95:(data[1]>=0.).then_some(data[1]),parity:data[2] as usize,..Self::default()};
  for (i,c) in s.cells.iter_mut().enumerate(){
   let p=&data[3+i*5..8+i*5];
   if p[..3].iter().any(|x|*x<0.)||p[..3].iter().sum::<f64>()>kind.capacity()/N as f64+1e-5||!(0.0..=1.).contains(&p[3])||!(0.00005..=0.0018).contains(&p[4]){return None;}
   *c=Layer{ml:[p[0],p[1],p[2]],agitation:p[3],diameter:p[4]};
  }
  let wanted=reference_amounts(inv);let totals=s.totals();
  if (0..3).any(|i|(wanted[i]-totals[i]).abs()>1e-5){return None;}
  Some(s)
 }
}
#[cfg(test)] mod tests{
 use super::*;
 fn fixture()->(Inventory,LayeredLiquid){
  let mut inv=Inventory::default();let mut m=LayeredLiquid::default();
  for s in ["Water","Silicone oil","Glycerol","Water","Silicone oil"]{
   inv.add(s,Phase::Liquid,45./liquid_volume(s).unwrap());m.sync(&inv,VesselKind::TallMixer);
  }(inv,m)
 }
 #[test]fn stirring_and_rest_conserve_and_run_on_model_clock(){
  let (inv,mut a)=fixture();let target=a.totals();let initial=a.metrics();let mut b=a.clone();
  for _ in 0..600{a.advance(0.2,1.,VesselKind::TallMixer,25.);}
  for _ in 0..60{b.advance(2.,1.,VesselKind::TallMixer,25.);}
  assert!(a.state().iter().zip(b.state()).all(|(x,y)|(x-y).abs()<1e-8));
  let stirring=a.metrics();assert!(stirring.0>initial.0);assert!(stirring.2>0.1);
  let before=a.visual(25.).chunks_exact(8).map(|x|x[5]).sum::<f32>();let mut b=a.clone();
  for _ in 0..3000{a.advance(0.2,0.,VesselKind::TallMixer,25.);}for _ in 0..300{b.advance(2.,0.,VesselKind::TallMixer,25.);}assert!(a.state().iter().zip(b.state()).all(|(x,y)|(x-y).abs()<1e-8));
  let after=a.visual(25.).chunks_exact(8).map(|x|x[5]).sum::<f32>();
  assert!(a.metrics().1>stirring.1);assert!(a.metrics().2<stirring.2);assert!(after<before);
  for i in 0..3{assert!((a.totals()[i]-target[i]).abs()<1e-7);}
  assert!(LayeredLiquid::restore(&a.state(),&inv,VesselKind::TallMixer).is_some());
  eprintln!("initial={initial:?} stirring={stirring:?} settled={:?} t95={:?}",a.metrics(),a.t95);
 }
 #[test]fn existing_beaker_and_sandbox_save_use_same_model(){
  use crate::sandbox::{Sandbox,Closure};
  let mut w=Sandbox::default();let id=w.add_vessel(VesselKind::Beaker).unwrap();
  w.closure(id,Closure::Sealed);
  for name in ["Water","Silicone oil"]{assert!(w.add(id,name,Phase::Liquid,90./liquid_volume(name).unwrap())>0.);}
  let initial=w.vessels[&id].layered.as_ref().unwrap().metrics().2;
  let oil=w.vessels[&id].inv.total("Silicone oil");
  w.vessels.get_mut(&id).unwrap().stir=1.;
  for _ in 0..500{w.step(0.2);}
  let current=w.vessels[&id].layered.as_ref().unwrap();assert!(current.metrics().2>initial+0.1);
  assert!((w.vessels[&id].inv.total("Silicone oil")-oil).abs()<1e-7);
  let saved=Sandbox::from_scenario(w.scenario_state(),None).unwrap();
  assert_eq!(current.state(),saved.vessels[&id].layered.as_ref().unwrap().state());
 }
 #[test]fn optical_reference_and_unknown_mixture_gate(){
  let (mut inv,a)=fixture();let v=a.visual(25.);assert!(v.chunks_exact(8).any(|r|r[4]>1.45));
  assert!(eligible(&inv,VesselKind::TallMixer,25.));inv.add("Ethanol",Phase::Liquid,2.);assert!(!eligible(&inv,VesselKind::TallMixer,25.));
 }
}
