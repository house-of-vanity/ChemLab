//! A conservative, idealized reversible A+B <-> C+D reaction.
//! Time is dimensionless, not a fitted laboratory rate.
#[derive(Clone, Copy, Debug)]
pub struct Species {
    pub name: &'static str,
    pub atoms_ch_o: [u32; 3],
}
pub const ESTER_SPECIES: [Species; 4] = [
    Species {
        name: "Acetic acid",
        atoms_ch_o: [2, 4, 2],
    },
    Species {
        name: "Ethanol",
        atoms_ch_o: [2, 6, 1],
    },
    Species {
        name: "Ethyl acetate",
        atoms_ch_o: [4, 8, 2],
    },
    Species {
        name: "Water",
        atoms_ch_o: [0, 2, 1],
    },
];
// University of Michigan teaching experiment: apparent concentration quotient.
pub const ESTER_K: f64 = 3.38;
#[derive(Clone, Debug)]
pub struct Reaction2x2 {
    pub amounts: [f64; 4],
    pub k: f64,
    pub time: f64,
    pub reaction_extent: f64,
}
impl Default for Reaction2x2 {
    fn default() -> Self {
        Self::new([1., 1., 0., 0.], ESTER_K)
    }
}
impl Reaction2x2 {
    pub fn new(amounts: [f64; 4], k: f64) -> Self {
        assert!(k.is_finite() && k > 0. && amounts.iter().all(|x| x.is_finite() && *x >= 0.));
        Self {
            amounts,
            k,
            time: 0.,
            reaction_extent: 0.,
        }
    }
    fn drift(&self, x: f64) -> f64 {
        let [a, b, c, d] = self.amounts;
        (a - x) * (b - x) - (c + x) * (d + x) / self.k
    }
    pub fn equilibrium_extent(&self) -> f64 {
        let [a, b, c, d] = self.amounts;
        let mut lo = -c.min(d);
        let mut hi = a.min(b);
        for _ in 0..64 {
            let mid = (lo + hi) * 0.5;
            if self.drift(mid) > 0. {
                lo = mid;
            } else {
                hi = mid;
            }
        }
        (lo + hi) * 0.5
    }
    pub fn advance(&mut self, dt: f64) {
        if !dt.is_finite() || dt <= 0. {
            return;
        }
        let total = self.amounts.iter().sum::<f64>();
        if total <= 0. {
            return;
        }
        let r = self.equilibrium_extent();
        let [a, b, c, d] = self.amounts;
        let q = (1. - 1. / self.k) / total;
        let lambda = ((a + b - 2. * r) + (c + d + 2. * r) / self.k) / total;
        let x = if lambda > 1e-14 {
            let loss = -(-lambda * dt).exp_m1();
            let h = q * r / lambda;
            r * loss * (1. + h) / (1. + h * loss)
        } else {
            0.
        };
        let x = x.clamp(-c.min(d), a.min(b));
        self.amounts = [a - x, b - x, c + x, d + x];
        self.time += dt;
        self.reaction_extent += x;
    }
    /// Add a bounded virtual amount; explicit user input is the only source.
    pub fn add_species(&mut self, index: usize, amount: f64) -> f64 {
        if index >= 4 || !amount.is_finite() || amount <= 0. {
            return 0.;
        }
        let accepted = amount.min((12. - self.amounts.iter().sum::<f64>()).max(0.));
        self.amounts[index] += accepted;
        accepted
    }
    pub fn atom_totals(&self) -> [f64; 3] {
        std::array::from_fn(|i| {
            self.amounts
                .iter()
                .zip(ESTER_SPECIES)
                .map(|(n, s)| n * s.atoms_ch_o[i] as f64)
                .sum()
        })
    }
    /// Device checkpoint: four species, model time, signed reaction extent,
    /// equilibrium constant, spare. Validate the stoichiometric ledger before
    /// accepting the checkpoint; no CPU integration occurs on the GPU path.
    pub fn gpu_state(&self) -> [f32; 8] {
        let [a,b,c,d]=self.amounts;
        [a,b,c,d,self.time,self.reaction_extent,self.k,0.].map(|x|x as f32)
    }
    pub fn apply_gpu_state(&mut self, values: &[f32]) -> bool {
        if values.len()!=8 || values.iter().any(|v| !v.is_finite()) ||
            values[..4].iter().any(|&v|v<0.) || values[4] as f64+1e-5<self.time ||
            (values[6] as f64-self.k).abs()>1e-5 {
            return false;
        }
        let [a,b,c,d]=self.amounts;
        let delta=values[5] as f64-self.reaction_extent;
        let bounded=delta.clamp(-c.min(d),a.min(b));
        let next=[a-bounded,b-bounded,c+bounded,d+bounded];
        if (delta-bounded).abs()>2e-5 ||
            next.iter().zip(values).any(|(x,y)|(x-*y as f64).abs()>2e-5*(1.+x.abs())) {
            return false;
        }
        self.amounts=next;
        self.reaction_extent+=bounded;
        self.time=self.time.max(values[4] as f64);
        true
    }
    pub fn stats(&self) -> [f32; 8] {
        let [a, b, c, d] = self.amounts;
        let quotient = if a * b > 1e-15 {
            c * d / (a * b)
        } else {
            f64::INFINITY
        };
        [
            a as f32,
            b as f32,
            c as f32,
            d as f32,
            self.time as f32,
            quotient as f32,
            (c + self.equilibrium_extent()) as f32,
            self.k as f32,
        ]
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    fn close(a: f64, b: f64) {
        assert!((a - b).abs() < 1e-9, "{a} != {b}");
    }
    #[test]
    fn atoms_and_equilibrium() {
        let mut w = Reaction2x2::default();
        let atoms = w.atom_totals();
        w.advance(1e5);
        for (a, b) in w.atom_totals().into_iter().zip(atoms) {
            close(a, b);
        }
        let x = ESTER_K.sqrt() / (1. + ESTER_K.sqrt());
        close(w.amounts[2], x);
        assert!(w.amounts.iter().all(|n| *n >= 0.));
    }
    #[test]
    fn reverse_and_water_shift() {
        let mut w = Reaction2x2::new([0., 0., 1., 1.], ESTER_K);
        w.advance(1e4);
        assert!(w.amounts[0] > 0.);
        let product = w.amounts[2];
        let mut wetter = Reaction2x2::new([1., 1., 0., 1.], ESTER_K);
        wetter.advance(1e4);
        assert!(wetter.amounts[2] < product);
    }
    #[test]
    fn long_step_agrees_with_short_steps() {
        let mut a = Reaction2x2::default();
        let mut b = a.clone();
        a.advance(30.);
        for _ in 0..300 {
            b.advance(0.1);
        }
        for (a, b) in a.amounts.iter().zip(b.amounts) {
            close(*a, b);
        }
    }
    #[test]
    fn invalid_time_and_empty() {
        let mut w = Reaction2x2::new([0.; 4], ESTER_K);
        w.advance(10.);
        assert_eq!(w.amounts, [0.; 4]);
        let mut w = Reaction2x2::default();
        w.advance(f64::NAN);
        w.advance(-1.);
        assert_eq!(w.time, 0.);
    }
}
