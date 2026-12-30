//! Read-only, inventory-backed film optics; not a spreading-rate solver.
use crate::sandbox::{Vessel,Phase,Closure,liquid_volume};
#[derive(Clone, Debug)]
pub struct SurfaceFilm {pub material:String,pub millilitres:f64,pub ior:f64,pub substrate_ior:f64,pub spreading_n_m:f64,pub coherence:f64}
/// Only a supported immiscible ordered pair, lighter film, positive spreading
/// coefficient and quiescent room-temperature conditions. Pure reference
/// properties are a bounded optical proxy in the pair's recorded domain.
pub fn surface_film(v:&Vessel)->Option<SurfaceFilm>{
 if v.closure!=Closure::Open || !(20.0..=30.0).contains(&v.temperature) {return None;}
 let mut names=v.inv.species.iter().filter(|(name,a)|a[0]>1e-8 && liquid_volume(name).is_some() && !matches!(name.as_str(),"Nitrogen"|"Oxygen"|"Argon"|"Carbon dioxide")).map(|(n,_)|n.as_str());
 let a=names.next()?;let b=names.next()?;if names.next().is_some(){return None;}
 // Do not assume physical behavior from a missing pair.
 let r=crate::substance_registry::registry().ok()?;
 let pair=r.candidates(&[a,b]).into_iter().find(|p|p.model_kind.as_deref()==Some("liquid-dispersion") && p.temperature_min_k.is_some_and(|t|v.temperature+273.15>=t)&&p.temperature_max_k.is_some_and(|t|v.temperature+273.15<=t))?;
 let get=|name,key|r.property(name,key).map(|p|p.value);
 let (film,base)=if get(a,"density_kg_m3")?<get(b,"density_kg_m3")?{(a,b)}else{(b,a)};
 let spreading=get(base,"surface_tension_n_m")?-get(film,"surface_tension_n_m")?-pair.interfacial_tension_n_m?;
 if spreading<=0.{return None;}
 let oil=v.inv.get(film,Phase::Liquid)*liquid_volume(film)?;
 let water=v.inv.get(base,Phase::Liquid)*liquid_volume(base)?;
 // The display is confined to a trace free-surface coating, not a bulk
 // colored oil layer. Other phase geometry stays on the layered-liquid path.
 if water<=1. || oil<=1e-8 || oil/water>0.001{return None;}
 // Do not conjure a coherent film from droplets suspended in the bulk.
 // The existing layered/emulsion inventory is authoritative.
 let (surface_oil, agitation)=if let Some(layers)=v.layered.as_ref(){
  let top:Vec<_>=layers.cells.iter().rev().filter(|c|c.ml.iter().sum::<f64>()>1e-8).take(3).collect();
  let oil_index=crate::layered_liquid::NAMES.iter().position(|&n|n==film)?;
  (top.iter().map(|c|c.ml[oil_index]).sum::<f64>().min(oil),top.iter().map(|c|c.agitation).fold(0.,f64::max))
 }else{(oil,0.)};
 let agitation=agitation.max(v.stir).max(v.motion.swirl);
 let coherence=(1.-agitation*2.7).clamp(0.,1.);
 Some(SurfaceFilm{material:film.into(),millilitres:surface_oil,ior:get(film,"refractive_index")?,substrate_ior:get(base,"refractive_index")?,spreading_n_m:spreading,coherence})
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn supported_surface_pair_not_unknown_or_stirred(){
  use crate::sandbox::{Sandbox,VesselKind};
  let mut w=Sandbox::default();let id=w.add_vessel(VesselKind::Beaker).unwrap();
  w.closure(id,Closure::Open);w.add(id,"Water",Phase::Liquid,5000.);
  assert!(surface_film(&w.vessels[&id]).is_none());
  w.add(id,"Silicone oil",Phase::Liquid,0.02);
  let v=w.vessels.get_mut(&id).unwrap();let f=surface_film(v).unwrap();
  assert_eq!(f.material,"Silicone oil");assert!(f.ior>f.substrate_ior && f.spreading_n_m>0. && (f.millilitres-0.002).abs()<1e-8);
  v.stir=1.;assert_eq!(surface_film(v).unwrap().coherence,0.);
 }
}
