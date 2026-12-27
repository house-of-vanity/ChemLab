//! Educational cross-aldol/Claisen-Schmidt reaction ledger. No operating
//! recipe or kinetic calibration: amounts and clock are virtual model units.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Nucleophilicity {
    Unspecified,
    Nucleophilic,
    NonNucleophilic,
}
#[derive(Clone, Copy, Debug)]
pub struct BaseContext {
    pub present: bool,
    pub nucleophilicity: Nucleophilicity,
    /// Abstract proton-transfer competence in the simulated environment.
    /// Not a pKa, concentration, or recommendation for a real base.
    pub competence: f64,
}
impl BaseContext {
    pub fn from_ui(kind: i32, compatible: bool) -> Self {
        let nucleophilicity = match kind {
            1 => Nucleophilicity::Nucleophilic,
            2 => Nucleophilicity::NonNucleophilic,
            _ => Nucleophilicity::Unspecified,
        };
        Self {
            present: kind == 1 || kind == 2,
            nucleophilicity,
            competence: if compatible { 1. } else { 0. },
        }
    }
    fn activity(self) -> f64 {
        if self.present && self.competence.is_finite() {
            self.competence.clamp(0., 1.)
        } else {
            0.
        }
    }
}
#[derive(Clone, Copy, Debug)]
pub struct CarbonylDescriptor {
    pub name: &'static str,
    pub formula: &'static str,
    pub atoms: [u32; 3], // C,H,O
    /// Accessible alpha methyl groups for the two tracked cross-condensations.
    /// Not a universal enolization flag for every mechanism or solvent.
    pub alpha_methyl_groups: u8,
    pub enolization_note: &'static str,
}
pub const SPECIES: [CarbonylDescriptor; 5] = [
    CarbonylDescriptor {
        name: "Benzaldehyde",
        formula: "C7H6O",
        atoms: [7, 6, 1],
        alpha_methyl_groups: 0,
        enolization_note: "No alpha-H; electrophilic carbonyl partner, not this enolate donor.",
    },
    CarbonylDescriptor {
        name: "Acetone",
        formula: "C3H6O",
        atoms: [3, 6, 1],
        alpha_methyl_groups: 2,
        enolization_note: "Enolizable alpha methyl groups; requires compatible acid/base proton transfer. This model uses a base context.",
    },
    CarbonylDescriptor {
        name: "Benzalacetone",
        formula: "C10H10O",
        atoms: [10, 10, 1],
        alpha_methyl_groups: 1,
        enolization_note: "One remaining alpha methyl group can participate in the second cross-condensation.",
    },
    CarbonylDescriptor {
        name: "Dibenzalacetone",
        formula: "C17H14O",
        atoms: [17, 14, 1],
        alpha_methyl_groups: 0,
        enolization_note: "No remaining alpha methyl group for this tracked pathway. Other possible chemistry is outside scope.",
    },
    CarbonylDescriptor {
        name: "Water",
        formula: "H2O",
        atoms: [0, 2, 1],
        alpha_methyl_groups: 0,
        enolization_note: "Condensation coproduct, not a carbonyl donor.",
    },
];
// Abstract equal order rate coefficients, not measured physical rates. Keeping
// both positive represents competing sequential product pathways only.
const K1: f64 = 0.5;
const K2: f64 = 0.18;
#[derive(Clone, Debug)]
pub struct AldolWorldModel {
    pub amounts: [f64; 5], // benzaldehyde, acetone, mono, bis, water
    pub extent: [f64; 2],
    pub time: f64,
}
impl Default for AldolWorldModel {
    fn default() -> Self {
        Self::preset(0)
    }
}
impl AldolWorldModel {
    pub fn preset(preset: i32) -> Self {
        Self {
            amounts: match preset {
                1 => [1., 0., 0., 0., 0.],
                2 => [0., 1., 0., 0., 0.],
                3 => [0.; 5],
                _ => [2., 1., 0., 0., 0.],
            },
            extent: [0.; 2],
            time: 0.,
        }
    }
    /// Add only the two modeled carbonyl reactants, conserving the virtual ledger.
    pub fn add_species(&mut self, species: usize, units: f64) -> f64 {
        if species > 1 || !units.is_finite() || units <= 0. {
            return 0.;
        }
        let total: f64 = self.amounts.iter().sum();
        let accepted = units.min((12. - total).max(0.));
        let old = self.amounts[species];
        self.amounts[species] += accepted;
        self.amounts[species] - old
    }
    pub fn atoms(&self) -> [f64; 3] {
        std::array::from_fn(|i| {
            self.amounts
                .iter()
                .zip(SPECIES)
                .map(|(n, s)| n * s.atoms[i] as f64)
                .sum()
        })
    }
    /// Instantaneous abstract mass-action propensities. The separate base
    /// competence gates them; nucleophilicity alone is NOT an activity predictor.
    pub fn rates(&self, base: BaseContext) -> [f64; 2] {
        let [b, a, m, _, _] = self.amounts;
        let c = base.activity();
        [K1 * c * b * a, K2 * c * b * m]
    }
    pub fn advance(&mut self, dt: f64, base: BaseContext) {
        if !dt.is_finite() || dt <= 0. {
            return;
        }
        let activity = base.activity();
        if activity > 0. {
            // Bounded conservative substeps. Both channels consume the shared
            // aldehyde inventory, hence project competing extents together.
            let steps = (dt / 0.05).ceil().clamp(1., 1024.) as usize;
            let h = dt / steps as f64;
            for _ in 0..steps {
                let [b, a, m, _, _] = self.amounts;
                if b <= 0. {
                    break;
                }
                let mut x = a * (-(-K1 * activity * b * h).exp_m1());
                let mut y = m * (-(-K2 * activity * b * h).exp_m1());
                let total = x + y;
                if total > b {
                    let scale = b / total;
                    x *= scale;
                    y *= scale;
                }
                // Each atom-balanced channel transfers exactly its computed extent.
                self.amounts[0] = (b - x - y).max(0.);
                self.amounts[1] = a - x;
                self.amounts[2] = m + x - y;
                self.amounts[3] += y;
                self.amounts[4] += x + y;
                self.extent[0] += x;
                self.extent[1] += y;
            }
        }
        self.time = (self.time + dt).min(1e8);
    }
    /// The currently documented illustrative constants, exported to the
    /// device so the GPU and CPU cannot silently choose different rates.
    pub fn gpu_constants() -> [f32;2] {
        [K1 as f32,K2 as f32]
    }
    pub fn apply_gpu_state(&mut self, values: &[f32]) -> bool {
        if values.len()!=8 || values.iter().any(|v|!v.is_finite()) ||
            values[..5].iter().any(|&v|v<0.) || values[5] as f64+1e-5<self.time {
            return false;
        }
        let [b,a,m,d,w]=self.amounts;
        let dx=values[6] as f64-self.extent[0];
        let dy=values[7] as f64-self.extent[1];
        // Extents are monotonic; minor floating point drift is acceptable
        // only within the tested checkpoint tolerance.
        if dx < -2e-5 || dy < -2e-5 {return false;}
        let x=dx.max(0.).min(a).min(b);
        let y=dy.max(0.).min(m+x).min((b-x).max(0.));
        let next=[b-x-y,a-x,m+x-y,d+y,w+x+y];
        if (x-dx).abs()>2e-5 || (y-dy).abs()>2e-5 ||
            next.iter().zip(values).any(|(x,y)|(x-*y as f64).abs()>2e-5*(1.+x.abs())) {
            return false;
        }
        self.amounts=next;
        self.extent[0]+=x;
        self.extent[1]+=y;
        self.time=self.time.max(values[5] as f64);
        true
    }
    pub fn stats(&self) -> [f32; 8] {
        [
            self.amounts[0],
            self.amounts[1],
            self.amounts[2],
            self.amounts[3],
            self.amounts[4],
            self.time,
            self.extent[0],
            self.extent[1],
        ]
        .map(|x| x as f32)
    }
}
