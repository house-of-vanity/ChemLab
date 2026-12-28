//! Binary NaCl-water equilibrium at near-ambient pressure; a lumped, isothermal model.
//! Phase relaxation is illustrative: no calibrated surface kinetics or thermal coupling.
pub const MIN_TEMP_C: f64 = 5.;
pub const MAX_TEMP_C: f64 = 95.;
pub const NACL_KG_MOL: f64 = 0.05844277;
pub const WATER_KG_MOL: f64 = 0.01801528;
const MAX_INVENTORY_KG: f64 = 0.5;
const SOLUBILITY_T0: f64 = 273.15;
const SOLUBILITY_X0: f64 = 0.09896;
const SOLUBILITY_COEFFICIENTS: [f64;3] = [99.14456,1.53935,7.24959e-3];
const TRANSFER_TIME_S: f64 = 2.; // illustrative model seconds, not laboratory calibration

/// IUPAC Solubility Data Series 47 (NaCl-water, table 1, eqs 1-2).
/// Return kg dissolved NaCl / kg water at equilibrium. Both phases are anhydrous.
/// The restricted temperature range avoids the ice/dihydrate and boiling regimes.
pub fn nacl_solubility_kg_per_kg_water(temp_c: f64) -> Option<f64> {
    if !(MIN_TEMP_C..=MAX_TEMP_C).contains(&temp_c) {
        return None;
    }
    let t = SOLUBILITY_T0 + temp_c;
    let dy = SOLUBILITY_COEFFICIENTS[0] * (1. / t - 1. / SOLUBILITY_T0) - SOLUBILITY_COEFFICIENTS[1] * (t / SOLUBILITY_T0).ln() + SOLUBILITY_COEFFICIENTS[2] * (t - SOLUBILITY_T0);
    // Y = 2 ln(x/(1+x)); a factor inside the logarithm cancels at the reference.
    let y = SOLUBILITY_X0 / (1. + SOLUBILITY_X0) * (0.5 * dy).exp();
    let x = y / (1. - y); // molecular (formula-unit) mole fraction, not ionic fraction
    Some(x * NACL_KG_MOL / ((1. - x) * WATER_KG_MOL))
}

/// Geometry and reduced population parameters, separate from equilibrium chemistry.
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum CrystalHabit { Cubic, Prismatic, Platy, Octahedral }
#[derive(Clone, Copy, Debug)]
pub struct CrystalMaterial {
    pub density_kg_m3: f64,
    pub habit: CrystalHabit,
    pub aspect: [f64;3],
    pub volume_factor: f64,
    /// Representative nucleus count and size, not microscopic nucleation constants.
    pub initial_sites: usize,
    pub seed_kg: f64,
    pub supersaturation_threshold: f64,
}
pub const NACL_CRYSTAL: CrystalMaterial = CrystalMaterial {
    density_kg_m3: 2165., habit: CrystalHabit::Cubic, aspect: [1.,1.,1.],
    // chamfer width 0.045 on a unit cube; core, faces, edges, corners
    volume_factor: 0.91*0.91*0.91+6.*0.91*0.91*0.045+6.*0.91*0.045*0.045+4./3.*0.045*0.045*0.045,
    initial_sites: 28, seed_kg: 0.000_025, supersaturation_threshold: 1.035,
};
/// Reference morphology approximations: sucrose monoclinic prism (density
/// 1590 kg/m³); potassium sulfate orthorhombic habit, density 2660 kg/m³.
/// Nucleation timing is illustrative for both, not calibrated kinetics.
pub const SUCROSE_CRYSTAL: CrystalMaterial = CrystalMaterial{
 density_kg_m3:1590.,habit:CrystalHabit::Prismatic,aspect:[0.78,1.65,0.82],
 volume_factor:0.80,initial_sites:12,seed_kg:0.000035,supersaturation_threshold:1.04,
};
pub const K2SO4_CRYSTAL: CrystalMaterial = CrystalMaterial{
 density_kg_m3:2660.,habit:CrystalHabit::Platy,aspect:[1.55,0.65,1.08],
 volume_factor:0.80,initial_sites:20,seed_kg:0.000018,supersaturation_threshold:1.025,
};
/// Potter & Clynne (USGS 1978), table 1 calculated mass percentages,
/// converted to kg solute/kg solvent; interpolated strictly in measured range.
/// https://pubs.usgs.gov/publication/70162702
pub fn k2so4_solubility(t:f64)->Option<f64>{
 let w=crate::mixture::tabulated_solubility(t,&[(25.84,10.76),(40.86,12.87),(53.02,14.44),(67.49,16.12),(80.74,17.49),(92.55,18.58)])?;
 Some(w/(100.-w))
}
pub fn extra_crystal_material(name:&str)->Option<(CrystalMaterial,f64)>{
 match name{"Sucrose"=>Some((SUCROSE_CRYSTAL,crate::mixture::SUCROSE_MOLAR_MASS_KG_MOL)),
 "Potassium sulfate"=>Some((K2SO4_CRYSTAL,0.17426)),_=>None}
}
pub const CRYSTAL_SITES: usize = 160;
#[derive(Clone, Debug)]
pub struct CrystalPopulation {
    material: CrystalMaterial,
    masses: [f64;CRYSTAL_SITES],
    nucleation_credit: f64,
}
impl CrystalPopulation {
    pub fn new(material: CrystalMaterial) -> Self {
        assert!(material.density_kg_m3>0. && material.volume_factor>0. && material.seed_kg>0.
            && material.aspect.iter().all(|x|x.is_finite() && *x>0.));
        Self {material,masses:[0.;CRYSTAL_SITES],nucleation_credit:0.}
    }
    pub fn masses(&self)->&[f64;CRYSTAL_SITES] { &self.masses }
    pub fn total_kg(&self)->f64 { self.masses.iter().sum() }
    pub fn count(&self)->usize { self.masses.iter().filter(|&&m|m>0.).count() }
    pub fn material(&self)->CrystalMaterial { self.material }
    pub fn dimension_m(&self, mass:f64)->[f64;3] {
        let a=self.material.aspect;
        let l=(mass.max(0.)/(self.material.density_kg_m3*self.material.volume_factor*a.iter().product::<f64>())).cbrt();
        [l*a[0],l*a[1],l*a[2]]
    }
    /// Explicit solid addition creates representative seeded sites. Existing
    /// crystals retain identity; only newly added mass occupies new sites.
    pub fn add_solid(&mut self, kg:f64) {
        if !kg.is_finite() || kg<=0. {return;}
        let old=self.total_kg();
        let requested=((kg/0.0015).ceil() as usize).max(1).min(self.material.initial_sites.max(1));
        let free=self.masses.iter().filter(|&&m|m==0.).count();
        let count=requested.min(free);
        if count>0 {
            let mut remaining=kg;
            let mut todo=count;
            for (i,m) in self.masses.iter_mut().enumerate() {
                if *m>0. {continue;}
                // Stable modest variation in the introduced solid sizes.
                let factor=0.8+0.4*((i*37%101) as f64/100.);
                let part=if todo==1 {remaining} else {(remaining/todo as f64*factor).min(remaining*0.9)};
                *m=part;remaining-=part;todo-=1;
                if todo==0 {break;}
            }
        }
        self.resize_to(old+kg);
    }
    /// Represent the *accepted* solid mass, not a second source of chemistry.
    /// Growth and dissolution advance a common face distance (m^(1/3));
    /// tiny crystals vanish first on dissolution. New nucleation is a
    /// bounded reduced model driven by supersaturation, not measured kinetics.
    pub fn sync(&mut self, target_kg:f64, supersaturation:f64) {
        if !target_kg.is_finite() || target_kg<0. {return;}
        if target_kg==0. {self.masses.fill(0.);self.nucleation_credit=0.;return;}
        let old=self.total_kg();
        let gain=target_kg-old;
        if gain>0. {
            let empty=self.count()==0;
            let excess=(supersaturation-self.material.supersaturation_threshold).max(0.);
            self.nucleation_credit+=(gain/self.material.seed_kg)*(excess/0.035).min(1.);
            let wanted=if empty {self.material.initial_sites.min(8).max(1)}
                else {self.nucleation_credit.floor().min(4.) as usize};
            let count=wanted.min(self.masses.iter().filter(|&&m|m==0.).count());
            if count>0 {
                let seed=(gain*0.25/count as f64).min(self.material.seed_kg);
                for m in self.masses.iter_mut().filter(|m|**m==0.).take(count) {*m=seed;}
                self.nucleation_credit=(self.nucleation_credit-count as f64).max(0.);
            }
        } else if gain<0. {
            self.nucleation_credit=0.;
        }
        self.resize_to(target_kg);
    }
    fn resize_to(&mut self, target:f64) {
        let old=self.total_kg();
        if target==0. {self.masses.fill(0.);return;}
        if old==0. {self.masses[0]=target;return;}
        if (target-old).abs()<=1e-15*target.max(1e-12) {return;}
        let radii=self.masses.map(|m|m.cbrt());
        let mut lo=-radii.iter().copied().fold(0.,f64::max);
        let mut hi=target.cbrt();
        // Monotone shared-face growth, exact aggregate mass within rounding.
        for _ in 0..40 {
            let mid=(lo+hi)*0.5;
            let mass=radii.iter().filter(|&&r|r>0.).map(|r|(r+mid).max(0.).powi(3)).sum::<f64>();
            if mass<target {lo=mid;} else {hi=mid;}
        }
        let shift=(lo+hi)*0.5;
        for (m,r) in self.masses.iter_mut().zip(radii) {
            if r>0. {*m=(r+shift).max(0.).powi(3);}
        }
        let sum=self.total_kg();
        if sum>0. {for m in &mut self.masses {*m*=target/sum;}}
        else {self.masses[0]=target;}
    }
}

/// Explicit phase mass inventory. Salt_total = dissolved + solid, and water is conserved
/// except explicit additions. Temperature is an imposed reservoir state, not solved energy.
#[derive(Clone, Debug)]
pub struct CrystallizationModel {
    water_kg: f64,
    total_salt_kg: f64,
    dissolved_kg: f64,
    temperature_c: f64,
    time_s: f64,
    population: CrystalPopulation,
}
impl Default for CrystallizationModel {
    fn default() -> Self {
        Self::new(0.1, 0.038, 25.).expect("valid default")
    }
}
impl CrystallizationModel {
    /// New inventory begins with salt in solid form and water in liquid form.
    pub fn new(water_kg: f64, salt_kg: f64, temperature_c: f64) -> Option<Self> {
        if !water_kg.is_finite()
            || !salt_kg.is_finite()
            || water_kg < 0.
            || salt_kg < 0.
            || water_kg + salt_kg > MAX_INVENTORY_KG
            || nacl_solubility_kg_per_kg_water(temperature_c).is_none()
        {
            return None;
        }
        let mut population=CrystalPopulation::new(NACL_CRYSTAL);
        population.add_solid(salt_kg);
        Some(Self {
            water_kg,
            total_salt_kg: salt_kg,
            dissolved_kg: 0.,
            temperature_c,
            time_s: 0.,
            population,
        })
    }
    pub fn population(&self)->&CrystalPopulation { &self.population }
    pub fn water_kg(&self) -> f64 {
        self.water_kg
    }
    pub fn dissolved_kg(&self) -> f64 {
        self.dissolved_kg
    }
    pub fn solid_kg(&self) -> f64 {
        self.total_salt_kg - self.dissolved_kg
    }
    pub fn total_salt_kg(&self) -> f64 {
        self.total_salt_kg
    }
    pub fn temperature_c(&self) -> f64 {
        self.temperature_c
    }
    pub fn time_s(&self) -> f64 {
        self.time_s
    }
    pub fn equilibrium_dissolved_kg(&self) -> f64 {
        self.total_salt_kg
            .min(self.water_kg * self.solubility_ratio())
    }
    pub fn solubility_ratio(&self) -> f64 {
        nacl_solubility_kg_per_kg_water(self.temperature_c).expect("valid t")
    }
    pub fn saturation_ratio(&self) -> f64 {
        if self.water_kg > 0. {
            self.dissolved_kg / (self.water_kg * self.solubility_ratio())
        } else {
            0.
        }
    }
    pub fn dissolved_mass_fraction(&self) -> f64 {
        let solution_mass = self.water_kg + self.dissolved_kg;
        if solution_mass > 0. {
            self.dissolved_kg / solution_mass
        } else {
            0.
        }
    }
    /// Externally metered mass addition; return represented accepted mass in kg.
    pub fn add_water_kg(&mut self, kg: f64) -> f64 {
        if !kg.is_finite() || kg <= 0. {
            return 0.;
        }
        let old = self.water_kg;
        self.water_kg += kg.min((MAX_INVENTORY_KG - (self.water_kg + self.total_salt_kg)).max(0.));
        self.water_kg - old
    }
    pub fn add_salt_kg(&mut self, kg: f64) -> f64 {
        if !kg.is_finite() || kg <= 0. {
            return 0.;
        }
        let old = self.total_salt_kg;
        self.total_salt_kg +=
            kg.min((MAX_INVENTORY_KG - (self.water_kg + self.total_salt_kg)).max(0.));
        let added=self.total_salt_kg-old;
        self.population.add_solid(added);
        added
    }
    pub fn set_temperature(&mut self, temperature_c: f64) -> bool {
        if nacl_solubility_kg_per_kg_water(temperature_c).is_none() {
            return false;
        }
        self.temperature_c = temperature_c;
        true
    }
    /// Conservative ideal relaxation toward saturation, exact for fixed T and water mass.
    /// Time-step independent, bounded and stable for arbitrarily large finite advances.
    pub fn advance(&mut self, seconds: f64) {
        if !seconds.is_finite() || seconds <= 0. {
            return;
        }
        let saturation=self.saturation_ratio();
        let alpha = -(-seconds / TRANSFER_TIME_S).exp_m1();
        let equilibrium = self.equilibrium_dissolved_kg();
        self.dissolved_kg = (self.dissolved_kg + alpha * (equilibrium - self.dissolved_kg))
            .clamp(0., self.total_salt_kg);
        self.time_s = (self.time_s + seconds).min(f64::MAX);
        self.population.sync(self.solid_kg(),saturation);
    }
    /// Device checkpoint in model units; immutable material parameters are
    /// serialized with the conservative inventories.
    pub fn gpu_state(&self) -> [f32; 16] {
        [self.time_s as f32, (self.water_kg*1e3) as f32,
         (self.total_salt_kg*1e3) as f32, (self.dissolved_kg*1e3) as f32,
         self.temperature_c as f32, SOLUBILITY_T0 as f32, SOLUBILITY_X0 as f32, SOLUBILITY_COEFFICIENTS[0] as f32, SOLUBILITY_COEFFICIENTS[1] as f32, SOLUBILITY_COEFFICIENTS[2] as f32,
         (NACL_KG_MOL/WATER_KG_MOL) as f32, TRANSFER_TIME_S as f32, 0.,0.,0.,0.]
    }
    pub fn accept_gpu_state(&mut self, snapshot: &[f32]) -> bool {
        if snapshot.len()!=16 || snapshot.iter().any(|x|!x.is_finite()) {return false;}
        let old=self.gpu_state();
        if (snapshot[1]-old[1]).abs()>1e-4 || (snapshot[2]-old[2]).abs()>1e-4 ||
            snapshot[4]!=old[4] || snapshot[0]+1e-5<old[0] ||
            snapshot[3]<0. || snapshot[3]>old[2]+1e-4 {return false;}
        let saturation=self.saturation_ratio();
        self.time_s=snapshot[0] as f64;
        self.dissolved_kg=(snapshot[3] as f64/1e3).clamp(0.,self.total_salt_kg);
        self.population.sync(self.solid_kg(),saturation);
        true
    }
    /// UI-oriented stats: water g, dissolved salt g, crystalline salt g, temperature C,
    /// equilibrium capacity g NaCl / 100 g water, saturation ratio, elapsed model s,
    /// equilibrium dissolved g, dissolved solution wt%, total salt g.
    pub fn stats(&self) -> [f32; 10] {
        [
            (self.water_kg * 1e3) as f32,
            (self.dissolved_kg * 1e3) as f32,
            (self.solid_kg() * 1e3) as f32,
            self.temperature_c as f32,
            (self.solubility_ratio() * 100.) as f32,
            self.saturation_ratio() as f32,
            self.time_s.min(f32::MAX as f64) as f32,
            (self.equilibrium_dissolved_kg() * 1e3) as f32,
            (self.dissolved_mass_fraction() * 100.) as f32,
            (self.total_salt_kg * 1e3) as f32,
        ]
    }
}
