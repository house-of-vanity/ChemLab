//! Fixed classroom visualization of one supplied atom-balanced scheme.
//! Values are dimensionless model shares (not chemical amounts, times or yields).
//! Uses the same conservative spatial stencil as ordinary Sandbox fields.
//! No generalized reaction discovery, no real rate constants, no real pH.
use crate::sandbox::FIELD_N;
const N:usize=FIELD_N*FIELD_N*FIELD_N;
#[derive(Clone, Debug)]
pub struct AcylLesson {
    fields:[Vec<f32>;3],
    mask:Vec<i32>,
    initial:f64,
    pub started:bool,
    pub added:[bool;2],
    pub contact:f64,
    pub delta_x:Option<f64>,
    pub illustrative_rate:f64,
    interval_elapsed:f64,
    interval_origin:f64,
}
impl AcylLesson {
    pub fn new(mask:&[i32])->Self{
        let f:[Vec<f32>;3]=std::array::from_fn(|_|vec![0.;N]);
        let initial=mask.iter().filter(|&&m|m!=0).count() as f64/2.;
        let rate=crate::substance_registry::registry().ok()
            .and_then(|r|r.interactions().iter().find(|x|x.id=="acetyl-chloride-diethylamine"))
            .and_then(|r|r.illustrative_rate).unwrap_or(0.);
        Self{fields:f,mask:mask.to_vec(),initial,started:false,added:[false;2],contact:0.,delta_x:None,
            illustrative_rate:rate,interval_elapsed:0.,interval_origin:0.}
    }
    /// One abstract stock token, independently added in either order. The
    /// first is distributed through the display grid; the second arrives at
    /// the top. Neither is assigned a real concentration or physical volume.
    pub fn add_component(&mut self,component:usize)->bool{
        if component>1 || self.added[component] || self.initial<=0. {return false;}
        let first=!self.added.iter().any(|&a|a);
        let active=self.mask.iter().enumerate().filter(|&(i,m)|*m!=0&&(first||(i/FIELD_N)%FIELD_N>=FIELD_N/2)).count();
        if active==0{return false;}
        let value=(self.initial/active as f64) as f32;
        for i in 0..N{
            if self.mask[i]!=0&&(first||(i/FIELD_N)%FIELD_N>=FIELD_N/2){self.fields[component][i]=value;}
        }
        self.added[component]=true;
        self.started=self.added.iter().all(|&a|a);
        true
    }
    pub fn shares(&self)->[f32;4]{
        let totals:[f64;3]=std::array::from_fn(|i|self.fields[i].iter().map(|&x|x as f64).sum());
        let sum=totals[0]+totals[1]+2.*totals[2];
        if sum<=0.{return [0.;4];}
        [totals[0],totals[1],totals[2],totals[2]].map(|v|(v/sum) as f32)
    }
    pub fn acid_equivalent(&self)->f64{self.progress()*100.}
    /// Formal acid-equivalent balance, NOT pH or free HCl activity. The
    /// product ledger accounts for one formal acidic equivalent and the
    /// residual amine for one basic equivalent. No equilibrium is inferred.
    pub fn acid_balance(&self)->f64{
        let p=self.fields[2].iter().map(|&v|v as f64).sum::<f64>();
        let b=self.fields[1].iter().map(|&v|v as f64).sum::<f64>();
        if (p+b)<=1e-12 {0.}else{((p-b)/(p+b)).clamp(-1.,1.)}
    }
    pub fn acid_balance_samples(&self)->Vec<f32>{
        let mut out=Vec::with_capacity(N*5);
        for i in 0..N{if self.mask[i]==0{continue;}
            let x=i%FIELD_N;let y=(i/FIELD_N)%FIELD_N;let z=i/(FIELD_N*FIELD_N);
            let p=self.fields[2][i];let b=self.fields[1][i];
            let balance=if p+b>1e-12{(p-b)/(p+b)}else{0.};
            out.extend([(x as f32+0.5)/FIELD_N as f32*2.-1.,(y as f32+0.5)/FIELD_N as f32,(z as f32+0.5)/FIELD_N as f32*2.-1.,balance,0.]);
        }
        out
    }

    pub fn progress(&self)->f64{
        if !self.added[0]||self.initial<=0.{return 0.;}
        (self.fields[2].iter().map(|&v|v as f64).sum::<f64>()/self.initial).clamp(0.,1.)
    }
    pub fn advance(&mut self,dt:f64,motion:f64){
        if !self.started || dt<=0. {return;}
        // Fixed artistic progression, not temperature-, solvent- or pH-dependent.
        let steps=(dt/0.1).ceil().max(1.) as usize;
        let h=dt/steps as f64;
        for _ in 0..steps{
            let k=((0.018+0.12*motion.clamp(0.,1.))*h/0.1).min(1./6.) as f32;
            for field in &mut self.fields{
                if let Some(next)=crate::diffusion::scalar_grid_steps([FIELD_N;3],&self.mask,field,k,1){*field=next;}
            }
            self.contact=0.;
            for i in 0..N{
                let m=self.fields[0][i].min(self.fields[1][i]);
                if m<=0.{continue;}
                self.contact+=m as f64/self.initial;
                let q=m*(1.-(-h*self.illustrative_rate).exp()) as f32;
                self.fields[0][i]-=q;self.fields[1][i]-=q;self.fields[2][i]+=q;
            }
            self.interval_elapsed+=h;
            if self.interval_elapsed>=1.-1e-9 {
                let x=self.progress();
                self.delta_x=Some(100.*(x-self.interval_origin)/self.interval_elapsed);
                self.interval_origin=x;
                self.interval_elapsed=0.;
            }
        }
    }
    // Same 8x8x8 spatial samples as the existing renderer, with separate
    // dimensionless material shares; pH sentinel -1 is always unknown here.
    pub fn samples(&self)->Vec<f32>{
        let mut out=Vec::with_capacity(N*5);
        for i in 0..N{if self.mask[i]==0{continue;}
            let x=i%FIELD_N;let y=(i/FIELD_N)%FIELD_N;let z=i/(FIELD_N*FIELD_N);
            let a=self.fields[0][i];let b=self.fields[1][i];let p=self.fields[2][i];
            let t=(a+b+p).max(1e-12);
            // channels are decoded by the existing composition texture writer:
            // fourth = orientation of unconverted reactants, fifth = product share.
            out.extend([(x as f32+0.5)/FIELD_N as f32*2.-1.,(y as f32+0.5)/FIELD_N as f32,(z as f32+0.5)/FIELD_N as f32*2.-1.,a/(a+b).max(1e-12),p/t]);
        }
        out
    }
}
#[cfg(test)]
mod tests{
 use super::*;
 #[test]fn fixed_lesson_conserves_symbolic_components_and_stirring_changes_contact(){
  let mask=crate::sandbox::VesselField::default().mask;
  let mut still=AcylLesson::new(&mask);let mut stirred=still.clone();
  still.advance(1.,1.);assert_eq!(still.progress(),0.);
  for w in [&mut still,&mut stirred]{assert!(w.add_component(0));assert!(w.add_component(1));}
  for _ in 0..80{still.advance(0.1,0.);stirred.advance(0.1,1.);}
  assert!(still.progress()>0. && stirred.progress()>still.progress());
  assert!(still.delta_x.is_some_and(|x|x>=0.));assert!(stirred.delta_x.is_some_and(|x|x>=0.));
  for m in [&still,&stirred]{
   for i in [0,1]{
    let total=m.fields[i].iter().chain(m.fields[2].iter()).map(|&v|v as f64).sum::<f64>();
    assert!((total-m.initial).abs()<0.001);
   }
  }
 }
 #[test]fn individual_additions_are_order_independent(){
  let mask=crate::sandbox::VesselField::default().mask;
  let mut a=AcylLesson::new(&mask);let mut b=a.clone();
  assert_eq!(a.shares(),[0.;4]);
  assert!(a.add_component(0));assert!(b.add_component(1));
  assert_eq!(a.shares(),[1.,0.,0.,0.]);assert_eq!(b.shares(),[0.,1.,0.,0.]);
  a.advance(1.,0.);b.advance(1.,0.);assert_eq!(a.progress(),0.);assert_eq!(b.progress(),0.);
  assert!(!a.add_component(0));assert!(a.add_component(1));assert!(b.add_component(0));
  for _ in 0..30 {a.advance(0.1,0.);b.advance(0.1,0.);}
  assert!(a.progress()>0. && (a.progress()-b.progress()).abs()<1e-8);
  let share=a.shares();assert!(share[0]<0.5 && share[1]<0.5 && share[2]>0. && share[3]>0.);
  assert!((share.iter().sum::<f32>()-1.).abs()<1e-6);
 }

}
