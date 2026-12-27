//! Virtual stoichiometry and qualitative separation, not a laboratory process model.
//! No real operating conditions, catalyst quantities, yields or time calibration.
#[derive(Clone, Debug)]
pub struct Alkylation {
    // benzene, chloromethane, toluene, hydrogen chloride
    pub reactor: [f64; 4],
    // benzene and toluene only: simplified condensable inventory.
    pub vapor: [f64; 2],
    pub receiver: [f64; 2],
    pub extent: f64,
    pub time: f64,
}
/// NIST normal boiling-point references (K), not operating temperatures.
pub const BENZENE_BP_K: f64 = 353.3;
pub const TOLUENE_BP_K: f64 = 383.8;
pub const ATOMS: [[u32; 3]; 4] = [[6, 6, 0], [1, 3, 1], [7, 8, 0], [0, 1, 1]];
impl Default for Alkylation {
    fn default() -> Self {
        Self {
            reactor: [1., 1., 0., 0.],
            vapor: [0.; 2],
            receiver: [0.; 2],
            extent: 0.,
            time: 0.,
        }
    }
}
impl Alkylation {
    pub fn atoms(&self) -> [f64; 3] {
        let n = [
            self.reactor[0] + self.vapor[0] + self.receiver[0],
            self.reactor[1],
            self.reactor[2] + self.vapor[1] + self.receiver[1],
            self.reactor[3],
        ];
        std::array::from_fn(|i| n.iter().zip(ATOMS).map(|(x, a)| x * a[i] as f64).sum())
    }
    pub fn advance(&mut self, dt: f64, catalyst: bool, transfer: bool, condenser: bool) {
        if !dt.is_finite() || dt <= 0. {
            return;
        }
        // Bounded virtual extent; the catalyst changes only the illustrative clock.
        let n = self.reactor[0].min(self.reactor[1]);
        let k = if catalyst { 0.4 } else { 0.04 };
        let x = n * (-(-k * dt).exp_m1());
        self.reactor[0] -= x;
        self.reactor[1] -= x;
        self.reactor[2] += x;
        self.reactor[3] += x;
        self.extent += x;
        if transfer {
            // Deliberately qualitative: benzene is the more volatile component.
            // This is NOT a vapor-liquid equilibrium or distillation calibration.
            for (j, species) in [0, 2].into_iter().enumerate() {
                let factor = if j == 0 { 0.08 } else { 0.04 };
                let flow = self.reactor[species] * (-(-factor * dt).exp_m1());
                self.reactor[species] -= flow;
                self.vapor[j] += flow;
            }
        }
        if condenser {
            for j in 0..2 {
                let flow = self.vapor[j] * (-(-0.4 * dt).exp_m1());
                self.vapor[j] -= flow;
                self.receiver[j] += flow;
            }
        }
        self.time = (self.time + dt).min(1e8);
    }
    pub fn stats(&self) -> [f32; 10] {
        [
            self.reactor[0],
            self.reactor[1],
            self.reactor[2],
            self.reactor[3],
            self.vapor[0],
            self.vapor[1],
            self.receiver[0],
            self.receiver[1],
            self.extent,
            self.time,
        ]
        .map(|x| x as f32)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn balance(a: [f64; 3], b: [f64; 3]) {
        for i in 0..3 {
            assert!((a[i] - b[i]).abs() < 1e-10);
        }
    }
    #[test]
    fn catalyst_changes_rate_not_atom_balance() {
        let mut a = Alkylation::default();
        let mut b = a.clone();
        let atoms = a.atoms();
        a.advance(1., true, false, false);
        b.advance(1., false, false, false);
        assert!(a.extent > b.extent);
        balance(atoms, a.atoms());
        balance(atoms, b.atoms());
        assert_eq!(a.reactor[2], a.reactor[3]);
    }
    #[test]
    fn condenser_transfers_mixed_vapor_and_conserves_species() {
        let mut a = Alkylation::default();
        let atoms = a.atoms();
        for _ in 0..200 {
            a.advance(0.1, true, true, true);
        }
        assert!(a.receiver[0] > 0. && a.receiver[1] > 0.);
        balance(atoms, a.atoms());
        assert!(a.stats().iter().all(|n| n.is_finite() && *n >= 0.));
    }
    #[test]
    fn no_condenser_no_collection() {
        let mut a = Alkylation::default();
        a.advance(10., true, true, false);
        assert!(a.vapor[0] > 0. && a.vapor[1] > 0.);
        assert_eq!(a.receiver, [0.; 2]);
        let before = a.vapor;
        a.advance(1., false, false, true);
        assert!(a.vapor[0] < before[0] && a.receiver[0] > 0.);
    }
    #[test]
    fn normal_boiling_reference_order() {
        assert!(BENZENE_BP_K < TOLUENE_BP_K);
    }
}
