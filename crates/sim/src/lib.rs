//! Conservative, deliberately reduced-order lab model. SI units, no Godot dependency.
pub const NX: usize = 24;
pub const NY: usize = 20;
pub const NZ: usize = 24;
pub const N: usize = NX * NY * NZ;
pub const DX: f32 = 0.005;
pub const VOLUME: f32 = DX * DX * DX;
pub const CAP_WATER: f32 = 1000.0 * VOLUME;
pub const CP_WATER: f32 = 4180.0;
pub const CP_VAPOR: f32 = 2010.0;
pub const LATENT_0: f32 = 2_500_000.0;
pub const BOIL: f32 = 100.0;
pub const LATENT_BOIL: f32 = LATENT_0 + (CP_VAPOR - CP_WATER) * BOIL;
pub const AIR_CAP: f32 = 1.2 * 1005.0 * VOLUME;
const AMBIENT: f32 = 20.0;
#[derive(Clone, Copy, Debug, Default)]
pub struct Cell { pub water: f32, pub vapor: f32, pub energy: f32 }
impl Cell {
    pub fn capacity(self) -> f32 { AIR_CAP + self.water * CP_WATER + self.vapor * CP_VAPOR }
    pub fn temp(self) -> f32 { (self.energy - self.vapor * LATENT_0) / self.capacity() }
    pub fn conductivity(self) -> f32 { 0.026 + (0.60 - 0.026) * (self.water / CAP_WATER).clamp(0.0, 1.0) }
    fn at(water: f32, vapor: f32, temp: f32) -> Self { let mut c=Self{water,vapor,energy:0.0}; c.energy=c.capacity()*temp+vapor*LATENT_0;c }
    fn gas_volume(self) -> f32 { VOLUME * (1.0 - self.water/CAP_WATER).clamp(0.05,1.0) }
    fn sat_mass(self) -> f32 { // Saturation vapor pressure, approximate over liquid-water range, then ideal-gas density.
        let t=self.temp().clamp(0.0,100.0); let p=610.94*(17.625*t/(t+243.04)).exp();
        p*self.gas_volume()/(461.5*(t+273.15))
    }
}
pub fn ix(x: usize,y: usize,z: usize)->usize { x+NX*(y+NY*z) }
pub fn adjacent(x:usize,y:usize,z:usize)->impl Iterator<Item=usize> {
    [if x>0 {Some(ix(x-1,y,z))}else{None},if x+1<NX{Some(ix(x+1,y,z))}else{None},
     if y>0{Some(ix(x,y-1,z))}else{None},if y+1<NY{Some(ix(x,y+1,z))}else{None},
     if z>0{Some(ix(x,y,z-1))}else{None},if z+1<NZ{Some(ix(x,y,z+1))}else{None}].into_iter().flatten()
}
#[derive(Clone)]
pub struct World { pub cells: Vec<Cell>, pub elapsed:f64, pub external_energy:f64, pub added_mass:f64 }
impl Default for World { fn default()->Self { Self::new() } }
impl World {
    pub fn new()->Self {
        let mut cells=vec![Cell::at(0.,0.,AMBIENT);N];
        for z in 2..NZ-2 { for y in 0..4 { for x in 2..NX-2 { cells[ix(x,y,z)]=Cell::at(CAP_WATER*0.91,0.,AMBIENT); } } }
        Self{cells,elapsed:0.,external_energy:0.,added_mass:0.}
    }
    pub fn add_water(&mut self,x:usize,z:usize,grams:f32){
        let mut remaining=(grams.max(0.)/1000.).min(0.05);
        for y in 0..NY {for zz in z.saturating_sub(2)..=(z+2).min(NZ-1) {for xx in x.saturating_sub(2)..=(x+2).min(NX-1) {
            let c=&mut self.cells[ix(xx,y,zz)]; let dm=remaining.min((CAP_WATER-c.water).max(0.)); c.water+=dm;c.energy+=dm*CP_WATER*AMBIENT;remaining-=dm;self.added_mass+=dm as f64;self.external_energy+=(dm*CP_WATER*AMBIENT) as f64;if remaining<=1e-9{return}
        }}}
    }
    pub fn prepare(&mut self,dt:f32,heater_w:f32,cooling:f32){
        let dt=dt.clamp(0.,1.); self.elapsed+=dt as f64;
        let mut wet=Vec::new();for z in 0..NZ {for x in 0..NX {for y in 0..2 {let k=ix(x,y,z);if self.cells[k].water>CAP_WATER*0.01{wet.push(k)}}}}
        if !wet.is_empty() {let q=dt*heater_w.clamp(0.,2500.)/wet.len() as f32;for k in wet {let c=&mut self.cells[k];let input=q.min((c.capacity()*150.+c.vapor*LATENT_0-c.energy).max(0.));c.energy+=input;self.external_energy+=input as f64;}}
        // Controlled cold walls plus very weak ambient leakage; energy is metered.
        for z in 0..NZ {for y in 0..NY {for x in 0..NX {if y==NY-1||x==0||x==NX-1||z==0||z==NZ-1 {let c=&mut self.cells[ix(x,y,z)];let q=(AMBIENT-c.temp())*c.capacity()*dt*(0.0005+0.22*cooling.clamp(0.,1.));c.energy+=q;self.external_energy+=q as f64;}}}}
    }
    pub fn heat_cpu(&self,dt:f32)->Vec<f32>{
        let mut out=vec![0.;N]; let dt=dt.clamp(0.,1.);
        for z in 0..NZ {for y in 0..NY {for x in 0..NX {let i=ix(x,y,z);let a=self.cells[i]; let mut q=0.;for j in adjacent(x,y,z){let b=self.cells[j];let ka=a.conductivity();let kb=b.conductivity();let conductance=(dt*DX*2.*ka*kb/(ka+kb)).min(0.12*a.capacity().min(b.capacity()));q+=conductance*(b.temp()-a.temp());}out[i]=a.energy+q;}}}out
    }
    pub fn apply_heat(&mut self,values:&[f32])->bool { if values.len()!=N||values.iter().any(|v|!v.is_finite()){return false} for(c,e)in self.cells.iter_mut().zip(values){c.energy=*e} true }
    fn move_water(&mut self,a:usize,b:usize,dm:f32){let dm=dm.min(self.cells[a].water).min((CAP_WATER-self.cells[b].water).max(0.)).max(0.); if dm<=0.{return}let q=dm*CP_WATER*self.cells[a].temp();self.cells[a].water-=dm;self.cells[b].water+=dm;self.cells[a].energy-=q;self.cells[b].energy+=q;}
    fn move_vapor(&mut self,a:usize,b:usize,dm:f32){let dm=dm.min(self.cells[a].vapor).max(0.);if dm<=0.{return}let q=dm*(LATENT_0+CP_VAPOR*self.cells[a].temp());self.cells[a].vapor-=dm;self.cells[b].vapor+=dm;self.cells[a].energy-=q;self.cells[b].energy+=q;}
    fn phase(c:&mut Cell,dt:f32){
        let t=c.temp();if t>BOIL&&c.water>0. {let excess=(c.energy-c.vapor*LATENT_0-c.capacity()*BOIL).max(0.);let dm=c.water.min(excess/LATENT_BOIL);c.water-=dm;c.vapor+=dm;}
        else if t<BOIL && c.vapor>0. {let excess=(c.vapor-c.sat_mass()).max(0.); let room=((BOIL-t)*c.capacity()/LATENT_BOIL).max(0.);let dm=(excess*(0.6*dt).min(1.)).min(room).min((CAP_WATER-c.water).max(0.));c.vapor-=dm;c.water+=dm;}
        // Below boiling, evaporation approaches saturation where gas space exists.
        if c.water>0. && c.water<CAP_WATER*0.95 && c.temp()>5.0 {let need=(c.sat_mass()-c.vapor).max(0.);let dm=(need*0.08*dt).min(c.water).min((c.temp()*c.capacity()/LATENT_0).max(0.));c.water-=dm;c.vapor+=dm;}
    }
    pub fn finish(&mut self,dt:f32){let dt=dt.clamp(0.,1.);for c in &mut self.cells{Self::phase(c,dt);}
        for z in 0..NZ {for y in 1..NY {for x in 0..NX{let a=ix(x,y,z);let b=ix(x,y-1,z);self.move_water(a,b,self.cells[a].water*(0.65*dt).min(1.));}}}
        for z in 0..NZ{for y in 0..NY{for x in 0..NX{let a=ix(x,y,z);for b in [if x+1<NX{Some(ix(x+1,y,z))}else{None},if z+1<NZ{Some(ix(x,y,z+1))}else{None}].into_iter().flatten(){let diff=(self.cells[a].water-self.cells[b].water)*0.16*dt;if diff>0.{self.move_water(a,b,diff)}else{self.move_water(b,a,-diff)}let diff=(self.cells[a].vapor-self.cells[b].vapor)*0.08*dt;if diff>0.{self.move_vapor(a,b,diff)}else{self.move_vapor(b,a,-diff)}}}}}
        for z in 0..NZ{for y in (0..NY-1).rev(){for x in 0..NX{let a=ix(x,y,z);let b=ix(x,y+1,z);let diff=(self.cells[a].vapor-self.cells[b].vapor)*0.10*dt;let lift=self.cells[a].vapor*0.37*dt;let dv=diff+lift;if dv>0.{self.move_vapor(a,b,dv)}else{self.move_vapor(b,a,-dv)}}}}
    }
    pub fn step_cpu(&mut self,dt:f32,heater:f32,cool:f32){self.prepare(dt,heater,cool);let e=self.heat_cpu(dt);assert!(self.apply_heat(&e));self.finish(dt);}
    pub fn packed(&self)->Vec<f32>{self.cells.iter().flat_map(|c|[c.water,c.vapor,c.energy,0.]).collect()}
    pub fn stats(&self)->[f32;7]{let mut w=0.;let mut v=0.;let mut e=0.;let mut wt=0.;let mut max_t=20f32;for c in &self.cells{w+=c.water;v+=c.vapor;e+=c.energy;wt+=c.water*c.temp();max_t=max_t.max(c.temp());}[w*1000.,v*1000.,if w>0.{wt/w}else{20.},max_t,e,self.elapsed as f32,self.external_energy as f32]}
    pub fn surface(&self)->Vec<f32>{let mut result=Vec::with_capacity(NX*NZ*2);for z in 0..NZ{for x in 0..NX{let mut mass=0.;let mut temp=0.;for y in 0..NY {let c=self.cells[ix(x,y,z)];mass+=c.water;temp+=c.water*c.temp();}result.push(mass/CAP_WATER);result.push(if mass>1e-9{temp/mass}else{AMBIENT});}}result}
    pub fn vapor(&self)->Vec<f32>{self.cells.iter().map(|c|c.vapor).collect()}
}
#[cfg(test)] mod tests{use super::*;fn total(w:&World)->(f64,f64){(w.cells.iter().map(|c|(c.water+c.vapor)as f64).sum(),w.cells.iter().map(|c|c.energy as f64).sum())}
 #[test]fn heat_conserves(){let mut w=World::new();w.cells[0].energy+=1.;let (_,before)=total(&w);let e=w.heat_cpu(1.);w.apply_heat(&e);assert!((total(&w).1-before).abs()<0.01);}
 #[test]fn mass_and_energy_accounting(){let mut w=World::new();let(m,e)=total(&w);for _ in 0..120{w.step_cpu(1.,1200.,0.2)}let(m2,e2)=total(&w);assert!((m-m2).abs()<1e-5);assert!((e2-e-w.external_energy).abs()<40.);assert!(w.cells.iter().all(|c|c.water>=0.&&c.vapor>=0.&&c.temp().is_finite()));assert!(w.stats()[1]>0.);}
 #[test]fn phase_changes_without_losing_mass_or_energy(){let mut c=Cell::at(CAP_WATER*0.8,0.,120.);let e=c.energy;let m=c.water;World::phase(&mut c,1.);assert!(c.vapor>0.);assert!((c.temp()-100.).abs()<0.02);assert!((c.water+c.vapor-m).abs()<1e-10);assert_eq!(c.energy,e);}
 #[test]fn condensation_releases_heat(){let mut c=Cell::at(0.,CAP_WATER*0.1,20.);let e=c.energy;World::phase(&mut c,1.);assert!(c.water>0.);assert!(c.temp()>20.);assert_eq!(c.energy,e);}}
