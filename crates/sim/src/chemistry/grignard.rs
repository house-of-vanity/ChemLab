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
pub const SOLVENTS: [&str; 2] = ["Tetrahydrofuran · C4H8O", "Diethyl ether · C4H10O"];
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
            "Molecular transformation (idealized)\n{} + Mg → {}\n{} + {} → {}\n{} + H₂O → {} + MgBrOH*\n*formal balance only; not salt speciation.",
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
