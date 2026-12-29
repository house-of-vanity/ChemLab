//! Fictional wall-grid game mechanic. No chemical damage, real glass hole,
//! pressure, geometry-to-flow, degradation, or material strength calculation.
//! A fixed symbolic storyboard can debit only clean virtual water from an
//! isolated open unheated beaker, via the same conservative boundary ledger.
use crate::sandbox::{Closure,Phase,Sandbox,VesselKind,AIR};
const W:usize=12;const H:usize=8;const N:usize=W*H;
#[derive(Clone,Copy,Debug,PartialEq)]
pub struct Outlet {pub row:f64,pub column:f64,pub cells:usize}
#[derive(Clone,Debug)]
pub struct WallGameDemo {pub id:u32,cells:[bool;N],pub elapsed:f64,pub stage:u8,pub initial:f64,pub exterior:f64,pub last_debit:f64,pub active:bool}
impl WallGameDemo {
 fn eligible(world:&Sandbox,id:u32)->bool{
  let Some(v)=world.vessels.get(&id)else{return false;};
  v.kind==VesselKind::Beaker && v.closure==Closure::Open && v.heat_target.is_none() && v.acyl_lesson.is_none() && !world.links.iter().any(|l|l.a==id||l.b==id)
  && v.inv.get("Water",Phase::Liquid)>1e-9 && v.inv.species.iter().all(|(s,q)|q[1]<=1e-12 && (s=="Water"||AIR.contains(&s.as_str())||q.iter().all(|&x|x<=1e-12)))
 }
 pub fn start(world:&Sandbox,id:u32)->Option<Self>{
  if !Self::eligible(world,id){return None}
  Some(Self{id,cells:[false;N],elapsed:0.,stage:0,initial:world.vessels.get(&id)?.inv.get("Water",Phase::Liquid),exterior:0.,last_debit:0.,active:true})
 }
 fn mark(&mut self,row:usize,column:usize){if row<H&&column<W{self.cells[row*W+column]=true}}
 fn apply_storyboard(&mut self){
  // Predetermined symbolic cells. No material, size, dose or physical factors.
  if self.elapsed>=0.3 && self.stage==0 {self.mark(2,3);self.mark(2,5);self.stage=1;}
  if self.elapsed>=1.5 && self.stage==1 {self.mark(2,4);self.mark(3,4);self.stage=2;}
  if self.elapsed>=2.8 && self.stage==2 {self.mark(4,8);self.mark(4,9);self.stage=3;}
 }
 /// Deterministic four-neighbour connected components. Adjacent symbolic
 /// openings merge. Coordinates are normalized storyboard layout coordinates.
 pub fn outlets(&self)->Vec<Outlet>{
  let mut seen=[false;N];let mut result=Vec::new();
  for i in 0..N {if !self.cells[i]||seen[i]{continue} let mut queue=vec![i];seen[i]=true;let(mut count,mut y,mut x)=(0usize,0usize,0usize);
   while let Some(j)=queue.pop(){let r=j/W;let c=j%W;count+=1;y+=r;x+=c;
    for next in [r.checked_sub(1).map(|r|r*W+c),(r+1<H).then_some((r+1)*W+c),c.checked_sub(1).map(|c|r*W+c),(c+1<W).then_some(r*W+c+1)].into_iter().flatten(){if self.cells[next]&&!seen[next]{seen[next]=true;queue.push(next);}}
   }
   result.push(Outlet{row:y as f64/count as f64/(H-1) as f64,column:x as f64/count as f64/(W-1) as f64,cells:count});
  }
  result
 }
 pub fn step(&mut self,world:&mut Sandbox,dt:f64){
  self.last_debit=0.;if !self.active||!dt.is_finite()||dt<=0.{return}
  if !Self::eligible(world,self.id){self.active=false;return}
  let delta=dt.min(0.25);let prior=self.elapsed;self.elapsed=(self.elapsed+delta).min(6.);self.apply_storyboard();
  // Fictional transfer progress, independent of opening count, shape, depth,
  // pressure and material. The ledger holds only the amount actually removed.
  let window=(self.elapsed-0.3).max(0.)-(prior-0.3).max(0.);
  if self.stage>0 && window>0.{let request=(self.initial*0.055*window).min((self.initial*0.32-self.exterior).max(0.));
   self.last_debit=world.take(self.id,"Water",Phase::Liquid,request);self.exterior+=self.last_debit;
  }
  if self.elapsed>=6.{self.active=false;}
 }
}
#[cfg(test)]mod tests{
 use super::*;
 #[test]fn merged_components_and_accounted_debit(){let mut world=Sandbox::default();let id=world.add_vessel(VesselKind::Beaker).unwrap();world.closure(id,Closure::Open);world.add(id,"Water",Phase::Liquid,100.);let mut demo=WallGameDemo::start(&world,id).unwrap();let boundary0=world.boundary["Water"];
  for _ in 0..5{demo.step(&mut world,0.1)}assert_eq!(demo.outlets().len(),2);
  for _ in 0..13{demo.step(&mut world,0.1)}assert_eq!(demo.outlets().len(),1);assert_eq!(demo.outlets()[0].cells,4);
  for _ in 0..42{demo.step(&mut world,0.1)}assert_eq!(demo.outlets().len(),2);assert!(demo.exterior>0.);
  assert!((world.vessels[&id].inv.get("Water",Phase::Liquid)+demo.exterior-100.).abs()<1e-8);assert!((world.boundary["Water"]-boundary0-demo.exterior).abs()<1e-8);
 }
 #[test]fn no_nonwater_or_non_demo_activation(){let mut world=Sandbox::default();let id=world.add_vessel(VesselKind::Beaker).unwrap();world.add(id,"Water",Phase::Liquid,100.);assert!(WallGameDemo::start(&world,id).is_none());world.closure(id,Closure::Open);let mut demo=WallGameDemo::start(&world,id).unwrap();world.vessels.get_mut(&id).unwrap().inv.add("Sucrose",Phase::Solid,1.);demo.step(&mut world,1.);assert!(!demo.active);assert_eq!(demo.exterior,0.);assert!(WallGameDemo::start(&world,id).is_none());}
}
