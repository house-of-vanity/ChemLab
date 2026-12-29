//! Registry-defined symbolic bookkeeping, not a physical rate or safety model.
//! Open-vessel gas output goes directly into the released-product ledger, not
//! the pressure, ignition or transport solver. No heat/pressure prediction.
use crate::sandbox::{Inventory,Phase};
use crate::substance_registry::{registry,FormalTerm};
use std::collections::BTreeMap;
fn phase(t:&FormalTerm)->Option<Phase>{match t.phase.as_str(){"solid"=>Some(Phase::Solid),"liquid"=>Some(Phase::Liquid),"gas"=>Some(Phase::Gas),_=>None}}
/// Resolve an approved symbolic rule from the actual inventory, regardless of
/// whether participants were added, transferred, restored or generated.
/// Missing model/domain information is not permission to predict chemistry.
pub fn apply_present(inv:&mut Inventory)->Option<BTreeMap<String,f64>>{
 let reg=registry().ok()?;
 let names:Vec<_>=inv.species.iter().filter(|(_,q)|q.iter().any(|n|*n>1e-12)).map(|(s,_)|s.as_str()).collect();
 for link in reg.candidates(&names){
  if link.model_kind.as_deref()!=Some("formal-stoichiometry"){continue;}
  let reactants=link.formal_reactants.as_ref()?;let products=link.formal_products.as_ref()?;
  let first=reactants.first()?;if phase(first)?!=Phase::Solid{continue;}
  let source=reg.by_id(&first.substance)?;
  let sample=inv.get(&source.name,Phase::Solid);
  // Only an isolated symbolic sample, never an arbitrary physical dose.
  if !(0.<sample&&sample<=1.){continue;}
  let mut extent=sample/first.coefficient;
  let mut accepted_matrix=vec![];
  for t in reactants{let s=reg.by_id(&t.substance)?;extent=extent.min(inv.get(&s.name,phase(t)?)/t.coefficient);accepted_matrix.push(s.name.as_str());}
  for t in products{if phase(t)?==Phase::Liquid{accepted_matrix.push(&reg.by_id(&t.substance)?.name);}}
  // Dissolved room-air species and prior symbolic products are display
  // spectators, not predictions of their secondary chemistry.
  let prior_product=|name:&str|!inv.formal_released.is_empty()
   &&inv.generated_amount(name,Phase::Liquid)>=inv.get(name,Phase::Liquid)-1e-9
   &&reg.interactions().iter().filter_map(|r|r.formal_products.as_ref()).flatten().any(|t|t.phase=="liquid"&&reg.by_id(&t.substance).is_some_and(|x|x.name==name));
  if inv.species.iter().any(|(s,q)|q[0]+q[1]>1e-9&&!accepted_matrix.contains(&s.as_str())
    && !(q[1]<=1e-9&&(crate::sandbox::AIR.contains(&s.as_str())||prior_product(s)))){continue;}
  if !extent.is_finite()||extent<=0.{continue;}
  let mut next=inv.clone();let mut emitted=BTreeMap::new();
  for t in reactants{let s=reg.by_id(&t.substance)?;next.add(&s.name,phase(t)?,-t.coefficient*extent);}
  for t in products{let s=reg.by_id(&t.substance)?;let q=t.coefficient*extent;let p=phase(t)?;
   if p==Phase::Gas{*next.formal_released.entry(s.name.clone()).or_default()+=q;*emitted.entry(s.name.clone()).or_default()+=q;}
   else{next.reaction_add(&s.name,p,q);}
  }
  *inv=next;return Some(emitted);
 }
 None
}
/// UI sample adapter: stage an isolated virtual sample, then use the exact
/// same composition-derived rule resolver as the engine tick.
pub fn apply_sample(inv:&mut Inventory,input:&str,requested:f64)->Option<(f64,BTreeMap<String,f64>)>{
 if !requested.is_finite()||requested<=0.||inv.get(input,Phase::Solid)>1e-12{return None;}
 let sample=requested.min(1.);
 let mut next=inv.clone();next.add(input,Phase::Solid,sample);
 let emitted=apply_present(&mut next)?;
 let left=next.get(input,Phase::Solid);let consumed=sample-left;
 if consumed<=0.{return None;}
 next.take_with_origin(input,Phase::Solid,left);
 *inv=next;Some((consumed,emitted))
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn generated_inventory_uses_same_symbolic_resolver(){
 let mut inv=Inventory::default();inv.reaction_add("Potassium",Phase::Solid,0.5);
 assert!(apply_present(&mut inv).is_none());
 inv.reaction_add("Water",Phase::Liquid,10.);
 let emitted=apply_present(&mut inv).unwrap();
 assert!(emitted.contains_key("Hydrogen"));assert_eq!(inv.get("Potassium",Phase::Solid),0.);
 assert!(apply_present(&mut inv).is_none());
 }
 #[test]fn atom_ledger_and_no_physical_gas(){
 let mut inv=Inventory::default();assert!(apply_sample(&mut inv,"Potassium",1.).is_none());
 inv.add("Water",Phase::Liquid,10.);
 let (input,emitted)=apply_sample(&mut inv,"Potassium",1.).unwrap();
 let product=inv.get("Potassium hydroxide",Phase::Liquid);
 let h=emitted["Hydrogen"];
 assert!((input-product).abs()<1e-10);
 assert!((10.-inv.get("Water",Phase::Liquid)-product).abs()<1e-10);
 assert!((product-2.*h).abs()<1e-10);
 assert_eq!(inv.phase_total(Phase::Gas),0.);
 assert_eq!(inv.formal_released["Hydrogen"],h);
 assert_eq!(inv.generated_amount("Potassium hydroxide",Phase::Liquid),product);
 }
}
