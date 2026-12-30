//! Composable laboratory graph. One inventory (mmol), explicit phase and ports.
//! Analytic, reduced well-mixed kernels are reused; unmodeled materials are inert
//! inventory entries, never invented reactions or a solved spatial velocity field.
use std::collections::BTreeMap;
use crate::{atmosphere::{DRY_AIR_MOLE_FRACTIONS,IDEAL_GAS_R_J_MOL_K},crystallization::{CrystalPopulation,NACL_CRYSTAL,nacl_solubility_kg_per_kg_water},gas_exchange::henry_co2_mol_kg_pa,chemistry::{organic::{FAMILIES,fractions,mean_charge,MIX_CONSTANTS},aqueous::LiquidMotion,reaction::{Reaction2x2,ESTER_K},aldol::{AldolWorldModel,BaseContext,Nucleophilicity}}};
pub const MAX_VESSELS:usize=12;
/// Numerical input domain, not a vessel strength or safety prediction.
pub const MAX_INPUT_PRESSURE_KPA:f64=1000.;
/// Water solvent-limit thermal domain, not a real vessel temperature/pressure rating.
pub const WATER_THERMAL_LIMIT_C:f64=200.;
pub const WATER_MMOL_PER_ML:f64=1000./18.01528;
pub const AIR:[&str;4]=crate::atmosphere::AIR_COMPONENT_NAMES;
#[derive(Clone,Copy,PartialEq,Eq,Debug)]
#[repr(usize)]
pub enum Phase {Liquid=0,Solid=1,Gas=2}
impl Phase {pub fn from_index(i:usize)->Option<Self>{match i{0=>Some(Self::Liquid),1=>Some(Self::Solid),2=>Some(Self::Gas),_=>None}}}
#[derive(Clone,Copy,PartialEq,Eq,Debug)]
pub enum VesselKind {Beaker,Flask,Tube,Receiver,Condenser,Column,TallMixer=7,OpenTray=8}
impl VesselKind {
 pub fn always_open(self)->bool{self==Self::OpenTray}
 pub fn supports_port(self,port:u8)->bool{port<4&&(!self.always_open()||port>=2)}
 pub fn cooled(self)->bool{matches!(self,Self::Condenser|Self::Column)}
 pub fn from_index(i:usize)->Option<Self>{match i{0=>Some(Self::Beaker),1=>Some(Self::Flask),2=>Some(Self::Tube),3=>Some(Self::Receiver),4=>Some(Self::Condenser),5=>Some(Self::Column),7=>Some(Self::TallMixer),8=>Some(Self::OpenTray),_=>None}}
 pub fn capacity(self)->f64{match self{Self::Beaker=>350.,Self::Flask=>500.,Self::Tube=>50.,Self::Receiver=>250.,Self::Condenser=>80.,Self::Column=>110.,Self::TallMixer=>350.,Self::OpenTray=>2200.}}
 pub fn name(self)->&'static str{match self{Self::Beaker=>"Beaker",Self::Flask=>"Flask",Self::Tube=>"Test tube",Self::Receiver=>"Receiver",Self::Condenser=>"Condenser",Self::Column=>"Staged column",Self::TallMixer=>"Tall mixing vessel",Self::OpenTray=>"Open tray"}}
}
#[derive(Clone,Copy,PartialEq,Eq,Debug)]
pub enum Closure{Open,Sealed,Vacuum}
#[derive(Clone,Debug,Default)]
pub struct Inventory {pub species:BTreeMap<String,[f64;3]>,pub generated:BTreeMap<String,[f64;3]>,pub formal_released:BTreeMap<String,f64>}
impl Inventory {
 pub fn get(&self,s:&str,p:Phase)->f64{self.species.get(s).map_or(0.,|a|a[p as usize])}
 pub fn generated_amount(&self,s:&str,p:Phase)->f64{self.generated.get(s).map_or(0.,|a|a[p as usize]).clamp(0.,self.get(s,p))}
 pub fn generated_fraction(&self,s:&str,p:Phase)->f64{let n=self.get(s,p);if n>0.{self.generated_amount(s,p)/n}else{0.}}
 pub fn add_with_origin(&mut self,s:&str,p:Phase,n:f64,g:f64){if n<=0.{return;}*self.species.entry(s.into()).or_default().get_mut(p as usize).unwrap()+=n;if g>0.{self.generated.entry(s.into()).or_default()[p as usize]+=g.clamp(0.,n);}}
 pub fn take_with_origin(&mut self,s:&str,p:Phase,n:f64)->(f64,f64){let old=self.get(s,p);let q=n.max(0.).min(old);let g=q*self.generated_fraction(s,p);if q>0.{self.species.get_mut(s).unwrap()[p as usize]=(old-q).max(0.);if let Some(a)=self.generated.get_mut(s){a[p as usize]=(a[p as usize]-g).max(0.).min(old-q);}}(q,g)}
 pub fn add(&mut self,s:&str,p:Phase,n:f64){if n>=0.{self.add_with_origin(s,p,n,0.);}else{self.take_with_origin(s,p,-n);}}
 pub fn reaction_add(&mut self,s:&str,p:Phase,n:f64){if n>0.{self.add_with_origin(s,p,n,n);}else{self.add(s,p,n);}}

 pub fn phase_total(&self,p:Phase)->f64{self.species.values().map(|v|v[p as usize]).sum()}
 pub fn total(&self,s:&str)->f64{self.species.get(s).map_or(0.,|v|v.iter().sum())}
 pub fn delta_rates(&self,before:&Inventory,dt:f64)->BTreeMap<String,[f64;3]>{
 let mut result=BTreeMap::new();if !dt.is_finite()||dt<=0.{return result;}
 let keys:std::collections::BTreeSet<_>=before.species.keys().chain(self.species.keys()).collect();
 for s in keys{let a=before.species.get(s).copied().unwrap_or([0.;3]);let b=self.species.get(s).copied().unwrap_or([0.;3]);let d=std::array::from_fn(|i|(b[i]-a[i])/dt);
 if d.iter().any(|q|q.abs()>1e-12){result.insert(s.clone(),d);}}
 result
 }
 fn shift(&mut self,s:&str,from:Phase,to:Phase,n:f64){let (q,g)=self.take_with_origin(s,from,n);self.add_with_origin(s,to,q,g);}
}
/// Reference condensed-phase volume in mL/mmol (rounded room-temperature data).
/// Dissolved solutes are excluded from the reduced solvent-volume model.
pub fn liquid_volume(s:&str)->Option<f64>{Some(match s{
 "Water"=>1./WATER_MMOL_PER_ML,"Ethanol"=>0.0584,"Acetic acid"=>0.0573,"Ethyl acetate"=>0.0978,
 "Acetone"=>0.0735,"Glycerol"=>0.0730,"Silicone oil"=>0.100,
 "Benzene"=>0.089,"Toluene"=>0.106,"Benzaldehyde"=>0.102,"THF"=>0.0812,"Diethyl ether"=>0.104,
 "Ethyl acetoacetate"=>0.127,"Bromobenzene"=>0.105,"Bromoethane"=>0.075,"Allyl bromide"=>0.087,
 "Acetaldehyde"=>0.056,_=>return crate::substance_registry::registry().ok()?.reference_molar_volume(s,Phase::Liquid)})}
fn solid_volume(s:&str)->Option<f64>{Some(match s{"Sodium chloride"=>0.05844277/2.165,"Sodium hydroxide"=>0.040/2.1,"Iron"=>0.055845/7.85,"Magnesium"=>0.024305/1.74,"Iodine"=>0.25381/4.93,_=>return crate::substance_registry::registry().ok()?.reference_molar_volume(s,Phase::Solid)})}

/// Coarse conservative diagnostic field in the occupied liquid. The same
/// finite-volume scalar stencil is used by the spatial gas/diffusion demos.
/// Bulk chemical reactions remain well mixed; fields follow their accepted
/// species ledger. This is not a full 3D free-surface or reaction-front solver.
pub const FIELD_N:usize=8;
const FIELD_CELLS:usize=FIELD_N*FIELD_N*FIELD_N;
#[derive(Clone,Debug)]
pub struct VesselField{
 pub values:BTreeMap<String,Vec<f32>>,pub mask:Vec<i32>,pub source:usize,
 pub vertical_flux:BTreeMap<String,[f64;FIELD_N-1]>,
}
impl Default for VesselField{
 fn default()->Self{
 let n=FIELD_N;let mut mask=vec![0;FIELD_CELLS];for z in 0..n{for y in 0..n{for x in 0..n{
 let xx=(x as f64+0.5)/n as f64*2.-1.;let zz=(z as f64+0.5)/n as f64*2.-1.;
 if xx*xx+zz*zz<0.9{mask[x+n*(y+n*z)]=1;}
 }}}
 Self{values:BTreeMap::new(),mask,vertical_flux:BTreeMap::new(),source:n/2+n*((n-1)+n*(n/2))}
 }
}
impl VesselField{
 /// Initial homogeneous liquid supplied by a preset, not an instantaneous mix action.
 pub fn initialize_uniform(&mut self,inv:&Inventory){
 self.values.clear();self.vertical_flux.clear();self.sync(inv,false);
 }
 pub fn sync(&mut self,inv:&Inventory,local:bool){
 let initial=self.values.is_empty();let count=self.mask.iter().filter(|&&m|m!=0).count() as f32;
 let keys:std::collections::BTreeSet<_>=self.values.keys().chain(inv.species.keys()).cloned().collect();
 for name in keys{
 let target=inv.get(&name,Phase::Liquid);if target<=1e-12{self.values.remove(&name);continue;}
 let f=self.values.entry(name).or_insert_with(||vec![0.;FIELD_CELLS]);
 let old=f.iter().map(|&v|v as f64).sum::<f64>();
 if target<old && old>0.{for q in f.iter_mut(){*q=(*q as f64*target/old) as f32;}}
 else if target>old{
 let delta=(target-old) as f32;
 if local&&!initial{f[self.source]+=delta;}else{for(i,q)in f.iter_mut().enumerate(){if self.mask[i]!=0{*q+=delta/count;}}}
 }
 }
 }
 pub fn advance(&mut self,volume:f64,dt:f64,motion:f64){
 self.vertical_flux.clear();
 if volume<0.05||self.values.is_empty()||dt<=0.{return;}
 let count=self.mask.iter().filter(|&&m|m!=0).count() as f64;
 let dx=(volume*1e-6/count).cbrt().max(0.001);
 for(name,f)in &mut self.values{
 // Reference dilute NaOH value; other modeled solutes use a stated
 // representative aqueous tracer diffusivity, not per-molecule measurement.
 let molecular=if name=="Sodium hydroxide"{crate::chemistry::aqueous::NAOH_DIFFUSIVITY_M2_S}else{crate::chemistry::aqueous::MOLECULAR_DIFFUSIVITY_M2_S};
 let k=crate::diffusion::explicit_fraction(molecular+2e-4*motion.clamp(0.,1.),dt,dx);
 let steps=(k/0.14).ceil().max(1.) as usize;
 if let Some(next)=crate::diffusion::scalar_grid_steps([FIELD_N;3],&self.mask,f,(k/steps as f64) as f32,steps){
  if ["Hydrochloric acid","Sodium hydroxide","Sulfuric acid","Carbon dioxide","Acetic acid"].contains(&name.as_str()) || FAMILIES.iter().any(|family|family.name==name){
   // Net upward species traffic through each horizontal face, inferred
   // directly from the conservative diffusion step (no reaction/source here).
   let mut slab=[0.;FIELD_N];for i in 0..FIELD_CELLS{slab[(i/FIELD_N)%FIELD_N]+=(f[i] as f64-next[i] as f64)/dt;}
   let mut cumulative=0.;let flux=std::array::from_fn(|i|{cumulative+=slab[i];cumulative});
   self.vertical_flux.insert(name.clone(),flux);
  }
  *f=next;
 }
 }
 }
 pub fn total(&self,name:&str)->f64{self.values.get(name).map_or(0.,|f|f.iter().map(|&q|q as f64).sum())}
 pub fn at(&self,n:&str,i:usize)->f64{self.values.get(n).map_or(0.,|f|f[i] as f64)}
}
fn charge_ph(get:impl Fn(&str)->f64,ml:f64,temp:f64)->(Option<f64>,bool){
 if ml<1e-6{return(None,false);}
 if get("Potassium hydroxide")>1e-12{return(None,true);}
 let kw=MIX_CONSTANTS[0]*(-MIX_CONSTANTS[1]/MIX_CONSTANTS[2]*(1./(temp+273.15)-1./MIX_CONSTANTS[3])).exp();
 let acid=get("Hydrochloric acid")/ml;let base=get("Sodium hydroxide")/ml;let sulfate=get("Sulfuric acid")/ml;
 let carbon=get("Carbon dioxide")/ml;let acetic=get("Acetic acid")/ml;let indicator=get("Bromothymol blue")/ml;
 let organics:Vec<_>=FAMILIES.iter().filter_map(|f|{let q=get(f.name)/ml;(q>1e-15).then_some((f,q))}).collect();
 let fluorescent_bases:Vec<_>=crate::chemistry::fluorescence::registered_profiles().iter().filter_map(|(name,profile)|{let q=get(name)/ml;(q>1e-15 && profile.pka.is_some() && !FAMILIES.iter().any(|f|f.name==*name)).then_some((profile,q))}).collect();
 let ka=crate::chemistry::aqueous::KA2_REFERENCE;
 let residual=|ph:f64|{
 let h=10f64.powf(-ph);let k1=10f64.powf(-6.345);let k2=10f64.powf(-10.329);
 let r1=k1/h;let r2=r1*k2/h;
 let mut q=h-kw/h+base-acid-sulfate*(1.+ka/(h+ka))-carbon*(r1+2.*r2)/(1.+r1+r2)-acetic/(1.+h/10f64.powf(-4.76))-indicator/(1.+10f64.powf(crate::optics::BROMOTHYMOL_BLUE_PKA-ph));
 for(f,c)in &organics{q+=c*mean_charge(f.forms,&fractions(f.forms,ph).unwrap());}
 for(profile,c)in &fluorescent_bases{q+=c*profile.charge(ph);}q
 };
 let mut lo=2.5;let mut hi=14.;let outside=residual(lo)<0.||residual(hi)>0.;
 for _ in 0..36{let mid=(lo+hi)*0.5;if residual(mid)>0.{lo=mid;}else{hi=mid;}}
 (Some((lo+hi)*0.5),outside)
}

#[derive(Clone,Debug)]
pub struct Vessel{
 pub id:u32,pub kind:VesselKind,pub closure:Closure,pub inv:Inventory,
 pub acyl_lesson:Option<crate::chemistry::reference_acyl::AcylLesson>,
 pub temperature:f64,pub thermal:crate::sandbox_thermal::ThermalColumn,pub heat_target:Option<f64>,pub stir:f64,pub motion:LiquidMotion,pub layered:Option<crate::layered_liquid::LayeredLiquid>,
 pub salt:CrystalPopulation,pub extra_crystals:BTreeMap<String,CrystalPopulation>,pub field:VesselField,pub ph:Option<f64>,pub ph_outside:bool,
 pub indicator:f64,pub notice:String,pub chemistry:bool,pub ambient_flow_mmol_s:f64,pub condensing_mmol_s:f64,pub vapor_phase_rates:[f64;2],pub volatile_rates:BTreeMap<String,f64>,pub column_deposition:[f64;crate::sandbox_thermal::N],pub ambient_species:BTreeMap<String,f64>,pub boiling_memory:f64,pub boiling_latent_j:f64,pub classroom_gas_mmol_s:f64,pub nearfield:crate::nearfield::NearField,
}
impl Vessel{
 // All current vessel kinds have the same bulk wall material. The wetting
 // surface designation is an independent interface, not a new oxide mixture.
 pub fn wall_material_id(&self)->&'static str{crate::wall_materials::LAB_GLASS_ID}
 pub fn wall_contacts(&self)->Vec<crate::wall_materials::WallContact<'_>>{crate::wall_materials::potential_contacts(&self.inv)}
 fn new(id:u32,kind:VesselKind)->Self{
 let mut v=Self{id,kind,closure:if kind.always_open(){Closure::Open}else{Closure::Vacuum},inv:Inventory::default(),acyl_lesson:None,temperature:25.,thermal:Default::default(),heat_target:if kind.cooled(){Some(15.)}else{None},stir:0.,motion:LiquidMotion::default(),layered:None,salt:CrystalPopulation::new(NACL_CRYSTAL),extra_crystals:BTreeMap::new(),field:VesselField::default(),ph:None,ph_outside:false,indicator:0.,notice:String::new(),chemistry:true,ambient_flow_mmol_s:0.,condensing_mmol_s:0.,vapor_phase_rates:[0.;2],volatile_rates:BTreeMap::new(),column_deposition:[0.;crate::sandbox_thermal::N],ambient_species:BTreeMap::new(),boiling_memory:0.,boiling_latent_j:0.,classroom_gas_mmol_s:0.,nearfield:Default::default()};
 if kind.always_open(){let total=v.reference_air_mmol();for (name,fraction) in AIR.into_iter().zip(DRY_AIR_MOLE_FRACTIONS){v.inv.add(name,Phase::Gas,total*fraction);}}
 v
 }
 pub fn volume(&self)->f64{
 let nominal=self.inv.species.iter().map(|(s,a)|a[0]*liquid_volume(s).unwrap_or(0.)+a[1]*solid_volume(s).unwrap_or(0.)).sum::<f64>();
 // Isothermal linear water compressibility, K~2.2 GPa near ambient.
 // Other material coefficients are not yet registered.
 let pressure=self.inv.phase_total(Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15)/(self.kind.capacity()-nominal).max(1.);
 nominal-self.water_ml()*((pressure-101.325)/2.2e6).clamp(-0.01,0.01)
 }
 fn allowable_fill_ml(&self)->f64{
 let volume=(self.kind.capacity()*0.9-self.volume()).max(0.);
 if self.closure==Closure::Open{return volume;}
 let required=self.inv.phase_total(Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15)/MAX_INPUT_PRESSURE_KPA;
 volume.min((self.headspace()-required).max(0.))
 }
 pub fn headspace(&self)->f64{(self.kind.capacity()-self.volume()).max(1.)}
 pub fn gas_pressure(&self)->f64{self.inv.phase_total(Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15)/self.headspace()}
 /// Virtual unbuffered water indicator at 25 C exposed to current gas
 /// partial pressures. Gas itself has no aqueous pH. No inventory is changed.
 /// Dilute Henry reservoir + acid/base dissociation; concentrated/unknown
 /// vapors have a qualitative cue only when the direction is unambiguous.
 pub fn wet_gas_probe(&self)->(Option<f64>,i32){
  if self.gas_pressure()<0.001{return(None,0);}
  let partial=|name:&str|self.inv.get(name,Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15)/self.headspace()/100.; // bar
  let co2=partial("Carbon dioxide");let ammonia=partial("Ammonia");let acetate=partial("Acetic acid");let hcl=partial("Hydrochloric acid");
  let acid=co2+acetate+hcl>1e-8;let base=ammonia>1e-8;
  let direction=if acid&&!base{-1}else if base&&!acid{1}else{0};
  if self.inv.species.iter().any(|(s,p)|p[2]>1e-6&&!matches!(s.as_str(),"Water"|"Oxygen"|"Nitrogen"|"Argon"|"Helium"|"Neon"|"Carbon dioxide"|"Ammonia"|"Acetic acid"|"Hydrochloric acid"|"Ethanol"|"Acetone"|"Ethane"|"Propene")){return(None,0);}
  if hcl>1e-8{return(None,direction);}
  let registry=crate::substance_registry::registry().ok();
  let henry=|name:&str|registry.and_then(|r|r.property(name,"henry_mol_kg_bar")).map(|p|p.value);
  let c=co2*crate::gas_exchange::HENRY_CO2_REF_MOL_KG_BAR;
  let n=ammonia*henry("Ammonia").unwrap_or(0.);let a=acetate*henry("Acetic acid").unwrap_or(0.);
  if ammonia>1e-8&&n==0.||acetate>1e-8&&a==0.||c+n+a>0.1{return(None,direction);}
  let k1=10f64.powf(-6.345);let k2=10f64.powf(-10.329);let kn=10f64.powf(-9.25);let ka=10f64.powf(-4.76);
  let residual=|ph:f64|{let h=10f64.powf(-ph);h+n*h/kn-1e-14/h-c*k1/h-2.*c*k1*k2/(h*h)-a*ka/h};
  let mut lo=0.;let mut hi=14.;for _ in 0..32{let mid=(lo+hi)*0.5;if residual(mid)>0.{lo=mid;}else{hi=mid;}}
  let ph=(lo+hi)*0.5;let h=10f64.powf(-ph);if c*(1.+k1/h+k1*k2/(h*h))+n*(1.+h/kn)+a*(1.+ka/h)>0.1{return(None,direction);}
  (Some(ph),if ph<6.95{-1}else if ph>7.05{1}else{0})
 }
 fn reference_air_mmol(&self)->f64{101.325*self.headspace()/(IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15))}
 pub fn condensing_ml_s(&self)->f64{self.volatile_rates.iter().map(|(s,q)|q.max(0.)*liquid_volume(s).unwrap_or(0.)).sum()}
 pub fn liquid_ml(&self)->f64{self.inv.species.iter().map(|(s,a)|a[0]*liquid_volume(s).unwrap_or(0.)).sum()}
 pub fn water_ml(&self)->f64{self.inv.get("Water",Phase::Liquid)/WATER_MMOL_PER_ML}
 /// Reduced surface-transfer geometry, in square metres.
 /// Approximate vessel radii; no calibrated hydrodynamic mass transfer.
 fn air_liquid_area(&self)->f64 {
 let r:f64=match self.kind{VesselKind::Beaker=>0.035,VesselKind::Flask=>0.049,VesselKind::Tube=>0.012,VesselKind::Receiver=>0.033,VesselKind::Condenser=>0.015,VesselKind::Column=>0.025,VesselKind::TallMixer=>0.02,VesselKind::OpenTray=>0.09};
 let mut area=std::f64::consts::PI*r*r;
 if self.kind==VesselKind::Flask{
 let f=(self.liquid_ml()/self.kind.capacity()).clamp(0.,1.);let mut lo=0.;let mut hi=2.;
 for _ in 0..18{let u=(lo+hi)*0.5;if u*u*(3.-u)/4.<f{lo=u;}else{hi=u;}}
 let u=(lo+hi)*0.5;area*=u*(2.-u);
 }
 area
 }
 fn absorption_rate(&self)->f64{
 let volume=self.liquid_ml()*1e-6;
 if volume<=1e-12{return 0.;}
 // Reduced clean-water transfer coefficient; illustrative kLa, not a
 // universal measured rate. Henry constant separately supplies equilibrium.
 let mixing=self.motion.swirl.max(self.motion.turnover).clamp(0.,1.);
 let thermal=((self.temperature+273.15)/298.15).clamp(0.7,1.3);
 (0.00105*self.air_liquid_area()/volume*thermal*(1.+3.*mixing)).clamp(0.005,0.4)
 }
 pub fn crystal_mass_g(&self)->f64{self.inv.get("Sodium chloride",Phase::Solid)*0.05844277}
 fn vapor_pressure(&self)->f64{Self::water_vapor_pressure(self.temperature)}
 pub fn water_vapor_pressure(temperature:f64)->f64{
 let t=temperature+273.15;let c=MIX_CONSTANTS;let tau=1.-t/c[21];
 c[22]*(c[21]/t*(c[23]*tau+c[24]*tau.powf(1.5)+c[25]*tau.powi(3)+c[26]*tau.powf(3.5)+c[27]*tau.powi(4)+c[28]*tau.powf(7.5))).exp()
 }
 /// Explicit solvent-dilute limit, not a measured multicomponent activity
 /// model. Bound dissolved/formal solute load by conservative stoichiometric
 /// particle counts (0.5% of water); water-only Psat is the limiting value.
 /// A trace volatile acid is admitted only below 0.1 mole %; its own vapor
 /// is not predicted. Insoluble/formal solid carbonate residue is not an
 /// extra liquid solvent. Unknown/other solvent matrices stay unsupported.
 fn dilute_water_limit(&self)->bool{
  let water=self.inv.get("Water",Phase::Liquid);
  if water<=1e-8{return false;}
  let mut particles=0.;
  for (name,p) in &self.inv.species{
   if p[0]+p[1]<=1e-8{continue;}
   let count=match name.as_str(){
    "Water"|"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide"|"Helium"|"Neon"=>0.,
    "Bromothymol blue"|"Sodium chloride"|"Sodium hydroxide"|"Potassium hydroxide"=>2.*(p[0]+p[1]),
    "Citric acid"=>4.*(p[0]+p[1]),
    "Calcium carbonate"=>2.*p[0],
    "Calcium citrate (formal ledger)"=>5.*p[0],
    "Sucrose"=>p[0]+p[1],
    "Potassium sulfate"=>3.*(p[0]+p[1]),
    "Acetic acid" if p[0]+p[1]<=0.001*water=>2.*(p[0]+p[1]),
    _=>return false,
   };
   particles+=count;
  }
  particles<=0.005*water
 }
 /// The 200 C extension is only for non-cooled dilute aqueous contents.
 /// If all water evaporates in an otherwise empty water/air vessel, the
 /// same domain applies to the vapor-only state (ideal gas approximation).
 fn high_water_domain(&self)->bool{
  !self.kind.cooled()&&(self.dilute_water_limit()||
   self.inv.get("Water",Phase::Gas)>1e-8&&self.inv.phase_total(Phase::Liquid)+self.inv.phase_total(Phase::Solid)<=1e-8&&
   self.inv.species.iter().all(|(s,p)|p[2]<=1e-8||matches!(s.as_str(),"Water"|"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide"|"Helium"|"Neon")))
 }
 /// Pure nonaqueous inventory including vapor-only state; no extrapolation
 /// across unsupported condensed mixtures or unknown reaction products.
 fn pure_volatile_name(&self)->Option<&str>{
  let mut names=self.inv.species.iter().filter(|(s,p)|p[0]+p[2]>1e-8&&
    *s!="Water"&&crate::mixture_vle::pure_thermal_limit_c(s).is_some());
  let (name,_)=names.next()?;
  if names.next().is_some()||self.inv.species.iter().any(|(s,p)|p[1]>1e-8||
    s!=name&&(p[0]>1e-8||p[2]>1e-8&&!matches!(s.as_str(),"Nitrogen"|"Oxygen"|"Argon"|"Carbon dioxide"|"Helium"|"Neon"|"Water"))){return None;}
  Some(name)
 }
 /// The thermal model keeps its 95 C domain for unmodeled mixtures.
 pub fn thermal_source_limit(&self)->f64{
  if self.high_water_domain(){return WATER_THERMAL_LIMIT_C;}
  if self.dilute_water_limit(){return 110.;}
  if !self.kind.cooled(){
   if let Some(name)=self.pure_volatile_name(){
    if let Some(t)=crate::mixture_vle::pure_thermal_limit_c(name){return t;}
   }
  }
  95.
 }
 /// Existing evaluated viscosity correlations for the current liquid matrix.
 /// No generic water viscosity is substituted for an unknown mixture.
 pub fn liquid_viscosity_pa_s(&self)->Option<f64>{
  let water=self.inv.get("Water",Phase::Liquid)*18.01528;
  let glycerol=self.inv.get("Glycerol",Phase::Liquid)*92.094;
  let t=self.temperature+273.15;
  let other=self.inv.species.iter().filter(|(s,p)|s.as_str()!="Water"&&s.as_str()!="Glycerol"&&p[0]>1e-8&&liquid_volume(s).is_some()).collect::<Vec<_>>();
  if other.is_empty()&&water+glycerol>1e-8{
   if glycerol>1e-8{return crate::materials::glycerol_water_viscosity_pa_s(t,glycerol/(water+glycerol));}
   return crate::materials::water_viscosity_pa_s(t);
  }
  if other.len()==1&&water+glycerol<=1e-8{
   let registry=crate::substance_registry::registry().ok()?;
   let prop=registry.by_name(other[0].0)?.properties.get("dynamic_viscosity_pa_s")?;
   if prop.applies_at(t,101325.) {return Some(prop.value);}
  }
  None
 }
 pub fn boiling_visual(&self)->f64{
  if self.kind.cooled()||self.liquid_ml()<0.05{return 0.;}
  self.instant_boiling_visual().max(self.boiling_memory)
 }
 fn instant_boiling_visual(&self)->f64{
  if self.kind.cooled(){return 0.;}
  let liquid_ml=self.liquid_ml();
  if liquid_ml<0.05{return 0.;}
  let bottom=self.thermal.temperatures[0].max(self.temperature);
  let heated=(self.heat_target.is_some_and(|t|t>self.temperature+0.3)||bottom>self.temperature+1.)&&bottom>25.5;
  // A nonheated sealed vessel cannot flash into an atmospheric outlet.
  // An ordinary room-temperature open vessel cannot show a flash cue
  // either. Neither case needs a saturation curve or species allocation.
  if !heated&&(self.closure!=Closure::Open||self.temperature<=25.5){return 0.;}
  let names:Vec<_>=self.inv.species.iter().filter(|(s,p)|p[0]>1e-8&&liquid_volume(s).is_some()).map(|(s,p)|(s.as_str(),p[0])).collect();
  let total=names.iter().map(|(_,n)|*n).sum::<f64>();if total<=0.{return 0.;}
  let water_limit=self.dilute_water_limit();
  let valid=water_limit||names.len()==1&&names[0].0!="Water"||names.len()==2&&crate::mixture_vle::binary_model([names[0].0,names[1].0]).is_some();
  if !valid{return 0.;}
  let sat=|t:f64|->Option<f64>{
   if water_limit{return crate::mixture_vle::pure_psat_kpa("Water",t);}
   if names.len()==1{return crate::mixture_vle::pure_psat_kpa(names[0].0,t);}
   Some(crate::mixture_vle::equilibrium_partial_pressures([names[0].0,names[1].0],[names[0].1/total,names[1].1/total],t)?.iter().sum())
  };
  let (Some(pb),Some(pm))=(sat(bottom),sat(self.temperature))else{return 0.;};
  let pressure=if self.closure==Closure::Open{101.325}else{self.gas_pressure()};
  if self.closure!=Closure::Open&&bottom<40.&&pressure<pm{return 0.;}
  let evap=self.volatile_rates.values().map(|q|(-q).max(0.)).sum::<f64>();
  // A hot, previously pressurized liquid can flash after the lid is opened,
  // even without positive heater input. Cold vacuum startup remains distinct.
  let flash=self.closure==Closure::Open&&pm>pressure*1.003&&self.temperature>25.5;
  let flash_cue=if flash {let x=((pm/pressure-1.)/0.065).clamp(0.,1.);x*x*(3.-2.*x)}else{0.};
  flash_cue.max(crate::mixture_vle::boiling_cue(pb,pm,pressure,heated,evap,liquid_ml))
 }
 /// Bubble-point and solvent-only equilibrium ethanol share; no result for
 /// a missing pair, concentrated unknown solutes or pressure outside the fit.
 pub fn bubble_diagnostic(&self)->Option<(f64,Option<f64>)>{
  if self.dilute_water_limit(){
   let pressure=if self.closure==Closure::Open{101.325}else{self.gas_pressure()};
   return crate::mixture_vle::saturation_temperature("Water",pressure).map(|t|(t,None));
  }
  let names:Vec<_>=self.inv.species.iter().filter(|(s,p)|p[0]>1e-8&&liquid_volume(s).is_some()).map(|(s,p)|(s.as_str(),p[0])).collect();
  let total=names.iter().map(|(_,n)|*n).sum::<f64>();if total<=0.||names.len()>2{return None;}
  let unmodeled=self.inv.species.iter().filter(|(s,_)|!names.iter().any(|(n,_)|*n==s.as_str())).map(|(_,p)|p[0]).sum::<f64>();
  if unmodeled>0.01*total{return None;}
  let pressure=if self.closure==Closure::Open{101.325}else{self.gas_pressure()};
  if pressure<0.01{return None;}
  if names.len()==2{
   let pair=[names[0].0,names[1].0];let (t,y)=crate::mixture_vle::bubble_point(pair,[names[0].1/total,names[1].1/total],pressure)?;
   let e=pair.iter().position(|&s|s=="Ethanol").map(|i|100.*y[i]);return Some((t,e));
  }
  let name=names[0].0;
  let t=crate::mixture_vle::saturation_temperature(name,pressure)?;
  Some((t,Some(if name=="Ethanol"{100.}else{0.})))
 }
 fn update_ph(&mut self){
 let (ph,outside)=charge_ph(|n|self.inv.get(n,Phase::Liquid),self.water_ml(),self.temperature);
 self.ph=ph;self.ph_outside=outside;
 self.indicator=ph.and_then(crate::optics::btb_fractions).map_or(0.,|f|f[1]);
 }
 /// Local equilibrium diagnostic for the ordinary aqueous acetate system.
 /// The field holds analytical acid/base totals, not a second material ledger.
 /// Acetate is calculated from local equilibrium, not the bulk pH or an
 /// invented reaction constant. Other competing solutes are handled by charge_ph.
 pub fn acetate_contact(&self)->Option<(f64,f64)>{
  let acid=self.field.values.get("Acetic acid")?;
  let base=self.field.values.get("Sodium hydroxide");
  let water=self.field.values.get("Water")?;
  let mut acetate=0.;let mut contact=0.;
  for i in 0..FIELD_CELLS {
   if self.field.mask[i]==0 || acid[i]<=0. || water[i]<=0. {continue;}
   let n=acid[i] as f64;
   let b=base.map_or(0.,|q|q[i] as f64);
   contact+=n.min(b);
   let y=(i/FIELD_N)%FIELD_N;
   let ml=water[i] as f64/WATER_MMOL_PER_ML;
   let (ph,outside)=charge_ph(|name|self.field.at(name,i),ml,self.thermal.temperatures[y]);
   if outside{return None;}
   let h=ph?;
   acetate+=n/(1.+10f64.powf(4.76-h));
  }
  Some((acetate,contact))
 }
 /// Local RGB fluorescence response from actual conservative dissolved fields.
 /// Each sample is xyz/rgb, physically driven but display-scaled; no light yet.
 pub fn fluorescence_field(&self,wavelength:f64)->Vec<f32>{
  if !wavelength.is_finite()||self.acyl_lesson.is_some(){return vec![];}
  let Ok(reg)=crate::substance_registry::registry()else{return vec![];};
  let profiles:Vec<_>=self.field.values.keys().filter_map(|name|{let s=reg.by_name(name)?;let p=crate::chemistry::fluorescence::Profile::from_substance(s)?;Some((name,p))}).collect();
  if profiles.is_empty(){return vec![];}
  let mut result=Vec::with_capacity(FIELD_CELLS*6);
  for i in 0..FIELD_CELLS{if self.field.mask[i]==0{continue;}
   let n=FIELD_N;let x=i%n;let y=(i/n)%n;let z=i/(n*n);
   let ml=self.field.at("Water",i)/WATER_MMOL_PER_ML;
   let (ph,_)=charge_ph(|name|self.field.at(name,i),ml,self.thermal.temperatures[y]);
   let mut rgb=[0.;3];if let Some(ph)=ph{for (name,p) in &profiles{let q=p.intensity(ph,self.field.at(name,i)/ml.max(1e-12),wavelength);let c=p.color();for k in 0..3{rgb[k]+=q*c[k];}}}
   result.extend([(x as f32+0.5)/n as f32*2.-1.,(y as f32+0.5)/n as f32,(z as f32+0.5)/n as f32*2.-1.,rgb[0].clamp(0.,1.) as f32,rgb[1].clamp(0.,1.) as f32,rgb[2].clamp(0.,1.) as f32]);
  }
  result
 }
 pub fn field_preview(&self)->Vec<f32>{
 if let Some(m)=&self.acyl_lesson{return m.samples();}
 let dominant=self.field.values.keys().filter(|s|!["Water","Oxygen","Nitrogen","Argon"].contains(&s.as_str())).max_by(|a,b|self.field.total(a).total_cmp(&self.field.total(b)));
 let count=self.field.mask.iter().filter(|&&m|m!=0).count() as f64;
 let mean=dominant.map_or(0.,|s|self.field.total(s)/count).max(1e-12);
 let mut result=Vec::with_capacity(FIELD_CELLS*5);
 for i in 0..FIELD_CELLS{
 if self.field.mask[i]==0{continue;}
 let n=FIELD_N;let x=i%n;let y=(i/n)%n;let z=i/(n*n);
 let ml=self.field.at("Water",i)/WATER_MMOL_PER_ML;
 let (ph,_)=charge_ph(|s|self.field.at(s,i),ml,self.thermal.temperatures[y]);
 let contrast=dominant.map_or(0.,|s|self.field.at(s,i)/mean);
 result.extend([(x as f32+0.5)/n as f32*2.-1.,(y as f32+0.5)/n as f32,(z as f32+0.5)/n as f32*2.-1.,ph.unwrap_or(-1.) as f32,contrast as f32]);
 }
 result
 }
 /// Track compatible liquid parcels in the existing inventory, never a second ledger.
 pub fn sync_layered(&mut self){
  if !crate::layered_liquid::eligible(&self.inv,self.kind,self.temperature){self.layered=None;return;}
  self.layered.get_or_insert_with(Default::default).sync(&self.inv,self.kind);
 }
 fn resize_thermal(&mut self,volume:f64,temperature:f64){
  if self.kind==VesselKind::Column{self.thermal.volume_ml=volume;}else{self.thermal.resize(volume,temperature);}
 }
 fn advance(&mut self,dt:f64){
 self.classroom_gas_mmol_s=0.;
 if let Some(m)=&mut self.acyl_lesson{
  self.motion.advance(dt,self.stir,self.temperature);
  m.advance(dt,self.motion.swirl.max(self.motion.turnover));
  return;
 }
 let liquid=self.liquid_ml();
 self.resize_thermal(liquid,self.temperature);
 if self.kind==VesselKind::Column{
  // The graph supplies a stage-resolved thermal boundary before this step.
  self.temperature=self.thermal.mean();
 }else if self.kind==VesselKind::Condenser||liquid<0.05{
  // Empty/cooled vessels still respect the current material domain. Keep
  // the effective heater command bounded after dry-down; the bridge retains
  // the user's separate requested source setting and handles a valid dry jet.
  if let Some(t)=self.heat_target{let bounded=t.min(self.thermal_source_limit());self.heat_target=Some(bounded);self.temperature+=(bounded-self.temperature)*(-(-dt/5.).exp_m1());}
  self.thermal.temperatures=[self.temperature;crate::sandbox_thermal::N];
 }else{
  let target=self.heat_target.map(|t|t.min(self.thermal_source_limit()));
  self.thermal.step(dt,self.air_liquid_area(),target,self.motion.swirl.max(self.motion.turnover));
  self.temperature=self.thermal.mean();
 }
 // Sample the onset before equilibrium redistribution can erase the
 // driving gradient; retain a short normalized cue across display updates.
 let onset=self.instant_boiling_visual();
 self.boiling_memory=(self.boiling_memory*(-dt/0.55).exp()).max(onset);
 self.boiling_latent_j=0.;
 self.motion.advance(dt,self.stir,self.temperature);
 self.notice="Bulk equilibrium + coarse conservative mixing field".into();
 // Conservative binary-solubility primitive; existing NaCl data and
 // visual population are unchanged. Only participating phases are counted.
 let water=self.water_ml();
 let water_kg=self.inv.get("Water",Phase::Liquid)*crate::mixture::WATER_KG_PER_MMOL;
 if let Some(r)=nacl_solubility_kg_per_kg_water(self.temperature){
 let total=self.inv.get("Sodium chloride",Phase::Solid)+self.inv.get("Sodium chloride",Phase::Liquid);
 let dissolved=self.inv.get("Sodium chloride",Phase::Liquid);
 let cap=water_kg*r/0.05844277*1000.;
 let ratio=if cap>0.{dissolved/cap}else{0.};
 let eq=crate::mixture::binary_solubility_target(total,water_kg,r,0.05844277).unwrap_or(dissolved);
 let change=crate::mixture::relaxed_phase_delta(dissolved,total,eq,0.5,dt).unwrap_or(0.);
 if change>0.{self.inv.shift("Sodium chloride",Phase::Solid,Phase::Liquid,change);self.field.source=FIELD_N/2+FIELD_N*FIELD_N*(FIELD_N/2);self.field.sync(&self.inv,true);self.field.source=FIELD_N/2+FIELD_N*((FIELD_N-1)+FIELD_N*(FIELD_N/2));}
 else if change<0.{self.inv.shift("Sodium chloride",Phase::Liquid,Phase::Solid,-change);}
 self.salt.sync(self.crystal_mass_g()/1000.,ratio);
 }
 // New safe binary reference. Independent-solute approximation permitted
 // only with dilute, known benign background; no extrapolation to mixed solvents.
 let sugar=self.inv.get("Sucrose",Phase::Solid)+self.inv.get("Sucrose",Phase::Liquid);
 if sugar>0. {
  let background=self.inv.get("Sodium chloride",Phase::Liquid);
  let aqueous=water_kg>0. && background<=water_kg*10. &&
   self.inv.species.iter().all(|(name,p)|p[0]+p[1]<=1e-12 ||
    ["Water","Sucrose","Sodium chloride","Oxygen","Nitrogen","Argon","Carbon dioxide","Helium","Neon"].contains(&name.as_str()));
  // Saturated pure-sucrose reference is near ambient pressure.
  if aqueous && self.gas_pressure()<=200. {
   if let Some(ratio)=crate::mixture::tabulated_solubility(self.temperature,&crate::mixture::SUCROSE_WATER_KG_KG){
    let dissolved=self.inv.get("Sucrose",Phase::Liquid);
    let target=crate::mixture::binary_solubility_target(sugar,water_kg,ratio,crate::mixture::SUCROSE_MOLAR_MASS_KG_MOL).unwrap_or(dissolved);
    let delta=crate::mixture::relaxed_phase_delta(dissolved,sugar,target,0.5,dt).unwrap_or(0.);
    if delta>0. {self.inv.shift("Sucrose",Phase::Solid,Phase::Liquid,delta);self.field.source=FIELD_N/2+FIELD_N*FIELD_N*(FIELD_N/2);self.field.sync(&self.inv,true);self.field.source=FIELD_N/2+FIELD_N*((FIELD_N-1)+FIELD_N*(FIELD_N/2));}
    else if delta<0. {
     // Dissolved solute volume is omitted by the legacy Sandbox; avoid
     // creating a solid that exceeds the current capacity. Retain surplus.
     let available=self.allowable_fill_ml()/solid_volume("Sucrose").unwrap_or(0.216);
     self.inv.shift("Sucrose",Phase::Liquid,Phase::Solid,(-delta).min(available));
    }
    self.notice="Sucrose binary saturation estimate; no mixed-solvent activities or solution-volume correction".into();
   }else{self.notice="Sucrose: binary solubility outside validated 20-50 C interval".into();}
  }else if water_kg==0. && self.inv.species.iter().all(|(name,p)|p[0]<=1e-12||name=="Sucrose"){
   // In the dry limit sucrose is retained as solid; no new chemical product.
   let dissolved=self.inv.get("Sucrose",Phase::Liquid);
   let available=self.allowable_fill_ml()/solid_volume("Sucrose").unwrap_or(0.216);
   let delta=crate::mixture::relaxed_phase_delta(dissolved,sugar,0.,0.5,dt).unwrap_or(0.);
   if delta<0.{self.inv.shift("Sucrose",Phase::Liquid,Phase::Solid,(-delta).min(available));}
  }else{self.notice="Sucrose: unsupported concentrated, mixed-solvent or high-pressure matrix".into();}
 }
 // USGS measured binary K2SO4 solubility. No hydrate or mixed-salt model.
 let sulfate=self.inv.get("Potassium sulfate",Phase::Solid)+self.inv.get("Potassium sulfate",Phase::Liquid);
 if sulfate>0.&&water_kg>0.&&self.gas_pressure()<=200.&&self.inv.species.iter().all(|(s,p)|p[0]+p[1]<=1e-12||matches!(s.as_str(),"Potassium sulfate"|"Water"|"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide")){
  if let Some(ratio)=crate::crystallization::k2so4_solubility(self.temperature){
   let dissolved=self.inv.get("Potassium sulfate",Phase::Liquid);
   let target=crate::mixture::binary_solubility_target(sulfate,water_kg,ratio,0.17426).unwrap_or(dissolved);
   let delta=crate::mixture::relaxed_phase_delta(dissolved,sulfate,target,0.5,dt).unwrap_or(0.);
   if delta>0.{self.inv.shift("Potassium sulfate",Phase::Solid,Phase::Liquid,delta);}
   else if delta<0.{let available=self.allowable_fill_ml()/solid_volume("Potassium sulfate").unwrap_or(0.0655);self.inv.shift("Potassium sulfate",Phase::Liquid,Phase::Solid,(-delta).min(available));}
   self.notice="K2SO4-water measured solubility; illustrative crystal kinetics".into();
  }
 }
 for name in ["Sucrose","Potassium sulfate"]{
  let solid=self.inv.get(name,Phase::Solid);
  if solid<=0.&&!self.extra_crystals.contains_key(name){continue;}
  let (material,molar)=crate::crystallization::extra_crystal_material(name).unwrap();
  let ratio=if name=="Sucrose"{crate::mixture::tabulated_solubility(self.temperature,&crate::mixture::SUCROSE_WATER_KG_KG)}else{crate::crystallization::k2so4_solubility(self.temperature)};
  let supersaturation=ratio.map_or(1.,|r|self.inv.get(name,Phase::Liquid)*molar/1000./(r*water_kg).max(1e-12));
  self.extra_crystals.entry(name.into()).or_insert_with(||CrystalPopulation::new(material)).sync(solid*molar/1000.,supersaturation);
 }
 // Existing measured-parameter reduced spherical NaOH dissolution.
 let solid=self.inv.get("Sodium hydroxide",Phase::Solid);
 if water>0.&&solid>0.{
 let conc=self.inv.get("Sodium hydroxide",Phase::Liquid)/water;
 let rate=crate::chemistry::aqueous::solid_dissolution_rate(solid/1000.,conc,self.temperature,self.motion.swirl.max(self.motion.turnover),0.)*1000.;
 self.inv.shift("Sodium hydroxide",Phase::Solid,Phase::Liquid,(rate*dt).min((0.02*water-self.inv.get("Sodium hydroxide",Phase::Liquid)).max(0.)));
 self.field.source=FIELD_N/2+FIELD_N*FIELD_N*(FIELD_N/2);self.field.sync(&self.inv,true);self.field.source=FIELD_N/2+FIELD_N*((FIELD_N-1)+FIELD_N*(FIELD_N/2));
 }
 // Classroom wet-contact chemistry uses only actual inventory and open vent.
 if self.chemistry{
 // This illustrative classroom rule throttles its own gas release at the room-air reference; it does not model pressure-generating chemistry.
 let gas_room=(self.reference_air_mmol()-self.inv.phase_total(Phase::Gas)).max(0.);
 let extent=crate::chemistry::classroom::wet_contact(&mut self.inv,self.closure,dt,gas_room);
 // Current wet-contact classroom rule produces three CO2 per formal extent.
 // Expose the accepted source only; subsequent exchange/venting is unchanged.
 self.classroom_gas_mmol_s=if dt>0. {3.*extent/dt}else{0.};
 if extent>0.{
 self.notice="Virtual wet-contact carbonate ledger; kinetics/speciation illustrative".into();
 }
 }
 // Henry exchange in the documented temperature domain; carbon is finite.
 // General finite gas-water partition, using the existing illustrative
 // geometry/time coefficient and temperature-dependent reference constants.
 let absorption=self.absorption_rate();
 let gas_water_delta=|v:&Vessel,name:&str,k:f64|->f64{
   let dissolved=v.inv.get(name,Phase::Liquid);
   let total=v.inv.get(name,Phase::Gas)+dissolved;
   if total<=0.{return 0.;}
   let eq=crate::mixture::henry_target(total,v.headspace(),water_kg,v.temperature,k).unwrap_or(dissolved);
   crate::mixture::relaxed_phase_delta(dissolved,total,eq,absorption,dt).unwrap_or(0.)
 };
 if let Some(k)=henry_co2_mol_kg_pa(self.temperature){
 let d=gas_water_delta(self,"Carbon dioxide",k);
 if d>0.{self.inv.shift("Carbon dioxide",Phase::Gas,Phase::Liquid,d);}else if d<0.{self.inv.shift("Carbon dioxide",Phase::Liquid,Phase::Gas,-d);}
 }
 // Preserve reference-air model behavior. New inert gases use the same
 // kernel but only for dilute aqueous matrices at moderate pressure.
 let noble_matrix=water_kg>0.&&self.gas_pressure()<=200. &&
   self.inv.get("Sodium chloride",Phase::Liquid)+self.inv.get("Sucrose",Phase::Liquid)<=water_kg*10. &&
   self.inv.species.iter().all(|(name,p)|p[0]+p[1]<=1e-12 ||
    ["Water","Sucrose","Sodium chloride","Oxygen","Nitrogen","Argon","Carbon dioxide","Helium","Neon"].contains(&name.as_str()));
 if water>0.{
 for (name,k0,slope,new_rule) in [
   ("Oxygen",0.0013,1500.,false),("Nitrogen",0.00061,1300.,false),("Argon",0.0014,1500.,false),
   // NIST SRD69, method L reference constants (mol/kg/bar) and K.
   // https://webbook.nist.gov/cgi/cbook.cgi?ID=C7440597&Mask=10
   // https://webbook.nist.gov/cgi/cbook.cgi?ID=C7440019&Mask=10
   ("Helium",0.,92.,true),("Neon",0.,450.,true)]{
 if new_rule&&!noble_matrix {
    if self.inv.get(name,Phase::Liquid)+self.inv.get(name,Phase::Gas)>0.{
       self.notice="Noble gas: unsupported concentrated or mixed-solvent Henry matrix".into();
    }
    continue;
 }
 let k0=if new_rule {crate::substance_registry::registry().ok().and_then(|r|r.property(name,"henry_mol_kg_bar")).filter(|p|p.evidence=="validated" && p.temperature_k==Some(298.15)).map(|p|p.value)}else{Some(k0)};
 if let Some(k)=k0.and_then(|k0|crate::mixture::henry_coefficient(self.temperature,k0,slope,15.,35.)){
 let d=gas_water_delta(self,name,k);
 if d>0.{self.inv.shift(name,Phase::Gas,Phase::Liquid,d);}else if d<0.{self.inv.shift(name,Phase::Liquid,Phase::Gas,-d);}
 }else if new_rule && self.inv.get(name,Phase::Liquid)+self.inv.get(name,Phase::Gas)>0.{
    self.notice="Noble gas: missing reference or outside 15-35 C model range".into();
 }
 }}
 // Surface absorption enters the top cells, not every cell at once.
 self.field.sync(&self.inv,true);
 // Conservative finite phase exchange. Only the explicit benign water/PG
 // pair is enabled here; other mixed solvents still have no universal VLE.
 let pg=self.inv.get("Propylene glycol",Phase::Gas)+self.inv.get("Propylene glycol",Phase::Liquid);
 let supported_matrix=self.inv.species.iter().all(|(name,p)|p[0]<=1e-10||matches!(name.as_str(),"Water"|"Propylene glycol"|"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide"|"Helium"|"Neon"));
 let temps=if self.kind==VesselKind::Column{self.thermal.temperatures}else{[self.temperature;crate::sandbox_thermal::N]};
 let distinct_temps=if self.kind==VesselKind::Column{&temps[..]}else{&temps[..1]};
 let headspace=self.headspace();let mut binary=false;self.vapor_phase_rates=[0.;2];self.volatile_rates.clear();self.column_deposition=[0.;crate::sandbox_thermal::N];
 // A dry cooled stage receives genuine binary vapor through the graph.
 // Permit the existing finite water/PG split to nucleate both condensates
 // before liquid water exists. Ordinary noncooled organic charges still
 // ignore trace ambient water vapor in their pure-liquid selection.
 let water_in_binary=self.inv.get("Water",Phase::Liquid)>1e-12||self.kind.cooled()&&self.inv.get("Water",Phase::Gas)>1e-12;
 if pg>1e-12&&water_in_binary&&supported_matrix&&distinct_temps.iter().all(|&t|crate::mixture_vle::pg_psat_kpa(t).is_some()){
  const NAMES:[&str;2]=["Water","Propylene glycol"];
  let total=NAMES.map(|n|self.inv.get(n,Phase::Liquid)+self.inv.get(n,Phase::Gas));
  let psat_pg=|t|crate::mixture_vle::pg_psat_kpa(t).unwrap_or(0.);
  let capacity=[crate::stage_column::saturation_capacity(temps,headspace,Self::water_vapor_pressure),crate::stage_column::saturation_capacity(temps,headspace,psat_pg)];
  if let Some((target_gas,x))=crate::mixture_vle::ideal_split(total,capacity){
   let old=NAMES.map(|n|self.inv.get(n,Phase::Gas));
   let relax=-(-dt/2.).exp_m1();let mut delta:[f64;2]=std::array::from_fn(|i|(target_gas[i]-old[i])*relax);
   let volume=NAMES.map(|n|liquid_volume(n).unwrap_or(0.));
   // Available condensed volume plus space freed by simultaneous evaporation.
   let free=(self.kind.capacity()*0.90-self.volume()).max(0.)+(0..2).map(|i|delta[i].max(0.)*volume[i]).sum::<f64>();
   let incoming=(0..2).map(|i|(-delta[i]).max(0.)*volume[i]).sum::<f64>();
   if incoming>free&&incoming>0.{for d in &mut delta{if *d<0.{*d*=free/incoming;}}}
   for i in 0..2{
    let d=delta[i].clamp(-old[i],self.inv.get(NAMES[i],Phase::Liquid));
    if d>0.{self.inv.shift(NAMES[i],Phase::Liquid,Phase::Gas,d);}else if d<0.{self.inv.shift(NAMES[i],Phase::Gas,Phase::Liquid,-d);}
    self.vapor_phase_rates[i]=-d/dt;
    if self.kind==VesselKind::Column{
     let flux=crate::stage_column::deposition(temps,headspace,old[i],-d/dt,|t|if i==0{x[i]*Self::water_vapor_pressure(t)}else{x[i]*psat_pg(t)});
     for (j,q) in flux.into_iter().enumerate(){self.column_deposition[j]+=q;}
    }
   }
   binary=true;
   self.notice="Water/PG ideal VLE estimate; low-temperature PG continuation; external heat boundary; aggregate stages, no calibrated activity or tray hydraulics".into();
  }
 }
 // Pure volatile liquids and an explicitly ideal water/ethanol pair.
 // A finite phase split preserves both component inventories and headspace.
 if !binary {
  // Ambient humidity in the gas headspace is not a condensed second
  // solvent. Do not let ordinary air ingress disable pure organic VLE.
  let pure_name=self.pure_volatile_name();
  let pure_candidate=pure_name.is_some();
  let names:Vec<String>=if let Some(name)=pure_name{
   if crate::mixture_vle::pure_psat_kpa(name,self.temperature).is_some(){vec![name.into()]}else{Vec::new()}
  }else{
   self.inv.species.iter().filter(|(s,p)|p[0]+p[2]>1e-10 && crate::mixture_vle::pure_psat_kpa(s,self.temperature).is_some()).map(|(s,_)|s.clone()).collect()
  };
  let pair=names.len()==2&&crate::mixture_vle::binary_model([names[0].as_str(),names[1].as_str()]).is_some();
  let valid=(names.len()==1&&names[0]!="Water" || pair)&&self.inv.species.iter().all(|(s,p)|p[0]<=1e-10||names.contains(s)||matches!(s.as_str(),"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide"));
  if valid&&names.iter().all(|s|distinct_temps.iter().all(|&t|crate::mixture_vle::pure_psat_kpa(s,t).is_some())){
   let mut totals=[0.;2];let mut caps=[0.;2];let mut old=[0.;2];let mut volumes=[0.;2];
   for (i,s) in names.iter().enumerate(){totals[i]=self.inv.get(s,Phase::Liquid)+self.inv.get(s,Phase::Gas);old[i]=self.inv.get(s,Phase::Gas);volumes[i]=liquid_volume(s).unwrap_or(0.);caps[i]=crate::stage_column::saturation_capacity(temps,headspace,|t|crate::mixture_vle::pure_psat_kpa(s,t).unwrap_or(0.));}
   let split=if pair{crate::mixture_vle::finite_binary_split([names[0].as_str(),names[1].as_str()],totals,caps,self.temperature)}else{crate::mixture_vle::ideal_split(totals,caps)};
   if let Some((target,x))=split{
    let mut delta:[f64;2]=std::array::from_fn(|i|(target[i]-old[i])*(-(-dt/2.).exp_m1()));
    let free=(self.kind.capacity()*0.9-self.volume()).max(0.)+(0..2).map(|i|delta[i].max(0.)*volumes[i]).sum::<f64>();
    let incoming=(0..2).map(|i|(-delta[i]).max(0.)*volumes[i]).sum::<f64>();
    if incoming>free&&incoming>0.{for d in &mut delta{if *d<0.{*d*=free/incoming;}}}
    // Pure-component boiling uses the same bounded superheat reservoir as
    // water. For unsupported latent data retain only finite phase exchange.
    // The existing sealed-debit gate is evaluated before pressure inversion.
    // Subcooled equilibrium/evaporation continues through the same delta.
    if !pair&&!self.kind.cooled()&&pure_candidate&&(self.closure==Closure::Open||delta[0]>0.&&onset>0.015){
     let name=names[0].as_str();
     let pressure=if self.closure==Closure::Open{101.325}else{self.gas_pressure()};
     if let Some(ts)=crate::mixture_vle::saturation_temperature(name,pressure){
      let available=self.thermal.superheat_j(ts);
      if available>1e-8{
       if let Some(latent)=crate::mixture_vle::pure_latent_j_mmol(name,ts){
        let max=available/latent;
        delta[0]=(if self.closure==Closure::Open{max}else{delta[0].min(max)}).min(self.inv.get(name,Phase::Liquid));
        self.boiling_latent_j=self.thermal.debit_phase_heat(delta[0]*latent,ts);
        if self.boiling_latent_j>0.{
         let activity=1.-(-delta[0]/dt/(0.035+self.liquid_ml()*0.012)).exp();
         self.boiling_memory=self.boiling_memory.max(activity);
        }
        self.temperature=self.thermal.mean();
       }
      }
     }
    }
    for (i,s) in names.iter().enumerate(){let d=delta[i].clamp(-old[i],self.inv.get(s,Phase::Liquid));if d>0.{self.inv.shift(s,Phase::Liquid,Phase::Gas,d);}else if d<0.{self.inv.shift(s,Phase::Gas,Phase::Liquid,-d);}
     self.volatile_rates.insert(s.clone(),-d/dt);
     if self.kind==VesselKind::Column{let flux=crate::stage_column::deposition(temps,headspace,old[i],-d/dt,|t|if pair{crate::mixture_vle::equilibrium_partial_pressures([names[0].as_str(),names[1].as_str()],x,t).map_or(0.,|p|p[i])}else{x[i]*crate::mixture_vle::pure_psat_kpa(s,t).unwrap_or(0.)});for(j,q)in flux.into_iter().enumerate(){self.column_deposition[j]+=q;}}
    }
    binary=true;self.notice=if pair{"Finite registered binary activity model; reduced sensible heat" }else{"Finite pure-component VLE; reduced sensible heat and bounded reference/slope latent estimate"}.into();
   }
  }
 }
 // If the liquid matrix includes an independently volume-bearing solvent
 // without a supported pair, do NOT silently run pure water VLE.
 let water_limit=self.dilute_water_limit();
 let unsupported=!water_limit&&self.inv.species.iter().any(|(s,p)|p[0]>1e-8&&s!="Water"&&liquid_volume(s).is_some());
 if !binary&&unsupported{self.notice="VLE unsupported pair or temperature outside registered domain; no phase split asserted".into();}
 if !binary&&!unsupported{
  let total=self.inv.total("Water");let cap=if self.kind==VesselKind::Column{crate::stage_column::saturation_capacity(temps,headspace,Self::water_vapor_pressure)}else{self.vapor_pressure()*headspace/(IDEAL_GAS_R_J_MOL_K*(self.temperature+273.15))};
  let mut d=(total.min(cap)-self.inv.get("Water",Phase::Gas))*(-(-dt/2.).exp_m1());
  // Keep the existing ordinary subcooled equilibrium approximation. When
  // a supported pure water charge actually boils, each net mmol evaporated
  // must be paid for by the liquid slab superheat. No calibrated vent
  // transient, pressure-vessel or gas enthalpy model is asserted.
  if water_limit&&!self.kind.cooled()&&(self.closure==Closure::Open||d>0.&&onset>0.015){
   let pressure=if self.closure==Closure::Open{101.325}else{self.gas_pressure()};
   if let Some(ts)=crate::mixture_vle::saturation_temperature("Water",pressure){
    let available=self.thermal.superheat_j(ts);
    if available>1e-8{
     // Open steam may leave in this same model tick. A sealed headspace
     // accepts only its finite saturation deficit, never a fictitious vent.
     if let Some(latent)=crate::mixture_vle::water_latent_j_mmol(ts){
      let energy_limited=available/latent;
      d=if self.closure==Closure::Open{energy_limited}else{d.min(energy_limited)};
      d=d.min(self.inv.get("Water",Phase::Liquid));
      self.boiling_latent_j=self.thermal.debit_phase_heat(d*latent,ts);
      if self.boiling_latent_j>0.{
       let activity=1.-(-d/dt/(0.035+self.liquid_ml()*0.012)).exp();
       self.boiling_memory=self.boiling_memory.max(activity);
      }
      self.temperature=self.thermal.mean();
     }
    }
   }
  }
  self.vapor_phase_rates[0]=-d/dt;
  if self.kind==VesselKind::Column{self.column_deposition=crate::stage_column::deposition(temps,headspace,self.inv.get("Water",Phase::Gas),-d/dt,Self::water_vapor_pressure);self.notice="Staged water condenser; external thermal boundary; no multivolatile VLE or tray hydrodynamics".into();}
  if pg>1e-12{self.notice="PG phase equilibrium outside modeled binary matrix/temperature; existing water-only exchange".into();}
  if water_limit&&self.inv.species.iter().any(|(s,p)|s!="Water"&&p[0]+p[1]>1e-8&&!matches!(s.as_str(),"Oxygen"|"Nitrogen"|"Argon"|"Carbon dioxide"|"Helium"|"Neon")){
   self.notice="Dilute aqueous solvent-limit VLE; pure-water saturation and bounded latent heat; trace-solute volatility/activity not predicted".into();
  }
  if d>0.{self.inv.shift("Water",Phase::Liquid,Phase::Gas,d);}else{self.inv.shift("Water",Phase::Gas,Phase::Liquid,-d);}
 }
 for(i,name)in ["Water","Propylene glycol"].iter().enumerate(){if self.vapor_phase_rates[i]!=0.{self.volatile_rates.insert((*name).into(),self.vapor_phase_rates[i]);}}
 self.condensing_mmol_s=self.volatile_rates.values().sum();
 self.boiling_memory=self.boiling_memory.max(self.instant_boiling_visual());
 if self.chemistry{
 let names=["Acetic acid","Ethanol","Ethyl acetate","Water"];
 let amounts=names.map(|s|self.inv.get(s,Phase::Liquid));
 if amounts[0]>0.&&amounts[1]>0. || amounts[2]>0.&&amounts[3]>0.{
 let mut model=Reaction2x2::new(amounts,ESTER_K);model.advance(dt);
 for i in 0..4{self.reaction_add(names[i],Phase::Liquid,model.amounts[i]-amounts[i]);}
 self.notice="Ester equilibrium: illustrative dimensionless rate".into();
 }
 let names=["Benzaldehyde","Acetone","Benzalacetone","Dibenzalacetone","Water"];
 let amounts=names.map(|s|self.inv.get(s,Phase::Liquid));
 if amounts[0]>0.&&(amounts[1]>0.||amounts[2]>0.)&&self.inv.get("Sodium hydroxide",Phase::Liquid)>0.{
 let mut model=AldolWorldModel{amounts,extent:[0.;2],time:0.};
 model.advance(dt,BaseContext{present:true,nucleophilicity:Nucleophilicity::Unspecified,competence:1.});
 for i in 0..5{self.reaction_add(names[i],Phase::Liquid,model.amounts[i]-amounts[i]);}
 self.notice="Virtual aldol ledger: kinetic rate not calibrated".into();
 }
 }
 if self.chemistry{self.grignard(dt);}
 self.field.sync(&self.inv,false);
 self.field.advance(self.volume(),dt,self.motion.swirl.max(self.motion.turnover));
 self.sync_layered();if let Some(m)=&mut self.layered{m.advance(dt,self.stir,self.kind,self.temperature);}
 self.resize_thermal(self.liquid_ml(),self.temperature);
 self.update_ph();
 }
 /// Transferable symbolic reaction graph. No operating parameters or kinetics;
 /// a modest normalized extent only animates the explicitly assembled ledger.
 fn reaction_add(&mut self,name:&str,phase:Phase,delta:f64){
  self.inv.reaction_add(name,phase,delta);
 }
 fn grignard(&mut self,dt:f64){
 use crate::chemistry::grignard::{BROMIDES,CARBONYLS,GrignardModel};
 let dry=self.closure!=Closure::Open&&self.inv.total("Water")<1e-6&&self.inv.total("Oxygen")<1e-6;
 let compatible=self.inv.get("THF",Phase::Liquid)+self.inv.get("Diethyl ether",Phase::Liquid)>0.;
 let alpha=-(-dt/2.).exp_m1();
 for (i,b) in BROMIDES.iter().enumerate(){
 let intermediate=format!("{} organomagnesium",b.name);
 if dry&&compatible{
 let n=self.inv.get(b.name,Phase::Liquid).min(self.inv.get("Magnesium",Phase::Solid))*alpha;
 if n>0.{self.reaction_add(b.name,Phase::Liquid,-n);self.reaction_add("Magnesium",Phase::Solid,-n);self.reaction_add(&intermediate,Phase::Liquid,n);self.notice="Virtual organomagnesium ledger; no calibrated kinetics".into();}
 for(j,c)in CARBONYLS.iter().enumerate(){
 let alkoxide=format!("{} + {} alkoxide",b.name,c.name);
 let n=self.inv.get(&intermediate,Phase::Liquid).min(self.inv.get(c.name,Phase::Liquid))*alpha;
 if n>0.{self.reaction_add(&intermediate,Phase::Liquid,-n);self.reaction_add(c.name,Phase::Liquid,-n);self.reaction_add(&alkoxide,Phase::Liquid,n);self.notice="Virtual carbonyl addition ledger".into();}
 let _=(i,j);
 }
 }
 // Only the water bookkeeping proxy from the existing symbolic model.
 for(j,c)in CARBONYLS.iter().enumerate(){
 let alkoxide=format!("{} + {} alkoxide",b.name,c.name);
 let n=self.inv.get(&alkoxide,Phase::Liquid).min(self.inv.get("Water",Phase::Liquid))*alpha;
 if n>0.{let mut model=GrignardModel::default();model.select(i,j,0);
 self.reaction_add(&alkoxide,Phase::Liquid,-n);self.reaction_add("Water",Phase::Liquid,-n);
 self.reaction_add(model.alcohol_name(),Phase::Liquid,n);self.reaction_add("MgBrOH (formal ledger)",Phase::Solid,n);self.notice="Virtual alcohol / formal salt ledger; no separation prediction".into();}
 }
 let n=self.inv.get(&intermediate,Phase::Liquid).min(self.inv.get("Water",Phase::Liquid))*alpha;
 if n>0.{self.reaction_add(&intermediate,Phase::Liquid,-n);self.reaction_add("Water",Phase::Liquid,-n);self.reaction_add(["Benzene","Ethane","Propene"][i],if i==0{Phase::Liquid}else{Phase::Gas},n);self.reaction_add("MgBrOH (formal ledger)",Phase::Solid,n);self.notice="Water quenches the virtual organomagnesium ledger".into();}
 if !dry&&compatible&&self.inv.get(b.name,Phase::Liquid)>0.&&self.inv.get("Magnesium",Phase::Solid)>0.{self.notice="Dry-compatible model blocked by air or water".into();}
 }
 }
}
/// Geometry at a normal vessel's actual mounted side opening. The fill
/// fraction is integrated over the same interior profile as the liquid mesh.
/// The local slope converts small fill changes to a reduced liquid head.
#[derive(Clone,Copy,Debug,PartialEq)]
pub struct PortContact{pub fill_fraction:f64,pub fraction_per_m:f64}
impl PortContact{
 // A default nominal contact for the floor-level tray ports when a scene
 // has not yet supplied its precise meridian/route geometry.
 fn tray_default()->Self{Self{fill_fraction:0.05,fraction_per_m:13.0}}
 fn exposed_volume(self,v:&Vessel)->f64{(v.liquid_ml()-self.fill_fraction*v.kind.capacity()).max(0.)}
 fn wet(self,v:&Vessel)->bool{self.exposed_volume(v)>1e-7}
 fn depth(self,v:&Vessel,liquid_ml:f64)->f64{((liquid_ml/v.kind.capacity()-self.fill_fraction)/self.fraction_per_m).clamp(0.,1.)}
}
#[derive(Clone,Debug,PartialEq)]
pub struct Link{pub a:u32,pub port_a:u8,pub b:u32,pub port_b:u8,pub pump_ml_s:f64,pub open:bool,pub last_gas_mmol_s:f64,pub last_liquid_ml_s:f64,pub last_species:BTreeMap<String,[f64;3]>,pub last_generated:BTreeMap<String,[f64;3]>,pub path_length_m:f64,pub drain_head_m:f64,pub drain_route_ok:bool,pub passive_ports:Option<[PortContact;2]>,pub last_transport_gas:bool}
impl Link{
 /// Static connector family, used for compatibility and explicit pumps/drains.
 pub fn gas(&self)->bool{self.port_a<2}
 /// Actual active phase in this step, including an exposed ordinary side line.
 pub fn transport_gas(&self)->bool{self.last_transport_gas}
}
#[derive(Clone,Debug,Default)]
pub struct Sandbox{
 pub vessels:BTreeMap<u32,Vessel>,pub links:Vec<Link>,pub time:f64,pub boundary:BTreeMap<String,f64>,pub surface:crate::surface_thermal::SurfaceModel,next_id:u32,
}
/// Versioned workbench snapshot payload. Stores physical state in f64;
/// derived transport fields are reinitialized on restore rather than replayed.
#[derive(Clone, Debug)]
pub struct ScenarioVessel {
 pub id:u32,pub kind:VesselKind,pub closure:Closure,pub inv:Inventory,
 pub temperature:f64,pub slabs:[f64;crate::sandbox_thermal::N],pub heat_target:Option<f64>,pub stir:f64,pub chemistry:bool,pub layered:Option<Vec<f64>>,
}
#[derive(Clone, Debug)]
pub struct ScenarioLink { pub a:u32,pub port_a:u8,pub b:u32,pub port_b:u8,pub pump_ml_s:f64,pub open:bool }
#[derive(Clone, Debug)]
pub struct ScenarioState { pub vessels:Vec<ScenarioVessel>,pub links:Vec<ScenarioLink>,pub time:f64 }
impl Sandbox{
 pub fn scenario_state(&self)->ScenarioState{
  ScenarioState{time:self.time,vessels:self.vessels.values().map(|v|ScenarioVessel{id:v.id,kind:v.kind,closure:v.closure,
   inv:v.inv.clone(),temperature:v.temperature,slabs:v.thermal.temperatures,heat_target:v.heat_target,stir:v.stir,chemistry:v.chemistry,layered:v.layered.as_ref().map(|l|l.state())}).collect(),
   links:self.links.iter().map(|l|ScenarioLink{a:l.a,port_a:l.port_a,b:l.b,port_b:l.port_b,pump_ml_s:l.pump_ml_s,open:l.open}).collect()}
 }
 /// Construct transactionally. Do not replay doses or evacuation operations;
 /// either would truncate or change an existing inventory. The boundary
 /// ledger starts a new accounting epoch with the restored current inventory.
 pub fn from_scenario(state:ScenarioState,jet_id:Option<u32>)->Result<Self,&'static str>{
  if !state.time.is_finite()||state.time<0.||state.time>1e12||state.vessels.len()>MAX_VESSELS||state.links.len()>MAX_VESSELS*2{return Err("Invalid experiment size or time");}
  let mut result=Self{time:state.time,..Self::default()};
  let mut jet_found=jet_id.is_none();
  for saved in state.vessels{
   if saved.id>1_000_000||result.vessels.contains_key(&saved.id){return Err("Invalid or repeated vessel ID");}
   if saved.inv.species.len()>256||saved.inv.species.iter().any(|(s,a)|s.is_empty()||s.len()>128||a.iter().any(|n|!n.is_finite()||*n<0.||*n>1e7)){return Err("Invalid inventory");}
   if saved.inv.formal_released.len()>256||saved.inv.formal_released.iter().any(|(s,n)|s.is_empty()||s.len()>128||!n.is_finite()||*n<0.||*n>1e7){return Err("Invalid released product ledger");}
   if saved.inv.generated.len()>256||saved.inv.generated.iter().any(|(s,a)|!saved.inv.species.contains_key(s)||a.iter().enumerate().any(|(i,n)|!n.is_finite()||*n<0.||*n>saved.inv.species[s][i]+1e-9)){return Err("Invalid provenance");}
   let jet=jet_id==Some(saved.id);
   let compatible=saved.kind==VesselKind::Flask&&saved.closure==Closure::Open&&saved.inv.phase_total(Phase::Liquid)<1e-9&&saved.inv.phase_total(Phase::Solid)<1e-9&&saved.inv.species.iter().all(|(name,a)|a[2]<1e-9||matches!(name.as_str(),"Nitrogen"|"Oxygen"|"Argon"|"Carbon dioxide"|"Water"));
   if jet {jet_found=true;if saved.kind!=VesselKind::Flask{return Err("Invalid air-jet source");}}
   let isolated=!state.links.iter().any(|l|l.a==saved.id||l.b==saved.id);
   if saved.kind.always_open()&&saved.closure!=Closure::Open{return Err("Open tray cannot be sealed or evacuated");}
   let mut v=Vessel::new(saved.id,saved.kind);
   v.closure=saved.closure;v.inv=saved.inv;
   let pure_limit=v.thermal_source_limit();
   let empty=v.inv.phase_total(Phase::Liquid)+v.inv.phase_total(Phase::Solid)<1e-8;
   // A dry-down can retain physical heat, not an unsupported 200 C heater.
   // Only a compatible explicitly configured jet admits that extended command;
   // an invalid jet retains the historic conservative equipment restore bound.
   let max_temp=if jet{if compatible&&isolated{crate::jet_foil::SOURCE_TEMP}else{110.}}else{pure_limit.max(110.)};
   let max_state=if empty{200.}else{pure_limit.max(120.)};
   if !saved.temperature.is_finite()||!(5. ..=max_state).contains(&saved.temperature)||saved.slabs.iter().any(|t|!t.is_finite()||!(5. ..=max_state).contains(t))||saved.heat_target.is_some_and(|t|!t.is_finite()||!(5. ..=max_temp).contains(&t))||!saved.stir.is_finite()||!(0. ..=1.).contains(&saved.stir){return Err("Invalid thermal or equipment settings");}
   v.temperature=saved.temperature;v.heat_target=saved.heat_target;v.stir=saved.stir;v.chemistry=saved.chemistry;
   if !v.volume().is_finite()||v.volume()< -0.001||v.volume()>v.kind.capacity()*0.92||!v.gas_pressure().is_finite()||v.gas_pressure()>1e5{return Err("Invalid vessel inventory volume or pressure");}
   v.resize_thermal(v.liquid_ml(),v.temperature);v.thermal.temperatures=saved.slabs;
   v.field.initialize_uniform(&v.inv);v.sync_layered();if let Some(data)=saved.layered{if !crate::layered_liquid::eligible(&v.inv,v.kind,v.temperature){return Err("Incompatible liquid layer state");}v.layered=Some(crate::layered_liquid::LayeredLiquid::restore(&data,&v.inv,v.kind).ok_or("Invalid liquid layer state")?);}
   v.salt.sync(v.crystal_mass_g()/1000.,0.);v.update_ph();
   for(s,a)in &v.inv.species{*result.boundary.entry(s.clone()).or_default()-=a.iter().sum::<f64>();}
   result.next_id=result.next_id.max(v.id+1);result.vessels.insert(v.id,v);
  }
  if !jet_found{return Err("Air-jet source is missing");}
  for link in state.links{
   if !link.pump_ml_s.is_finite()||link.pump_ml_s.abs()>20.||((link.port_a<2)&&link.pump_ml_s!=0.)||!result.connect(link.a,link.port_a,link.b,link.port_b){return Err("Invalid or conflicting connection");}
   let index=result.links.len()-1;result.set_valve(index,link.open);if !result.links[index].gas(){result.set_pump(index,link.pump_ml_s);}
  }
  Ok(result)
 }
 pub fn add_vessel(&mut self,kind:VesselKind)->Option<u32>{if self.vessels.len()>=MAX_VESSELS{return None;}let id=self.next_id;self.next_id+=1;let v=Vessel::new(id,kind);for s in AIR{*self.boundary.entry(s.into()).or_default()-=v.inv.get(s,Phase::Gas);}self.vessels.insert(id,v);Some(id)}
 pub fn remove(&mut self,id:u32)->bool{
 let Some(v)=self.vessels.remove(&id)else{return false;};
 for(s,a)in v.inv.species{*self.boundary.entry(s).or_default()+=a.iter().sum::<f64>();}
 self.links.retain(|l|l.a!=id&&l.b!=id);true
 }
 pub fn closure(&mut self,id:u32,c:Closure)->bool{
 let Some(v)=self.vessels.get_mut(&id)else{return false;};if v.kind.always_open()&&c!=Closure::Open{return false;}v.closure=c;
 if c==Closure::Vacuum{for(s,a)in &mut v.inv.species{*self.boundary.entry(s.clone()).or_default()+=a[2];a[2]=0.;}for a in v.inv.generated.values_mut(){a[2]=0.;}}
 true
 }
 pub fn add(&mut self,id:u32,s:&str,p:Phase,n:f64)->f64{
 if s.is_empty()||s.len()>100||!n.is_finite()||n<=0.{return 0.;}
 // Presentation profiles do not grant an arbitrary physical dose.
 if let Some(record)=crate::substance_registry::registry().ok().and_then(|r|r.by_name(s)){
  if record.classification.as_ref().is_some_and(|c|c.material_roles.iter().any(|x|x=="formal-product-only")){return 0.;}
  if record.visual_profile.is_some(){
   if p!=Phase::Solid{return 0.;}
   let Some(v)=self.vessels.get_mut(&id)else{return 0.;};
   if v.closure!=Closure::Open||v.acyl_lesson.is_some()||!v.chemistry||v.kind.cooled(){return 0.;}
   let Some((accepted,released))=crate::chemistry::formal::apply_sample(&mut v.inv,s,n)else{return 0.;};
   *self.boundary.entry(s.into()).or_default()-=accepted;
   for (name,q) in released{*self.boundary.entry(name).or_default()+=q;}
   v.resize_thermal(v.liquid_ml(),v.temperature);v.field.sync(&v.inv,true);v.update_ph();
   v.notice="Formal stoichiometric ledger; released gas recorded, pressure and pH not modeled".into();
   return accepted;
  }
 }
 let Some(v)=self.vessels.get_mut(&id)else{return 0.;};
 if v.acyl_lesson.is_some(){return 0.;}
 let factor=match p{Phase::Liquid=>liquid_volume(s),Phase::Solid=>solid_volume(s),Phase::Gas=>None};
 let mut accepted=n.min(20_000.);
 if let Some(f)=factor{accepted=accepted.min(v.allowable_fill_ml()/f);}
 if p==Phase::Gas&&v.closure!=Closure::Open{
 let max=MAX_INPUT_PRESSURE_KPA*v.headspace()/(IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15));
 accepted=accepted.min((max-v.inv.phase_total(Phase::Gas)).max(0.));
 }
 if accepted<=0.{return 0.;}
 v.inv.add(s,p,accepted);
 if p==Phase::Liquid{v.resize_thermal(v.liquid_ml(),v.temperature);v.sync_layered();}
 if p==Phase::Liquid{v.field.sync(&v.inv,true);if let Some(f)=factor{v.motion.turnover=v.motion.turnover.max(0.45*(accepted*f/v.liquid_ml().max(1e-12)).clamp(0.,1.).sqrt());}}
 if s=="Sodium chloride"&&p==Phase::Solid{v.salt.add_solid(accepted*0.00005844277);}
 if p==Phase::Solid{if let Some((material,molar))=crate::crystallization::extra_crystal_material(s){v.extra_crystals.entry(s.into()).or_insert_with(||CrystalPopulation::new(material)).add_solid(accepted*molar/1000.);}}
 *self.boundary.entry(s.into()).or_default()-=accepted;
 v.update_ph();accepted
 }
 pub fn take(&mut self,id:u32,s:&str,p:Phase,n:f64)->f64{
 if !n.is_finite()||n<=0.{return 0.;}
 let Some(v)=self.vessels.get_mut(&id)else{return 0.;};
 let q=n.min(v.inv.get(s,p));v.inv.add(s,p,-q);v.resize_thermal(v.liquid_ml(),v.temperature);v.field.sync(&v.inv,false);v.sync_layered();
 if s=="Sodium chloride"&&p==Phase::Solid{v.salt.sync(v.crystal_mass_g()/1000.,0.);}
 if p==Phase::Solid{if let Some((_,molar))=crate::crystallization::extra_crystal_material(s){let solid=v.inv.get(s,Phase::Solid);if let Some(pop)=v.extra_crystals.get_mut(s){pop.sync(solid*molar/1000.,1.);}}}
 *self.boundary.entry(s.into()).or_default()+=q;v.update_ph();q
 }
 pub fn connect(&mut self,a:u32,pa:u8,b:u32,pb:u8)->bool{
 if a==b||pa>3||pb>3||(pa<2)!=(pb<2)||!self.vessels.contains_key(&a)||!self.vessels.contains_key(&b){return false;}
 if !self.vessels[&a].kind.supports_port(pa)||!self.vessels[&b].kind.supports_port(pb)||self.vessels[&a].acyl_lesson.is_some()||self.vessels[&b].acyl_lesson.is_some(){return false;}
 if self.links.iter().any(|l|[(l.a,l.port_a),(l.b,l.port_b)].iter().any(|x|*x==(a,pa)||*x==(b,pb))){return false;}
 self.links.push(Link{a,port_a:pa,b,port_b:pb,pump_ml_s:0.,open:true,last_gas_mmol_s:0.,last_liquid_ml_s:0.,last_species:BTreeMap::new(),last_generated:BTreeMap::new(),path_length_m:0.,drain_head_m:0.,drain_route_ok:false,passive_ports:None,last_transport_gas:pa<2});true
 }
 /// Geometry from the actual mounted line. Signed head is in a -> b direction.
 pub fn set_link_geometry(&mut self,i:usize,length_m:f64,head_m:f64,route_ok:bool)->bool{
  let Some(l)=self.links.get_mut(i)else{return false;};
  if !length_m.is_finite()||!head_m.is_finite()||length_m<0.{return false;}
  l.path_length_m=length_m; l.drain_head_m=head_m; l.drain_route_ok=route_ok&&length_m>0.;true
 }
 /// The visual front end reports geometry, not a phase or a flow. Contact
 /// is subsequently evaluated from authoritative inventory every solver step.
 pub fn set_link_port_geometry(&mut self,i:usize,fa:f64,sa:f64,fb:f64,sb:f64)->bool{
  let Some(l)=self.links.get(i)else{return false;};
  if l.gas()||self.vessels[&l.a].kind.cooled()||self.vessels[&l.b].kind.cooled(){return false;}
  if ![fa,sa,fb,sb].into_iter().all(f64::is_finite)||!(0. ..=1.).contains(&fa)||!(0. ..=1.).contains(&fb)||sa<=0.||sb<=0.{return false;}
  let ports=[PortContact{fill_fraction:fa,fraction_per_m:sa},PortContact{fill_fraction:fb,fraction_per_m:sb}];
  let gas=l.pump_ml_s==0.&&!ports[0].wet(&self.vessels[&l.a])&&!ports[1].wet(&self.vessels[&l.b]);
  let l=&mut self.links[i];
  // Repeated geometry refreshes must not relabel the previous accepted
  // transport after inventory crossed the seat during that same step.
  if l.passive_ports.is_none(){l.last_transport_gas=gas;}
  l.passive_ports=Some(ports);true
 }
 pub fn set_pump(&mut self,i:usize,rate:f64)->bool{let Some(l)=self.links.get_mut(i)else{return false;};if l.gas()||!rate.is_finite(){return false;}l.pump_ml_s=rate.clamp(-20.,20.);true}
 pub fn set_valve(&mut self,i:usize,open:bool)->bool{
 let Some(l)=self.links.get_mut(i)else{return false;};l.open=open;
 if !open{l.last_gas_mmol_s=0.;l.last_liquid_ml_s=0.;l.last_species.clear();l.last_generated.clear();}
 true
 }
 pub fn liquid_link_open(&self,a:u32,b:u32)->bool{
 self.links.iter().any(|l|l.open&&!l.gas()&&((l.a==a&&l.b==b)||(l.a==b&&l.b==a)))
 }
 pub fn disconnect(&mut self,i:usize)->bool{if i>=self.links.len(){return false;}self.links.remove(i);true}
 pub fn pour_open(&mut self,a:u32,b:u32,ml:f64)->f64{
 if a==b||!self.vessels.contains_key(&a)||!self.vessels.contains_key(&b)||!ml.is_finite()||ml<=0.{return 0.;}
 if self.vessels[&a].acyl_lesson.is_some()||self.vessels[&b].acyl_lesson.is_some(){return 0.;}
 if self.vessels[&a].liquid_ml()<=0.||self.vessels[&b].volume()>=self.vessels[&b].kind.capacity()*0.9{return 0.;}
 self.closure(a,Closure::Open);self.closure(b,Closure::Open);
 self.transfer_liquid_inner(a,b,ml,false)
 }
 pub fn transfer_liquid(&mut self,a:u32,b:u32,ml:f64)->f64{
 if !self.liquid_link_open(a,b){return 0.;}
 self.transfer_liquid_inner(a,b,ml,true)
 }
 pub fn transfer_limit(&self,a:u32,b:u32,sealed:bool)->f64{
 if a==b||(sealed&&!self.liquid_link_open(a,b)){return 0.;}
 let Some(src)=self.vessels.get(&a)else{return 0.;};let Some(dst)=self.vessels.get(&b)else{return 0.;};
 if src.acyl_lesson.is_some()||dst.acyl_lesson.is_some(){return 0.;}
 let mut available=src.liquid_ml().min((dst.kind.capacity()*0.9-dst.volume()).max(0.));
 if sealed&&src.kind.always_open(){let exposed=self.links.iter().filter(|l|l.open&&!l.gas()&&((l.a==a&&l.b==b)||(l.a==b&&l.b==a))).map(|l|l.passive_ports.map_or_else(PortContact::tray_default,|p|p[if l.a==a{0}else{1}]).exposed_volume(src)).fold(0.,f64::max);available=available.min(exposed);}
 if !sealed||dst.closure==Closure::Open{return available;}
 let mut lo=0.;let mut hi=available;
 for _ in 0..32{
 let n=(lo+hi)*0.5;
 let incoming=if src.kind.always_open(){0.}else{src.inv.phase_total(Phase::Gas)*(n/src.headspace()).min(1.)};
 let temp=(dst.temperature*dst.volume()+src.temperature*n)/(dst.volume()+n).max(1e-12);
 let p=(dst.inv.phase_total(Phase::Gas)+incoming)*IDEAL_GAS_R_J_MOL_K*(temp+273.15)/(dst.headspace()-n).max(1.);
 if p<=MAX_INPUT_PRESSURE_KPA{lo=n;}else{hi=n;}
 }
 lo
 }
 fn move_species(&mut self,from:u32,to:u32,s:&str,p:Phase,n:f64)->(f64,f64){
  let (q,g)=self.vessels.get_mut(&from).unwrap().inv.take_with_origin(s,p,n);
  self.vessels.get_mut(&to).unwrap().inv.add_with_origin(s,p,q,g);(q,g)
 }
 fn transfer_liquid_inner(&mut self,a:u32,b:u32,ml:f64,sweep:bool)->f64{
 if a==b||!ml.is_finite()||ml<=0.{return 0.;}
 let Some(src)=self.vessels.get(&a)else{return 0.;};let Some(dst)=self.vessels.get(&b)else{return 0.;};
 let volume: f64=src.inv.species.iter().map(|(s,p)|p[0]*liquid_volume(s).unwrap_or(0.)).sum();
 if volume<=0.{return 0.;}
 let n=ml.min(volume).min(self.transfer_limit(a,b,sweep));
 if n<=0.{return 0.;}
 let f=n/volume;
 let items:Vec<_>=src.inv.species.iter().map(|(s,p)|(s.clone(),p[0]*f)).collect();
 let source_temp=src.temperature;let dst_volume=dst.volume();let dst_liquid=dst.liquid_ml();
 let gas_moves:Vec<_>=if sweep&&!src.kind.always_open(){let frac=(n/src.headspace()).min(1.);src.inv.species.iter().map(|(s,p)|(s.clone(),p[2]*frac)).collect()}else{Vec::new()};
 for (s,q) in gas_moves{self.move_species(a,b,&s,Phase::Gas,q);}
 for(s,q)in items{self.move_species(a,b,&s,Phase::Liquid,q);}
 let dst=self.vessels.get_mut(&b).unwrap();dst.field.sync(&dst.inv,true);dst.sync_layered();dst.motion.turnover=dst.motion.turnover.max(0.75*(n/(dst_volume+n).max(1e-12)).sqrt());dst.resize_thermal(dst_liquid,dst.temperature);dst.resize_thermal(dst.liquid_ml(),source_temp);dst.temperature=dst.thermal.mean();
 let src=self.vessels.get_mut(&a).unwrap();src.resize_thermal(src.liquid_ml(),src.temperature);src.field.sync(&src.inv,false);src.sync_layered();src.update_ph();self.vessels.get_mut(&b).unwrap().update_ph();n
 }
 /// Bounded reduced hydraulic relaxation, not a calibrated hose/slug-flow
 /// solver. A wetted upstream seat supplies liquid; a dry seat cannot draw
 /// liquid from below its opening. No source headspace gas is swept along.
 fn passive_liquid_transfer(&mut self,l:&Link,dt:f64)->f64{
  let Some(ports)=l.passive_ports else{return 0.;};
  let a=&self.vessels[&l.a];let b=&self.vessels[&l.b];
  if !l.drain_route_ok||l.path_length_m<=0.{return 0.;}
  let va=a.liquid_ml();let vb=b.liquid_ml();
  let ha=ports[0].depth(a,va);let hb=ports[1].depth(b,vb);
  // Use registered mass/volume when available, otherwise a nominal reduced
  // liquid head. This is a game-scale conductance, not a measured flow rate.
  let density=|v:&Vessel,ml:f64|->f64{
   if ml<=1e-9{return 1000.;}
   let registry=crate::substance_registry::registry().ok();let mut mass=0.;let mut known=0.;
   for(s,p)in &v.inv.species{if let Some(vol)=liquid_volume(s){let q=p[0];if q<=0.{continue;}if let Some(m)=registry.and_then(|r|r.by_name(s)).and_then(|r|r.molar_mass_g_mol){mass+=q*m;known+=q*vol;}}}
   if known>1e-9{(mass/known).clamp(100.,3000.)}else{1000.}
  };
  let ra=density(a,va);let rb=density(b,vb);
  let ma=a.gas_pressure()-b.gas_pressure()+(ra*ha-rb*hb)*0.00980665;
  let rho=if ports[0].wet(a)&&ports[1].wet(b){(ra+rb)*0.5}else if ports[0].wet(a){ra}else{rb};
  let drive=ma+rho*0.00980665*l.drain_head_m;
  let forward=drive>0.;
  let (from,to,src,dst,src_port,dst_port,rs,rd,head)=if forward{(l.a,l.b,a,b,ports[0],ports[1],ra,rb,l.drain_head_m)}else{(l.b,l.a,b,a,ports[1],ports[0],rb,ra,-l.drain_head_m)};
  if drive.abs()<1e-9||!src_port.wet(src){return 0.;}
  let available=src_port.exposed_volume(src).min(dst.allowable_fill_ml());
  if available<=1e-7{return 0.;}
  let mu_factor=src.liquid_viscosity_pa_s().map_or(0.2,|mu|(0.001/mu.max(0.0001)).clamp(0.02,1.));
  let length_factor=(0.10/l.path_length_m.max(0.10)).clamp(0.05,1.);
  let rate=20.*drive.abs()/(drive.abs()+10.)*length_factor*mu_factor;
  let mut q=(rate*dt).min(available);
  // Don't overshoot pressure/head equilibrium, even at accelerated time.
  // Gas amounts stay unchanged; liquid changes each vessel's headspace.
  let effective_drive=|q:f64|{
   let sp=src.gas_pressure()*src.headspace()/(src.headspace()+q).max(1.);
   let dp=dst.gas_pressure()*dst.headspace()/(dst.headspace()-q).max(1.);
   sp-dp+(rs*src_port.depth(src,src.liquid_ml()-q)-rd*dst_port.depth(dst,dst.liquid_ml()+q)+rho*head)*0.00980665
  };
  if effective_drive(q)<0.{let mut lo=0.;let mut hi=q;for _ in 0..24{let mid=(lo+hi)*0.5;if effective_drive(mid)>0.{lo=mid;}else{hi=mid;}}q=lo;}
  // A warm liquid can also heat the receiver; leave enough headspace at the
  // larger of the two current temperatures within the numerical input domain.
  if dst.closure!=Closure::Open{
   let required=dst.inv.phase_total(Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(src.temperature.max(dst.temperature)+273.15)/MAX_INPUT_PRESSURE_KPA;
   q=q.min((dst.headspace()-required).max(0.));
  }
  let moved=self.transfer_liquid_inner(from,to,q,false);
  if forward{moved}else{-moved}
 }
 fn advance_surface(&mut self,dt:f64){
  let mut incoming:BTreeMap<u32,(f64,f64,bool)>=BTreeMap::new();
  let keys:Vec<_>=self.links.iter().map(|l|(l.a,l.port_a,l.b,l.port_b)).collect();
  let ids:Vec<_>=self.vessels.keys().copied().collect();self.surface.retain(&ids,&keys);
  for l in &self.links{
   let rate=if l.transport_gas(){l.last_gas_mmol_s}else{l.last_liquid_ml_s};
   let (source,dest,port)=if rate>=0.{(l.a,l.b,l.port_b)}else{(l.b,l.a,l.port_a)};
   let inlet=self.vessels[&source].temperature;
   let fluid=self.surface.update_hose((l.a,l.port_a,l.b,l.port_b),inlet,rate,l.transport_gas(),l.path_length_m,l.open,dt);
   // A conservative sensible estimate: the bulk model currently gives no separate
   // gas temperature. Use actual entering flow and source bulk, not a fictional stream.
   if l.open&&l.transport_gas()&&rate.abs()>1e-8&&l.path_length_m>0.{
    let arriving=fluid[if rate>=0.{crate::surface_thermal::BANDS-1}else{0}];
    let x=incoming.entry(dest).or_insert((0.,0.,port==0));x.0+=rate.abs();x.1+=arriving*rate.abs();
   }
  }
  for v in self.vessels.values(){
   if v.kind==VesselKind::Column{self.surface.walls.insert(v.id,crate::surface_thermal::wall_step(self.surface.wall(v.id),v.thermal.temperatures,[false;8],v.gas_pressure()>0.1,dt));}
   else if v.kind==VesselKind::Condenser{let (rate,heat,left)=incoming.get(&v.id).copied().unwrap_or((0.,0.,true)); self.surface.update_condenser(v.id,if rate>0.{heat/rate}else{crate::surface_thermal::ROOM_C},rate,left,v.heat_target,dt);}
   else{let gas_temp=incoming.get(&v.id).filter(|x|x.0>1e-8).map_or(v.temperature,|x|x.1/x.0);self.surface.update_wall(v.id,v.thermal.temperatures,v.liquid_ml()/v.kind.capacity(),gas_temp,v.gas_pressure()>0.1,v.heat_target,dt);}
  }
 }
 /// Common post-composition pass for supported symbolic registry rules. Never
 /// invokes physical kinetics or makes a prediction outside the model scope.
 fn resolve_formal_inventory(&mut self){
  for v in self.vessels.values_mut(){
   if v.closure!=Closure::Open||v.acyl_lesson.is_some()||!v.chemistry||v.kind.cooled(){continue;}
   if let Some(released)=crate::chemistry::formal::apply_present(&mut v.inv){
    for (name,q) in released{*self.boundary.entry(name).or_default()+=q;}
    v.resize_thermal(v.liquid_ml(),v.temperature);v.field.sync(&v.inv,true);v.update_ph();
    v.notice="Formal stoichiometric ledger; released gas recorded, pressure and pH not modeled".into();
   }
  }
 }
 pub fn step(&mut self,dt:f64){
 if !dt.is_finite()||dt<=0.{return;}let dt=dt.min(2.);
 // Advect the measured prior gas traffic into a small temperature-stage
 // boundary; no injected stream or independent inventory is manufactured.
 let mut incoming:BTreeMap<u32,(f64,f64)>=BTreeMap::new();
 for l in &self.links{if l.open && l.transport_gas() && l.last_gas_mmol_s.abs()>1e-10{
  let (from,to)=if l.last_gas_mmol_s>0.{(l.a,l.b)}else{(l.b,l.a)};
  if self.vessels[&to].kind==VesselKind::Column{let rate=l.last_gas_mmol_s.abs();let e=incoming.entry(to).or_default();e.0+=rate;e.1+=rate*self.vessels[&from].temperature;}
 }}
 for v in self.vessels.values_mut(){if v.kind==VesselKind::Column{
  let (q,t)=incoming.get(&v.id).copied().unwrap_or_default();
  let sink=v.heat_target.unwrap_or(25.);
  v.thermal.temperatures=crate::stage_column::advance_temperatures(v.thermal.temperatures,if q>0.{t/q}else{sink},q,sink,dt);
 }v.advance(dt);}
 for (i,l) in self.links.clone().into_iter().enumerate(){
 self.links[i].last_gas_mmol_s=0.;self.links[i].last_liquid_ml_s=0.;self.links[i].last_species.clear();self.links[i].last_generated.clear();
 let exposed=l.pump_ml_s==0.&&l.passive_ports.is_some_and(|p|!p[0].wet(&self.vessels[&l.a])&&!p[1].wet(&self.vessels[&l.b]));
 let gas=l.gas()||exposed;
 self.links[i].last_transport_gas=gas;
 if !l.open{continue;}
 let before_b=self.vessels[&l.b].inv.clone();
 if gas{
 let a=&self.vessels[&l.a];let b=&self.vessels[&l.b];let na=a.inv.phase_total(Phase::Gas);let nb=b.inv.phase_total(Phase::Gas);
 let ca=a.headspace()/(IDEAL_GAS_R_J_MOL_K*(a.temperature+273.15));let cb=b.headspace()/(IDEAL_GAS_R_J_MOL_K*(b.temperature+273.15));
 let delta=((na+nb)*cb/(ca+cb)-nb)*(-(-dt/0.8).exp_m1());
 let (from,to,m)=if delta>=0.{(l.a,l.b,delta)}else{(l.b,l.a,-delta)};
 let src=&self.vessels[&from];let total=src.inv.phase_total(Phase::Gas);
 if total>0.{
 let moves:Vec<_>=src.inv.species.iter().map(|(s,p)|(s.clone(),p[2]*(m/total).min(1.))).collect();
 for(s,q)in moves{self.move_species(from,to,&s,Phase::Gas,q);}
 }
 // Equal-pressure gas exchange also diffuses composition.
 let a=&self.vessels[&l.a];let b=&self.vessels[&l.b];
 let alpha=-(-dt/5.).exp_m1();
 let names:std::collections::BTreeSet<_>=a.inv.species.keys().chain(b.inv.species.keys()).cloned().collect();
 for s in names{let a=&self.vessels[&l.a];let b=&self.vessels[&l.b];let na=a.inv.get(&s,Phase::Gas);let nb=b.inv.get(&s,Phase::Gas);let q=((na+nb)*cb/(ca+cb)-nb)*alpha;
 if q>=0.{self.move_species(l.a,l.b,&s,Phase::Gas,q);}else{self.move_species(l.b,l.a,&s,Phase::Gas,-q);}}
 self.links[i].last_gas_mmol_s=(self.vessels[&l.b].inv.phase_total(Phase::Gas)-nb)/dt;
 }else{
 let pump_limit=|src:&Vessel,index:usize,q:f64| if src.kind.always_open(){q.min(l.passive_ports.map_or_else(PortContact::tray_default,|p|p[index]).exposed_volume(src))}else{q};
 let moved=if l.pump_ml_s>0.{self.transfer_liquid(l.a,l.b,pump_limit(&self.vessels[&l.a],0,l.pump_ml_s*dt))}
 else if l.pump_ml_s<0.{-self.transfer_liquid(l.b,l.a,pump_limit(&self.vessels[&l.b],1,-l.pump_ml_s*dt))}
 else if self.vessels[&l.a].kind.cooled()&&l.port_a==3{self.transfer_liquid_inner(l.a,l.b,crate::surface_thermal::gravity_rate_ml_s(l.drain_head_m,l.drain_route_ok)*dt,true)}
 else if self.vessels[&l.b].kind.cooled()&&l.port_b==3{-self.transfer_liquid_inner(l.b,l.a,crate::surface_thermal::gravity_rate_ml_s(-l.drain_head_m,l.drain_route_ok)*dt,true)}
 else{self.passive_liquid_transfer(&l,dt)};
 self.links[i].last_liquid_ml_s=moved/dt;
 }
 let after=&self.vessels[&l.b].inv;
 self.links[i].last_species=after.delta_rates(&before_b,dt);
 let link=&mut self.links[i];for (name,q) in &link.last_species{let a=before_b.generated.get(name).copied().unwrap_or([0.;3]);let b=after.generated.get(name).copied().unwrap_or([0.;3]);let g=std::array::from_fn(|j|{if q[j].abs()<=1e-12{return 0.;}let f=(b[j]-a[j])/dt/q[j];if (-1e-8..=1.+1e-8).contains(&f){f.clamp(0.,1.)}else{-1.}});link.last_generated.insert(name.clone(),g);}

 }
 for v in self.vessels.values_mut(){v.ambient_flow_mmol_s=0.;v.ambient_species.clear();if v.closure==Closure::Open{
 let before_inv=v.inv.clone();let before=v.inv.phase_total(Phase::Gas);let total=v.reference_air_mmol();
 // Reduced atmospheric boundary for active boiling, not a pressure-vessel
 // transient. Steam and displaced gas leave together; the ledger records
 // every species and keeps the existing ordinary subcooled exchange.
 if v.boiling_latent_j>0.{
  let gas=v.inv.phase_total(Phase::Gas);let fraction=((gas-total).max(0.)/gas.max(1e-12)).clamp(0.,1.);
  if fraction>0.{
   let out:Vec<_>=v.inv.species.iter().filter(|(_,p)|p[2]>0.).map(|(s,p)|(s.clone(),p[2]*fraction)).collect();
   for (s,q) in out{v.inv.add(&s,Phase::Gas,-q);*self.boundary.entry(s).or_default()+=q;}
  }
 }
 let vapor=v.inv.get("Water",Phase::Gas);
 // Open boundary has finite ingress/egress; water vapor exchange first.
 let ambient_vapor=(crate::atmosphere::AIR_REFERENCE_WATER_VAPOR_PA/1000.)*v.headspace()/(IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15));
 let leak=if v.boiling_latent_j>0.{0.}else{(vapor-ambient_vapor)*(-(-dt/6.).exp_m1())};v.inv.add("Water",Phase::Gas,-leak);*self.boundary.entry("Water".into()).or_default()+=leak;
 let vapor=v.inv.species.iter().filter(|(s,_)|crate::mixture_vle::pure_psat_kpa(s,v.temperature).is_some()).map(|(_,p)|p[2]).sum::<f64>();
 let names:std::collections::BTreeSet<_>=v.inv.species.keys().cloned().chain(AIR.map(str::to_string)).collect();
 let alpha=if v.boiling_latent_j>0.{1.}else{-(-dt/2.).exp_m1()};
 let mut targets=BTreeMap::new();for(s,f)in AIR.into_iter().zip(DRY_AIR_MOLE_FRACTIONS){targets.insert(s.to_string(),(total-vapor).max(0.)*f);}
 for s in names{
 if s=="Water"{continue;}let n=v.inv.get(&s,Phase::Gas);let change=(targets.remove(&s).unwrap_or(0.)-n)*alpha;
 v.inv.add(&s,Phase::Gas,change);*self.boundary.entry(s).or_default()-=change;
 }
 v.ambient_flow_mmol_s=(v.inv.phase_total(Phase::Gas)-before)/dt;
 for (s,r) in v.inv.delta_rates(&before_inv,dt){if r[2].abs()>1e-12{v.ambient_species.insert(s,r[2]);}}
 }v.nearfield.advance(dt,&v.ambient_species);v.update_ph();}
 self.resolve_formal_inventory();
 self.advance_surface(dt);
 self.time+=dt;
 }
}

#[cfg(test)]
mod expanded_phase_tests{
 use super::*;
 #[test] #[ignore="manual performance benchmark"] fn cold_phase_tick_benchmark(){
  fn world()->Sandbox{
   let mut w=Sandbox::default();
   for (name,closure) in [("Water",Closure::Open),("Water",Closure::Sealed),("Ethanol",Closure::Open),("Acetone",Closure::Sealed)]{
    let id=w.add_vessel(VesselKind::Beaker).unwrap();w.closure(id,Closure::Open);
    w.add(id,name,Phase::Liquid,80./liquid_volume(name).unwrap());
    w.vessels.get_mut(&id).unwrap().chemistry=false;
    w.closure(id,closure);
   }
   for _ in 0..50{w.step(0.05);}
   w
  }
  for _ in 0..3{
   let mut w=world();let start=std::time::Instant::now();
   for _ in 0..1000{w.step(0.05);for v in w.vessels.values(){std::hint::black_box(v.boiling_visual());std::hint::black_box(v.bubble_diagnostic());}}
   println!("cold 4000 vessel ticks + diagnostics {:?} signature {:?}",start.elapsed(),w.vessels.values().map(|v|(v.temperature.to_bits(),v.gas_pressure().to_bits(),v.liquid_ml().to_bits(),v.boiling_latent_j.to_bits())).collect::<Vec<_>>());
  }
 }
 #[test]fn fluorescence_is_local_and_conserves_analytical_total(){
  let mut s=Sandbox::default();let id=s.add_vessel(VesselKind::Beaker).unwrap();s.add(id,"Water",Phase::Liquid,120.*WATER_MMOL_PER_ML);s.add(id,"Quinine",Phase::Liquid,0.003);{let v=s.vessels.get_mut(&id).unwrap();let inv=v.inv.clone();v.field.initialize_uniform(&inv);}
  let v=&s.vessels[&id];let before=v.fluorescence_field(365.);let peak=|f:&[f32]|f.chunks_exact(6).map(|x|x[5]).fold(0.,f32::max);
  let original=peak(&before);s.add(id,"Acetic acid",Phase::Liquid,1.2);
  let v=&s.vessels[&id];let after=v.fluorescence_field(365.);assert!(peak(&after)>original*8.);assert!(after.chunks_exact(6).any(|x|x[5]<original*1.1));assert!((v.inv.get("Quinine",Phase::Liquid)-0.003).abs()<1e-12);
 }

 #[test]fn registry_symbolic_rule_runs_on_engine_tick(){
  let mut sim=Sandbox::default();let id=sim.add_vessel(VesselKind::Beaker).unwrap();
  sim.closure(id,Closure::Open);
  let v=sim.vessels.get_mut(&id).unwrap();v.inv.reaction_add("Potassium",Phase::Solid,0.5);v.inv.reaction_add("Water",Phase::Liquid,10.);
  sim.step(0.1);
  let v=&sim.vessels[&id];assert!(v.inv.get("Potassium hydroxide",Phase::Liquid)>0.);assert_eq!(v.inv.get("Potassium",Phase::Solid),0.);
  let emitted=v.inv.formal_released["Hydrogen"];sim.step(0.1);assert_eq!(sim.vessels[&id].inv.formal_released["Hydrogen"],emitted);
 }


 // Registered normalized vessel kinds are enumerated by the same index
 // decoder as the UI, so new kinds inherit this fixture automatically.
 fn thermal_fixture(kind:VesselKind,closure:Closure,target:f64)->(Sandbox,u32){
  let mut w=Sandbox::default();let id=w.add_vessel(kind).unwrap();
  w.closure(id,Closure::Open);
  w.add(id,"Water",Phase::Liquid,kind.capacity().min(250.)*0.20*WATER_MMOL_PER_ML);
  for _ in 0..12{w.step(0.5);}
  let v=w.vessels.get_mut(&id).unwrap();
  v.temperature=95.;v.thermal.temperatures=[95.;8];
  v.heat_target=Some(if kind.cooled(){15.}else{target});v.stir=0.65;
  w.closure(id,closure);
  (w,id)
 }
 fn water_ledger(w:&Sandbox)->f64{
  w.vessels.values().map(|v|v.inv.total("Water")).sum::<f64>()+w.boundary.get("Water").copied().unwrap_or(0.)
 }
 #[test]fn iapws_water_reference_and_latent_contract(){
  // IAPWS SR1-86 saturation table; NISTIR 5078 Table 1 / DOI
  // 10.6028/NIST.IR.5078: temperature C, pressure kPa, latent kJ/kg.
  for (t,p,h) in [(40.,7.38494,2406.0),(60.,19.9464,2357.7),(90.,70.182,2282.5),(100.,101.418,2256.4),(110.,143.38,2229.6),(150.,476.16,2113.7),(180.,1002.8,2014.2),(190.,1255.2,1977.9),(200.,1554.9,1939.7)]{
   let actual=Vessel::water_vapor_pressure(t);
   assert!((actual-p).abs()<0.55,"IAPWS t={t} expected={p}, actual={actual}");
   let latent=crate::mixture_vle::water_latent_j_mmol(t).unwrap();
   assert!((latent-h*0.01801528).abs()<0.15);
  }
  assert!(crate::mixture_vle::water_latent_j_mmol(201.).is_none());
 }
 #[test]fn thermal_vessel_contract_all_registered_open_and_sealed(){
  let mut count=0;
  for kind in (0..=255).filter_map(VesselKind::from_index){
   for closure in [Closure::Open,Closure::Sealed]{
    if kind.always_open()&&closure!=Closure::Open{continue;}
    let (mut w,id)=thermal_fixture(kind,closure,200.);let initial=w.vessels[&id].inv.total("Water");
    let ledger=water_ledger(&w);let initial_pressure=w.vessels[&id].gas_pressure();
    let mut cue:f64=0.;let mut latent=0.;
    for _ in 0..if closure==Closure::Sealed&&!kind.cooled(){720}else{180}{
     w.step(0.5);let v=&w.vessels[&id];
     assert!((water_ledger(&w)-ledger).abs()<1e-6);
     // Internal vapor pressure from heating is not manual compressed-gas input.
     assert!(v.gas_pressure().is_finite()&&v.gas_pressure()<2000.);
     if closure==Closure::Open&&!kind.cooled()&&v.inv.total("Water")<initial*0.5{break;}
     cue=cue.max(v.boiling_visual());latent+=v.boiling_latent_j;
    }
    let v=&w.vessels[&id];let loss=initial-v.inv.total("Water");
    println!("{:?} {:?} t={:.2} p={:.2} loss={:.3} cue={:.3} latent={:.2}",kind,closure,v.temperature,v.gas_pressure(),loss,cue,latent);
    assert!(v.temperature.is_finite());
    if closure==Closure::Sealed{assert!(loss.abs()<1e-7);}
    if kind.cooled(){assert_eq!(cue,0.);assert_eq!(latent,0.);}
    else if closure==Closure::Open{
     assert!(v.temperature<=100.2&&v.temperature>96.,"atmospheric water: t={}",v.temperature);
     assert!(loss>0.&&cue>0.015&&latent>0.);
     assert!((v.gas_pressure()-101.325).abs()<2.);
    }else{
     assert!(v.temperature>190.&&v.temperature<=WATER_THERMAL_LIMIT_C);
     assert!(v.gas_pressure()>initial_pressure&&v.gas_pressure()>1300.);
     let partial=v.inv.get("Water",Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15)/v.headspace();
     assert!((partial-Vessel::water_vapor_pressure(v.temperature)).abs()<3.&&v.boiling_visual()<0.02);
    }
    count+=1;
   }
  }
  assert!(count>=14);println!("Vessel closure scenarios: {count}");
 }
 #[test]fn open_tray_ports_and_inventory_contract(){
  let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::OpenTray).unwrap();let b=w.add_vessel(VesselKind::Beaker).unwrap();let c=w.add_vessel(VesselKind::Beaker).unwrap();
  assert_eq!(w.vessels[&a].closure,Closure::Open);assert!(!w.closure(a,Closure::Sealed));assert!(!w.closure(a,Closure::Vacuum));assert!(!w.connect(a,0,b,0));assert!(!w.connect(a,1,b,1));
  w.closure(b,Closure::Open);w.closure(c,Closure::Open);w.add(a,"Water",Phase::Liquid,300.*WATER_MMOL_PER_ML);let ledger=water_ledger(&w);
  assert!(w.connect(a,2,b,2));assert!(w.connect(a,3,c,3));assert!(w.set_link_port_geometry(0,0.05,12.,0.1,10.));assert!(w.set_link_port_geometry(1,0.05,12.,0.1,10.));
  assert!(w.set_pump(0,20.));assert!(w.set_pump(1,20.));for _ in 0..200{w.step(0.1);assert!(w.links.iter().all(|l|l.last_species.values().all(|rates|rates[2].abs()<1e-10)));}
  assert!(w.vessels[&b].water_ml()>20.&&w.vessels[&c].water_ml()>20.);assert!((w.vessels[&a].liquid_ml()-110.).abs()<1.);assert!((water_ledger(&w)-ledger).abs()<1e-6);
  let saved=w.scenario_state();assert!(Sandbox::from_scenario(saved.clone(),None).is_ok());let mut invalid=saved;invalid.vessels[0].closure=Closure::Sealed;assert!(Sandbox::from_scenario(invalid,None).is_err());
 }
 #[test]fn connected_thermal_contract_open_or_closed_receiver(){
  for receiving in [Closure::Open,Closure::Sealed]{
   let (mut w,a)=thermal_fixture(VesselKind::Flask,Closure::Sealed,110.);
   let b=w.add_vessel(VesselKind::Condenser).unwrap();w.closure(b,receiving);
   let ledger=water_ledger(&w);let initial=w.vessels[&a].inv.total("Water");
   assert!(w.connect(a,0,b,0));
   let mut traffic:f64=0.;
   for _ in 0..120{w.step(0.5);traffic=traffic.max(w.links[0].last_gas_mmol_s.abs());assert!((water_ledger(&w)-ledger).abs()<1e-6);}
   let a=&w.vessels[&a];let b=&w.vessels[&b];
   println!("Connected {:?}: source={} kPa receiver={} kPa transferred={} mmol peak={}",receiving,a.gas_pressure(),b.gas_pressure(),b.inv.total("Water"),traffic);
   assert!(a.inv.total("Water")<initial&&b.inv.total("Water")>0.&&traffic>0.);
   assert!(a.gas_pressure()<MAX_INPUT_PRESSURE_KPA&&b.gas_pressure()<MAX_INPUT_PRESSURE_KPA);
   if receiving==Closure::Sealed{assert!((a.inv.total("Water")+b.inv.total("Water")-initial).abs()<1e-6);}
  }
 }
 #[test]fn all_registry_normal_boilers_share_open_and_closed_fixture(){
  let phase=crate::mixture_vle::phase_registry().unwrap();
  let mut count=0;
  for spec in &phase.pure{
   let name=spec.name.as_str();
   if name=="Water"{continue;} // separately exercised across every vessel type
   let Some(ts)=crate::mixture_vle::saturation_temperature(name,101.325)else{continue;};
   for closure in [Closure::Open,Closure::Sealed]{
    let mut w=Sandbox::default();let id=w.add_vessel(VesselKind::Flask).unwrap();
    w.closure(id,Closure::Open);
    let qty=20./liquid_volume(name).unwrap();
    w.add(id,name,Phase::Liquid,qty);
    let v=w.vessels.get_mut(&id).unwrap();
    // Start near the normal point to check the phase/energy/boundary contract
    // quickly; this is a virtual numerical fixture, not an experiment recipe.
    v.temperature=ts-1.;v.resize_thermal(v.liquid_ml(),ts-1.);v.thermal.temperatures=[ts-1.;8];
    let cap=v.thermal_source_limit();
    v.heat_target=Some(cap);v.chemistry=false;
    w.closure(id,closure);
    let before=w.vessels[&id].inv.total(name);
    let mut heat=0.;let mut cue:f64=0.;
    for _ in 0..80{w.step(0.5);let v=&w.vessels[&id];heat+=v.boiling_latent_j;cue=cue.max(v.boiling_visual());}
    let v=&w.vessels[&id];
    let loss=before-v.inv.total(name);
    println!("pure {name} {closure:?} t={:.3} bp={ts:.3} loss={loss:.5} cue={cue:.3} latent={heat:.3}",v.temperature);
    assert!(v.temperature.is_finite()&&v.gas_pressure().is_finite());
    if closure==Closure::Open{
      assert!(loss>0.001&&heat>0.&&cue>0.02,"{name}: open did not boil");
      if v.liquid_ml()>0.05{assert!((v.temperature-ts).abs()<5.,"{name}: retained liquid not near normal boiling");}
    }else{
      assert!(loss.abs()<1e-7,"{name}: sealed mass loss");
      assert!(v.gas_pressure()>101.325&&v.temperature>ts,"{name}: closed thermal pressure");
    }
    let restored=Sandbox::from_scenario(w.scenario_state(),None).unwrap();
    assert!((restored.vessels[&id].temperature-v.temperature).abs()<1e-8);
    count+=1;
   }
  }
  assert!(count>=28);
 }
 #[test]fn dilute_water_guard_rejects_concentrated_and_unknown_liquids(){
  let mut v=Vessel::new(0,VesselKind::Beaker);v.inv.add("Water",Phase::Liquid,5000.);
  v.inv.add("Acetic acid",Phase::Liquid,0.05);assert!(v.dilute_water_limit());
  v.inv.add("Acetic acid",Phase::Liquid,100.);assert!(!v.dilute_water_limit());assert_eq!(v.thermal_source_limit(),95.);
  let mut v=Vessel::new(0,VesselKind::Beaker);v.inv.add("Water",Phase::Liquid,5000.);
  v.inv.add("Unknown solvent",Phase::Liquid,0.001);assert!(!v.dilute_water_limit());assert_eq!(v.thermal_source_limit(),95.);
  let mut v=Vessel::new(0,VesselKind::Beaker);v.inv.add("Ethanol",Phase::Liquid,5000.);assert_eq!(v.thermal_source_limit(),110.);
  let mut v=Vessel::new(0,VesselKind::Condenser);v.inv.add("Water",Phase::Liquid,5000.);assert_eq!(v.thermal_source_limit(),110.);
 }
 #[test]fn foam_dilute_water_boils_open_and_retains_water_sealed(){
  // Actual first foam station, before the user sets the heater.
  fn charge(sealed:bool,mixture:bool)->(Sandbox,u32){
   let mut world=Sandbox::default();let id=world.add_vessel(VesselKind::Beaker).unwrap();
   world.closure(id,Closure::Open);
   world.add(id,"Water",Phase::Liquid,90.*WATER_MMOL_PER_ML);
   if mixture {
    world.add(id,"Bromothymol blue",Phase::Liquid,0.001);
    world.add(id,"Acetic acid",Phase::Liquid,0.05);
    world.add(id,"Calcium carbonate",Phase::Solid,2.4);
    world.add(id,"Citric acid",Phase::Solid,1.6);
   }
   let v=world.vessels.get_mut(&id).unwrap();v.heat_target=Some(v.thermal_source_limit().min(200.));
   for _ in 0..20{world.step(0.5);}
   if sealed{world.closure(id,Closure::Sealed);}
   (world,id)
  }
  for (sealed,mixture) in [(false,false),(false,true),(true,false),(true,true)]{
   let (mut world,id)=charge(sealed,mixture);
   let v=&world.vessels[&id];let initial=v.inv.total("Water");
   assert!(v.thermal_source_limit()>100.,"95 C gate on dilute charge");
   let mut peak:f64=0.;let mut energy:f64=0.;
   for _ in 0..if sealed{1200}else{360}{world.step(0.5);let v=&world.vessels[&id];peak=peak.max(v.boiling_visual());energy+=v.boiling_latent_j;}
   let v=&world.vessels[&id];let loss=initial-v.inv.total("Water");
   println!("sealed={sealed} mixture={mixture} T={} P={} loss_mmol={loss} cue={peak} latent_J={energy} generated_fraction={}",v.temperature,v.gas_pressure(),v.inv.generated_fraction("Water",Phase::Liquid));
   assert!(v.temperature>98.&&v.temperature<=WATER_THERMAL_LIMIT_C);
   if sealed{
    assert!(loss.abs()<1e-7);assert!(v.temperature>190.&&v.boiling_visual()<0.02);
    let psat=Vessel::water_vapor_pressure(v.temperature);
    let partial=v.inv.get("Water",Phase::Gas)*IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15)/v.headspace();
    let noncondensables=v.gas_pressure()-partial;
    assert!((partial-psat).abs()<2.&&noncondensables>100.);
    println!("sealed equilibrium: water partial={partial:.3} kPa air={noncondensables:.3} kPa total={:.3} kPa",v.gas_pressure());
    let restored=Sandbox::from_scenario(world.scenario_state(),None).unwrap();
    assert!((restored.vessels[&id].temperature-v.temperature).abs()<1e-9);
    assert!((restored.vessels[&id].gas_pressure()-v.gas_pressure()).abs()<1e-9);
   }
   else{assert!(loss>10.&&peak>0.05&&energy>0.);}
   if mixture{assert!(v.inv.generated_fraction("Water",Phase::Liquid)<0.005);}
  }
 }

 #[test]fn ethanol_exchanges_phase_but_cold_start_does_not_boil(){
  let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add("Ethanol",Phase::Liquid,1000.);
  v.advance(0.1);assert!(v.inv.get("Ethanol",Phase::Gas)>0.);
  assert_eq!(v.boiling_visual(),0.);assert!((v.inv.total("Ethanol")-1000.).abs()<1e-8);
  v.closure=Closure::Open;v.temperature=78.;v.thermal.temperatures=[78.;8];v.thermal.temperatures[0]=85.;v.heat_target=Some(90.);
  v.volatile_rates.insert("Ethanol".into(),-0.1);
  assert!(v.boiling_visual()>0.);
 }
 #[test]fn flash_boiling_uses_actual_open_pressure_for_supported_liquids(){
  for (name,t) in [("Water",105.),("Ethanol",84.)]{
   let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add(name,Phase::Liquid,1000.);
   v.closure=Closure::Open;v.temperature=t;v.thermal.temperatures=[t;8];v.heat_target=None;
   v.volatile_rates.insert(name.into(),-0.1);assert!(v.boiling_visual()>0.05,"{name}");
   v.volatile_rates.clear();assert!(v.boiling_visual()>0.05); // bulk superheat is not erased by zero net exchange
  }
 }
 #[test]fn closed_superheat_and_open_boundary_cue_are_distinct(){
  let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add("Water",Phase::Liquid,1000.);
  v.closure=Closure::Sealed;v.temperature=105.;v.thermal.temperatures=[105.;8];v.heat_target=Some(110.);
  let saturated=Vessel::water_vapor_pressure(v.temperature);
  let fill_factor=v.headspace()/(IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15));
  v.inv.add("Water",Phase::Gas,saturated*fill_factor);
  v.inv.add("Nitrogen",Phase::Gas,101.325*fill_factor);
  assert_eq!(v.boiling_visual(),0.); // retained noncondensable gas matters
  v.closure=Closure::Open;assert!(v.boiling_visual()>0.7);
 }
 #[test]fn heated_water_latent_debit_is_energy_limited(){
  let mut c=crate::sandbox_thermal::ThermalColumn::default();
  c.resize(100.,105.);
  let ts=crate::mixture_vle::saturation_temperature("Water",101.325).unwrap();
  assert!((ts-100.).abs()<0.15);
  let latent=crate::mixture_vle::water_latent_j_mmol(ts).unwrap();
  assert!((latent-40.65).abs()<0.3);
  let before=c.sensible_j();let available=c.superheat_j(ts);
  let debit=c.debit_phase_heat(available*2.,ts);
  assert!((debit-available).abs()<1e-7);
  assert!((before-c.sensible_j()-debit).abs()<1e-7);
  assert!((c.mean()-ts).abs()<1e-8);
 }
 #[test]fn closed_water_bubbles_can_exist_without_net_phase_exchange(){
  let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add("Water",Phase::Liquid,1000.);
  v.closure=Closure::Sealed;v.temperature=90.;v.thermal.temperatures=[90.;8];v.thermal.temperatures[0]=100.;v.heat_target=Some(105.);
  let fill_factor=v.headspace()/(IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15));
  v.inv.add("Water",Phase::Gas,Vessel::water_vapor_pressure(v.temperature)*fill_factor);
  assert!(v.boiling_visual()>0.1);
  v.heat_target=None;v.thermal.temperatures=[90.;8];
  assert_eq!(v.boiling_visual(),0.);
 }
 #[test]fn known_viscosity_and_unknown_mixture(){
  let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add("Water",Phase::Liquid,1000.);
  let mu=v.liquid_viscosity_pa_s().unwrap();v.inv.add("Glycerol",Phase::Liquid,1000.);
  assert!(v.liquid_viscosity_pa_s().unwrap()>mu*5.);v.inv.add("Ethanol",Phase::Liquid,100.);
  assert!(v.liquid_viscosity_pa_s().is_none());
 }
 #[test]fn water_cold_start_is_not_nucleate_boiling(){
  let mut v=Vessel::new(0,VesselKind::Flask);v.inv.add("Water",Phase::Liquid,1000.);
  v.advance(0.1);assert!(v.inv.get("Water",Phase::Gas)>0.);assert_eq!(v.boiling_visual(),0.);
 }
 #[test]fn soluble_crystals_dissolve_and_regrow_conservatively(){
  for (name,amount,hot,cold) in [("Sucrose",305.,48.,21.),("Potassium sulfate",64.,75.,27.)]{
   let mut v=Vessel::new(0,VesselKind::Beaker);
   let water=if name=="Sucrose"{45.}else{65.};
   v.inv.add("Water",Phase::Liquid,water*WATER_MMOL_PER_ML);
   v.inv.add(name,Phase::Solid,amount);
   v.resize_thermal(v.liquid_ml(),hot);v.temperature=hot;v.thermal.temperatures=[hot;8];
   for _ in 0..160{v.advance(0.1);}
   let hot_solid=v.inv.get(name,Phase::Solid);
   v.temperature=cold;v.thermal.temperatures=[cold;8];
   for _ in 0..160{v.advance(0.1);}
   let grown=v.inv.get(name,Phase::Solid);
   assert!(grown>hot_solid+1.,"{name}: {hot_solid} -> {grown}");
   assert!((v.inv.total(name)-amount).abs()<1e-8);
   let (_,mm)=crate::crystallization::extra_crystal_material(name).unwrap();
   assert!((v.extra_crystals[name].total_kg()-grown*mm/1000.).abs()<1e-10);
  }
 }
}

#[cfg(test)]
mod provenance_tests {
 use super::*;
 #[test] fn mixed_origin_survives_phase_and_transfer(){
  let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();let b=w.add_vessel(VesselKind::Beaker).unwrap();
  let inv=&mut w.vessels.get_mut(&a).unwrap().inv;inv.add("Water",Phase::Liquid,60.);inv.reaction_add("Water",Phase::Liquid,40.);
  inv.shift("Water",Phase::Liquid,Phase::Gas,20.);assert!((inv.generated_fraction("Water",Phase::Gas)-0.4).abs()<1e-10);inv.shift("Water",Phase::Gas,Phase::Liquid,20.);
  w.vessels.get_mut(&b).unwrap().inv.add("Water",Phase::Liquid,50.);
  assert!(w.pour_open(a,b,50.*liquid_volume("Water").unwrap())>0.);
  assert!((w.vessels[&a].inv.generated_amount("Water",Phase::Liquid)-20.).abs()<1e-9);
  assert!((w.vessels[&b].inv.generated_fraction("Water",Phase::Liquid)-0.2).abs()<1e-9);
  let loaded=Sandbox::from_scenario(w.scenario_state(),None).unwrap();assert!((loaded.vessels[&b].inv.generated_fraction("Water",Phase::Liquid)-0.2).abs()<1e-9);
 }
 #[test] fn pipe_reports_mixed_origin(){
  let mut w=Sandbox::default();let a=w.add_vessel(VesselKind::Beaker).unwrap();let b=w.add_vessel(VesselKind::Beaker).unwrap();
  let inv=&mut w.vessels.get_mut(&a).unwrap().inv;inv.add("Water",Phase::Liquid,60.);inv.reaction_add("Water",Phase::Liquid,40.);
  assert!(w.connect(a,2,b,2));assert!(w.set_pump(0,0.2));w.step(0.1);
  assert!((w.links[0].last_generated["Water"][0]-0.4).abs()<1e-8);
  assert!((w.vessels[&b].inv.generated_fraction("Water",Phase::Liquid)-0.4).abs()<1e-8);
 }
 #[test] fn reversible_reaction_regenerates_preexisting_water(){
  let mut v=Vessel::new(0,VesselKind::Beaker);v.inv.add("Water",Phase::Liquid,100.);v.inv.add("Ethyl acetate",Phase::Liquid,100.);
  for _ in 0..100{v.advance(0.1);}
  assert!(v.inv.get("Water",Phase::Liquid)<100.);assert!(v.inv.generated_fraction("Acetic acid",Phase::Liquid)>0.99);
  assert_eq!(v.inv.generated_amount("Water",Phase::Liquid),0.);
  v.inv.add("Acetic acid",Phase::Liquid,300.);v.inv.add("Ethanol",Phase::Liquid,300.);
  for _ in 0..100{v.advance(0.1);}
  let f=v.inv.generated_fraction("Water",Phase::Liquid);assert!(f>0.1&&f<1.,"fraction {f}");
 }
 #[test] fn consumed_and_restored_identity_is_generated(){let mut i=Inventory::default();i.add("Water",Phase::Liquid,3.);i.reaction_add("Water",Phase::Liquid,-3.);i.reaction_add("Water",Phase::Liquid,2.);assert_eq!(i.generated_fraction("Water",Phase::Liquid),1.);}
}
