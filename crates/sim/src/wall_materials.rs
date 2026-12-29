//! Solid-wall material evidence and potential inventory contact. This is not
//! a chemical compatibility or containment predictor. The numerical wall is
//! impermeable: only explicit ports transfer material, no oxide enters fluid.
use crate::sandbox::{Inventory, Phase};
use nanoserde::DeJson;
use std::{collections::{BTreeMap, BTreeSet}, sync::OnceLock};

pub const WALL_MATERIALS_JSON: &str = include_str!("../data/wall_materials.json");
pub const LAB_GLASS_ID: &str = "borosilicate-glass-3.3";
pub const NO_CHEMICAL_EXCHANGE: &str = "Not modeled; impermeable numerical boundary";

#[derive(Clone, Debug, DeJson)]
pub struct OxideFraction { pub oxide_equivalent:String, pub mass_fraction:f64, pub source:String }
#[derive(Clone, Debug, DeJson)]
pub struct WallProperty { pub value:f64, pub unit:String, pub source:String, pub note:String }
#[derive(Clone, Debug, DeJson)]
pub struct WallMaterial {
 pub id:String, pub name:String, pub kind:String, pub source:String,
 pub composition_basis:String, pub composition:Vec<OxideFraction>, pub unreported_mass_fraction:f64,
 pub properties:BTreeMap<String,WallProperty>, pub boundary_model:String,
}
#[derive(Clone, Debug, DeJson)]
pub struct ContactReference {
 pub substance_id:String, pub material_id:String, pub status:String, pub reference_class:String,
 pub reference_phases:Vec<String>, pub source:Option<String>, pub note:String,
}
#[derive(Clone, Debug, DeJson)]
pub struct WallRegistry { pub schema_version:u32, pub material:WallMaterial, pub contacts:Vec<ContactReference> }
impl WallRegistry {
 fn load() -> Option<Self> {
  let data=WallRegistry::deserialize_json(WALL_MATERIALS_JSON).ok()?;
  if data.schema_version!=1 || data.material.id!=LAB_GLASS_ID || data.material.source.is_empty() || data.material.composition.is_empty(){return None}
  let mut oxide_ids=BTreeSet::new();let mut mass=data.material.unreported_mass_fraction;
  if !mass.is_finite() || !(0. ..=1.).contains(&mass){return None}
  for x in &data.material.composition {
   if !x.mass_fraction.is_finite() || !(0. ..=1.).contains(&x.mass_fraction) || x.source.is_empty() || !oxide_ids.insert(&x.oxide_equivalent){return None}
   mass+=x.mass_fraction;
  }
  if (mass-1.).abs()>1e-8 || data.material.properties.values().any(|p|!p.value.is_finite()||p.value<=0.||p.source.is_empty()||p.unit.is_empty()){return None}
  for key in ["density_kg_m3","thermal_conductivity_w_m_k","heat_capacity_j_kg_k"]{if !data.material.properties.contains_key(key){return None}}
  let substances=crate::substance_registry::registry().ok()?;let mut ids=BTreeSet::new();
  for c in &data.contacts {
   if c.material_id!=LAB_GLASS_ID || substances.by_id(&c.substance_id).is_none() || !ids.insert(&c.substance_id)
      || !matches!(c.status.as_str(),"reference_class"|"review_required"|"unknown") || c.note.is_empty()
      || c.reference_phases.iter().any(|p|!matches!(p.as_str(),"liquid"|"solid"|"gas"))
      || (c.status!="unknown" && (c.source.as_ref().is_none_or(|s|s.is_empty())||c.reference_phases.is_empty())){return None}
  }
  Some(data)
 }
 pub fn contact(&self,id:&str)->Option<&ContactReference>{self.contacts.iter().find(|c|c.substance_id==id)}
 pub fn property(&self,name:&str)->Option<f64>{self.material.properties.get(name).map(|p|p.value)}
}
pub fn registry()->Option<&'static WallRegistry>{static REGISTRY:OnceLock<Option<WallRegistry>>=OnceLock::new();REGISTRY.get_or_init(WallRegistry::load).as_ref()}
#[derive(Clone,Copy,Debug)]
pub struct ThermalProperties {pub density_kg_m3:f64,pub heat_capacity_j_kg_k:f64,pub conductivity_w_m_k:f64}
/// Preserve the original reduced wall thermal defaults if bundled data is
/// invalid. The visible evidence registry then explicitly fails validation.
pub fn thermal_properties()->ThermalProperties{
 let r=registry();let p=|key,default|r.and_then(|r|r.property(key)).unwrap_or(default);
 ThermalProperties{density_kg_m3:p("density_kg_m3",2230.),heat_capacity_j_kg_k:p("heat_capacity_j_kg_k",830.),conductivity_w_m_k:p("thermal_conductivity_w_m_k",1.2)}
}
#[derive(Clone,Debug)]
pub struct WallContact<'a> {
 pub name:&'a str,pub phase:Phase,pub substance_id:Option<&'static str>,pub reference:Option<&'static ContactReference>,pub status:&'static str,
}
fn phase_label(phase:Phase)->&'static str{match phase{Phase::Liquid=>"liquid",Phase::Solid=>"solid",Phase::Gas=>"gas"}}
/// The inventory is well-mixed for this diagnostic: a present phase is a
/// candidate for wall contact, not proof of local molecular contact. Released
/// formal gas, exterior air, inactive entries and the wall itself are excluded.
pub fn potential_contacts(inv:&Inventory)->Vec<WallContact<'_>> {
 let r=registry();let substances=crate::substance_registry::registry().ok();let mut rows=Vec::new();
 for (name,amounts) in &inv.species {
  let substance_id=substances.and_then(|s|s.by_name(name)).map(|s|s.id.as_str());
  let reference=r.and_then(|r|substance_id.and_then(|id|r.contact(id)));
  for (i,&amount) in amounts.iter().enumerate(){
   if !amount.is_finite()||amount<=1e-12{continue}
   let Some(phase)=Phase::from_index(i) else{continue};
   let status=if let Some(c)=reference {
    if c.status=="unknown"{"unknown"}else if !c.reference_phases.iter().any(|p|p==phase_label(phase)){"unknown-current-phase"}else if c.status=="review_required"{"review_required"}else{"reference_class"}
   }else{"unknown"};
   rows.push(WallContact{name,phase,substance_id,reference,status});
  }
 }
 rows
}
#[cfg(test)]
mod tests {
 use super::*;
 #[test] fn covers_current_substances_and_preserves_material_fractions(){
  let wall=registry().expect("valid wall registry");let species=crate::substance_registry::registry().unwrap();
  assert_eq!(wall.contacts.len(),species.substances().len());
  assert!(species.substances().iter().all(|s|wall.contact(&s.id).is_some()));
  assert_eq!(wall.material.composition.len(),4);
  assert!((wall.material.composition.iter().map(|o|o.mass_fraction).sum::<f64>()+wall.material.unreported_mass_fraction-1.).abs()<1e-8);
 }
 #[test] fn phases_are_candidates_never_mass_exchange(){
  let mut inv=Inventory::default();inv.add("Water",Phase::Liquid,100.);inv.add("Sodium chloride",Phase::Solid,2.);inv.add("Unknown sample",Phase::Gas,1.);inv.add("Water",Phase::Gas,2.);
  let original=inv.species.clone();let rows=potential_contacts(&inv);
  assert_eq!(rows.len(),4);assert_eq!(rows.iter().find(|x|x.name=="Water"&&x.phase==Phase::Liquid).unwrap().status,"reference_class");
  assert_eq!(rows.iter().find(|x|x.name=="Sodium chloride").unwrap().status,"unknown-current-phase");
  assert_eq!(rows.iter().find(|x|x.name=="Unknown sample").unwrap().status,"unknown");
  assert_eq!(inv.species,original);
  let mut world=crate::sandbox::Sandbox::default();let id=world.add_vessel(crate::sandbox::VesselKind::Beaker).unwrap();
  world.vessels.get_mut(&id).unwrap().inv.add("Water",Phase::Liquid,100.);
  assert_eq!(world.vessels[&id].wall_material_id(),LAB_GLASS_ID);
  assert!(!world.vessels[&id].wall_contacts().is_empty());
 }
}
