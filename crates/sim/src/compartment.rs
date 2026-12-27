//! Reusable closed inventory network; quantities can be mole amounts or
//! normalized equivalents. Geometry and kinetics are separate concerns.
#[derive(Clone, Debug)]
pub struct Inventory<const V: usize, const S: usize> {
    pub amounts: [[f64; S]; V],
}
impl<const V: usize, const S: usize> Default for Inventory<V, S> {
    fn default() -> Self { Self { amounts: [[0.; S]; V] } }
}
impl<const V: usize, const S: usize> Inventory<V, S> {
    pub fn transfer(&mut self, from: usize, to: usize, species: usize, amount: f64) -> bool {
        if from >= V || to >= V || from == to || species >= S || !amount.is_finite()
            || amount < 0. || self.amounts[from][species] < amount { return false; }
        self.amounts[from][species] -= amount;
        self.amounts[to][species] += amount;
        true
    }
    /// Apply a stoichiometric extent atomically. Caller supplies a validated
    /// balanced reaction; reject a request beyond available inventory.
    pub fn react(&mut self, vessel: usize, coefficients: [f64; S], extent: f64) -> bool {
        if vessel >= V || !extent.is_finite() || extent < 0.
            || coefficients.iter().any(|c| !c.is_finite()) { return false; }
        let next = std::array::from_fn(|s| self.amounts[vessel][s] + extent * coefficients[s]);
        if next.iter().any(|q| !q.is_finite() || *q < 0.) { return false; }
        self.amounts[vessel] = next; true
    }
    pub fn elements<const E: usize>(&self, formula: &[[f64; E]; S]) -> [f64; E] {
        std::array::from_fn(|e| self.amounts.iter().map(|v| v.iter().zip(formula).map(|(q,f)| q*f[e]).sum::<f64>()).sum())
    }
    /// Interpolate between balanced extent endpoints in idealized normalized
    /// time. No physical kinetic law or equilibrium is implied.
    pub fn extent_between(&self, end: &Self, progress: f64) -> Self {
        let p = progress.clamp(0.,1.);
        Self { amounts: std::array::from_fn(|v| std::array::from_fn(|s|
            self.amounts[v][s]*(1.-p) + end.amounts[v][s]*p)) }
    }
}
