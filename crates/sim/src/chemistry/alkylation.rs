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
    /// Transactional readback of the same idealized ledger advanced on a
    /// device. Check finite, nonnegative state, monotonic extent/clock and
    /// the preexisting atom inventory; reject rather than repair bad data.
    pub fn accept_compute_snapshot(&mut self, values: &[f32], dt:f64) -> bool {
        if values.len()!=10 || !dt.is_finite() || dt<0. ||
            values.iter().any(|&q| !q.is_finite() || q<0.) {return false;}
        let v:Vec<f64>=values.iter().map(|&v|v as f64).collect();
        let candidate=Self { reactor:[v[0],v[1],v[2],v[3]],vapor:[v[4],v[5]],
            receiver:[v[6],v[7]],extent:v[8],time:v[9] };
        let expected=(self.time+dt).min(1e8);
        let tolerance=2e-5;
        if (candidate.time-expected).abs()>tolerance*expected.max(1.) ||
            candidate.extent+tolerance<self.extent ||
            (candidate.reactor[3]-candidate.extent).abs()>tolerance ||
            candidate.reactor[0]>self.reactor[0]+tolerance ||
            candidate.reactor[1]>self.reactor[1]+tolerance ||
            candidate.receiver.iter().zip(self.receiver).any(|(a,b)|*a+tolerance<b) ||
            candidate.atoms().iter().zip(self.atoms()).any(|(a,b)| (*a-b).abs()>tolerance*b.max(1.)) {return false;}
        *self=candidate;true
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
    fn compute_checkpoint_accepts_balanced_switch_and_rejects_bad_snapshot() {
        let mut reference=Alkylation::default();let mut resumed=reference.clone();
        reference.advance(0.7,true,true,true);
        let mut invalid=reference.stats();invalid[6]+=0.01;
        assert!(!resumed.accept_compute_snapshot(&invalid,0.7));
        assert_eq!(resumed.time,0.);
        assert!(resumed.accept_compute_snapshot(&reference.stats(),0.7));
        resumed.advance(0.2,false,false,true);reference.advance(0.2,false,false,true);
        for (a,b) in resumed.stats().into_iter().zip(reference.stats()) {
            assert!((a-b).abs()<2e-6);
        }
    }
    #[test]
    fn normal_boiling_reference_order() {
        assert!(BENZENE_BP_K < TOLUENE_BP_K);
    }
}
