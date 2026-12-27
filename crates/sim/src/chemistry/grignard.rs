//! Symbolic educational Grignard reaction network. No process parameters.
//! Molecular tokens are formula bookkeeping, NOT moles, masses or doses.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Atoms(pub [u32; 5]); // C H O Mg Br
impl std::ops::Add for Atoms {
    type Output = Self;
    fn add(self, rhs: Self) -> Self {
        Self(std::array::from_fn(|i| self.0[i] + rhs.0[i]))
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Reactant {
    pub name: &'static str,
    pub formula: &'static str,
    pub atoms: Atoms,
}
pub const BROMIDES: [Reactant; 3] = [
    Reactant {
        name: "Bromobenzene",
        formula: "C6H5Br",
        atoms: Atoms([6, 5, 0, 0, 1]),
    },
    Reactant {
        name: "Bromoethane",
        formula: "C2H5Br",
        atoms: Atoms([2, 5, 0, 0, 1]),
    },
    Reactant {
        name: "Allyl bromide",
        formula: "C3H5Br",
        atoms: Atoms([3, 5, 0, 0, 1]),
    },
];
pub const CARBONYLS: [Reactant; 3] = [
    Reactant {
        name: "Acetone",
        formula: "C3H6O",
        atoms: Atoms([3, 6, 1, 0, 0]),
    },
    Reactant {
        name: "Acetaldehyde",
        formula: "C2H4O",
        atoms: Atoms([2, 4, 1, 0, 0]),
    },
    Reactant {
        name: "Benzaldehyde",
        formula: "C7H6O",
        atoms: Atoms([7, 6, 1, 0, 0]),
    },
];
pub const SOLVENTS: [&str; 3] = ["Tetrahydrofuran | C4H8O", "Diethyl ether | C4H10O", "Toluene | C7H8 (catalog)"];
pub const MAGNESIUM: Atoms = Atoms([0, 0, 0, 1, 0]);
pub const PROTON_DONOR: Atoms = Atoms([0, 2, 1, 0, 0]);
pub const SALT_LEDGER: Atoms = Atoms([0, 1, 1, 1, 1]); // formal MgBrOH bookkeeping, not physical speciation

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Stage {
    Starting,
    Organomagnesium,
    Transfer,
    Alkoxide,
    Alcohol,
    PhaseView,
}
#[derive(Clone, Debug)]
pub struct GrignardModel {
    pub stage: Stage,
    bromide: usize,
    carbonyl: usize,
    solvent: usize,
}
impl Default for GrignardModel {
    fn default() -> Self {
        Self {
            stage: Stage::Starting,
            bromide: 0,
            carbonyl: 0,
            solvent: 0,
        }
    }
}
impl GrignardModel {
    /// Select catalog symbols before navigating the reaction diagram.
    pub fn select(&mut self, bromide: usize, carbonyl: usize, solvent: usize) -> bool {
        if self.stage != Stage::Starting
            || bromide >= BROMIDES.len()
            || carbonyl >= CARBONYLS.len()
            || solvent >= SOLVENTS.len()
        {
            return false;
        }
        self.bromide = bromide;
        self.carbonyl = carbonyl;
        self.solvent = solvent;
        true
    }
    pub fn bromide(&self) -> Reactant {
        BROMIDES[self.bromide]
    }
    pub fn carbonyl(&self) -> Reactant {
        CARBONYLS[self.carbonyl]
    }
    pub fn solvent(&self) -> &'static str {
        SOLVENTS[self.solvent]
    }
    pub fn organomagnesium(&self) -> Atoms {
        self.bromide().atoms + MAGNESIUM
    }
    pub fn alkoxide(&self) -> Atoms {
        self.organomagnesium() + self.carbonyl().atoms
    }
    pub fn alcohol(&self) -> Atoms {
        let a = self.alkoxide().0;
        Atoms([a[0], a[1] + 1, a[2], 0, 0])
    }
    pub fn alcohol_name(&self) -> &'static str {
        match (self.bromide, self.carbonyl) {
            (0, 0) => "2-Phenylpropan-2-ol",
            (0, 1) => "1-Phenylethanol",
            (0, 2) => "Diphenylmethanol",
            (1, 0) => "2-Methylbutan-2-ol",
            (1, 1) => "Butan-2-ol",
            (1, 2) => "1-Phenylpropan-1-ol",
            (2, 0) => "2-Methylpent-4-en-2-ol",
            (2, 1) => "Pent-4-en-2-ol",
            (2, 2) => "1-Phenylbut-3-en-1-ol",
            _ => unreachable!(),
        }
    }
    pub fn alcohol_class(&self) -> &'static str {
        if self.carbonyl == 0 {
            "tertiary alcohol"
        } else {
            "secondary alcohol"
        }
    }
    /// Inventory grouped by conceptual compartment; includes unreacted symbols
    /// held in the legend. Carrier is contextual metadata, not a consumed token.
    pub fn ledger(&self) -> [Atoms; 3] {
        let z = Atoms::default();
        let c = self.carbonyl().atoms;
        let h = PROTON_DONOR;
        match self.stage {
            Stage::Starting => [self.bromide().atoms + MAGNESIUM, c, h],
            Stage::Organomagnesium => [self.organomagnesium(), c, h],
            Stage::Transfer => [z, self.organomagnesium() + c, h],
            Stage::Alkoxide => [z, self.alkoxide(), h],
            Stage::Alcohol => [z, self.alcohol() + SALT_LEDGER, z],
            Stage::PhaseView => [z, self.alcohol(), SALT_LEDGER],
        }
    }
    pub fn total_atoms(&self) -> Atoms {
        let [a, b, c] = self.ledger();
        a + b + c
    }
    /// Move to the next molecular diagram, not a real experimental operation.
    pub fn next(&mut self) -> bool {
        self.stage = match self.stage {
            Stage::Starting => Stage::Organomagnesium,
            Stage::Organomagnesium => Stage::Transfer,
            Stage::Transfer => Stage::Alkoxide,
            Stage::Alkoxide => Stage::Alcohol,
            Stage::Alcohol => Stage::PhaseView,
            Stage::PhaseView => return false,
        };
        true
    }
    pub fn formula(a: Atoms) -> String {
        let mut s = String::new();
        for (element, n) in ["C", "H", "O", "Mg", "Br"].iter().zip(a.0) {
            if n > 0 {
                s.push_str(element);
                if n > 1 {
                    s.push_str(&n.to_string());
                }
            }
        }
        s
    }
    pub fn board(&self) -> String {
        let reagent = Self::formula(self.organomagnesium());
        let alk = Self::formula(self.alkoxide());
        let product = Self::formula(self.alcohol());
        format!(
            "Molecular transformation (idealized)\n{} + Mg -> {}\n{} + {} -> {}\n{} + H2O -> {} + MgBrOH*\n*formal balance only; not salt speciation.",
            self.bromide().formula,
            reagent,
            reagent,
            self.carbonyl().formula,
            alk,
            alk,
            product
        )
    }
}

// Runtime: normalized formal equivalents, not experimental amounts, rates or
// predicted purification. The fourth compartment is an explicit reserve.
use crate::compartment::Inventory;
pub const SPECIES_COUNT: usize = 10;
pub type Network = Inventory<4, SPECIES_COUNT>;
pub const MG:usize=0; pub const HALIDE:usize=1; pub const CARRIER:usize=2;
pub const IODINE:usize=3; pub const ORGANOMAGNESIUM:usize=4;
pub const CARBONYL:usize=5; pub const ALKOXIDE:usize=6; pub const DONOR:usize=7;
pub const ALCOHOL:usize=8; pub const SALT:usize=9;
pub const RUN_STAGES:usize=6;
pub const ATOMIC_MASS_G_MOL:[f64;6]=[12.011,1.008,15.999,24.305,79.904,126.90447];
pub fn formula_mass(atoms:[f64;6])->f64 {
    atoms.into_iter().zip(ATOMIC_MASS_G_MOL).map(|(a,m)|a*m).sum()
}
#[derive(Clone, Debug)]
pub struct GrignardRuntime {
    pub identity: GrignardModel,
    pub time: f64,
    nodes: Vec<Network>,
}
impl Default for GrignardRuntime {
    fn default()->Self { Self::new(GrignardModel::default()) }
}
impl GrignardRuntime {
    pub fn new(identity:GrignardModel)->Self {
        let mut n=Network::default();
        for s in [MG,HALIDE,CARRIER,IODINE,CARBONYL,DONOR] { n.amounts[3][s]=1.; }
        let mut nodes=vec![n.clone()];
        for s in [MG,HALIDE,CARRIER] { assert!(n.transfer(3,0,s,1.)); }
        nodes.push(n.clone());
        // Iodine is a tracked spectator token, not a calibrated catalyst model.
        assert!(n.transfer(3,0,IODINE,1.));
        let mut r=[0.;SPECIES_COUNT];r[MG]=-1.;r[HALIDE]=-1.;r[ORGANOMAGNESIUM]=1.;
        assert!(n.react(0,r,1.));nodes.push(n.clone());
        // Explicit virtual transfer, not physical isolation or purification.
        for s in [CARRIER,ORGANOMAGNESIUM] { assert!(n.transfer(0,1,s,1.)); }
        nodes.push(n.clone());
        assert!(n.transfer(3,1,CARBONYL,1.));
        let mut r=[0.;SPECIES_COUNT];r[ORGANOMAGNESIUM]=-1.;r[CARBONYL]=-1.;r[ALKOXIDE]=1.;
        assert!(n.react(1,r,1.));nodes.push(n.clone());
        assert!(n.transfer(3,1,DONOR,1.));
        let mut r=[0.;SPECIES_COUNT];r[ALKOXIDE]=-1.;r[DONOR]=-1.;r[ALCOHOL]=1.;r[SALT]=1.;
        assert!(n.react(1,r,1.));nodes.push(n.clone());
        assert!(n.transfer(1,2,SALT,1.));nodes.push(n.clone());
        Self {identity,time:0.,nodes}
    }
    pub fn select(&mut self,b:usize,c:usize,s:usize)->bool {
        if self.time!=0. {return false;}
        let mut identity=self.identity.clone();
        if !identity.select(b,c,s){return false;}
        *self=Self::new(identity);true
    }
    pub fn advance(&mut self, dt:f64) {
        if dt.is_finite() && dt>0. { self.time=(self.time+dt).min(RUN_STAGES as f64); }
    }
    pub fn stage(&self)->usize { (self.time.floor() as usize).min(RUN_STAGES) }
    pub fn snapshot(&self)->Network {
        let s=self.stage();
        if s==RUN_STAGES { return self.nodes[s].clone(); }
        self.nodes[s].extent_between(&self.nodes[s+1],self.time-s as f64)
    }
    pub fn formulas(&self)->[[f64;6];SPECIES_COUNT] {
        let a=|v:Atoms| {let a=v.0;[a[0] as f64,a[1] as f64,a[2] as f64,a[3] as f64,a[4] as f64,0.]};
        [a(MAGNESIUM),a(self.identity.bromide().atoms),
        match self.identity.solvent {0=>[4.,8.,1.,0.,0.,0.],1=>[4.,10.,1.,0.,0.,0.],_=>[7.,8.,0.,0.,0.,0.]},
        [0.,0.,0.,0.,0.,2.],a(self.identity.organomagnesium()),
        a(self.identity.carbonyl().atoms),a(self.identity.alkoxide()),a(PROTON_DONOR),
        a(self.identity.alcohol()),a(SALT_LEDGER)]
    }
    /// Immutable formal timeline, uploaded once for the device ledger.
    pub fn compute_catalog(&self)->Vec<f32> {
        self.nodes.iter().flat_map(|n|n.amounts.iter().flatten())
            .map(|&v|v as f32).chain(self.formulas().into_iter().flatten().map(|v|v as f32)).collect()
    }
    /// GPU readback contains the complete 40-value inventory, normalized
    /// clock and six conserved atom totals. Validate against the same
    /// formal endpoint tables; no chemical kinetics are added.
    pub fn accept_compute_snapshot(&mut self,v:&[f32],dt:f64)->bool {
        if v.len()!=47 || !dt.is_finite() || dt<0. ||
            v.iter().any(|&q|!q.is_finite()||q<0.) {return false;}
        let time=v[40] as f64;
        if time>RUN_STAGES as f64 || time+1e-5<self.time ||
            (time-(self.time+dt).min(RUN_STAGES as f64)).abs()>2e-5 {return false;}
        let mut candidate=self.clone();candidate.time=time;
        if candidate.snapshot().amounts.iter().flatten().zip(&v[..40])
            .any(|(a,&b)| (*a-b as f64).abs()>2e-5) ||
            candidate.atom_totals().iter().zip(&v[41..47]).any(|(a,&b)|(*a-b as f64).abs()>2e-5) {return false;}
        self.time=time;true
    }
    pub fn atom_totals(&self)->[f64;6] { self.snapshot().elements(&self.formulas()) }
}

#[cfg(test)]
mod gpu_checkpoint_tests {
    use super::*;
    #[test]
    fn timeline_catalog_and_checkpoint_preserve_identity_and_atoms() {
        let mut reference=GrignardRuntime::default();
        assert!(reference.select(2,2,2));
        let mut resumed=reference.clone();
        assert_eq!(reference.compute_catalog().len(),340);
        reference.advance(3.75);
        let mut values:Vec<f32>=reference.snapshot().amounts.iter().flatten().map(|&x|x as f32).collect();
        values.push(reference.time as f32);values.extend(reference.atom_totals().map(|x|x as f32));
        let mut bad=values.clone();bad[0]+=0.1;
        assert!(!resumed.accept_compute_snapshot(&bad,3.75));assert_eq!(resumed.time,0.);
        assert!(resumed.accept_compute_snapshot(&values,3.75));
        resumed.advance(0.625);reference.advance(0.625);
        assert_eq!(resumed.snapshot().amounts,reference.snapshot().amounts);
        assert_eq!(resumed.atom_totals(),reference.atom_totals());
    }
}
