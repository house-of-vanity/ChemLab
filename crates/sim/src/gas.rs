//! Reusable sealed-cell passive gas tracer for a virtual educational chamber.
//! This module has no reagent generation, source/release controls, pressure,
//! buoyancy, toxicity thresholds, or calibrated exposure model.
use crate::atmosphere::Atmosphere;
use crate::{N, NX, NY, NZ, ix};

/// Measured dilute binary diffusivity at the stated reference conditions.
#[derive(Clone, Copy, Debug)]
pub struct GasSpecies {
    pub name: &'static str,
    pub molar_mass_g_mol: f64,
    pub diffusivity_m2_s: f64,
    pub diffusivity_uncertainty_m2_s: f64,
    pub reference_temperature_c: f64,
    pub reference_pressure_pa: f64,
    pub diffusion_reference: &'static str,
    pub molar_mass_reference: &'static str,
}
/// Ammonia tracer in air: 0.228 +/- 0.012 cm^2/s at 25 C, 1 atm.
pub const AMMONIA: GasSpecies = GasSpecies {
    name: "NH3 in air (virtual trace)",
    molar_mass_g_mol: 17.0305,
    diffusivity_m2_s: 2.28e-5,
    diffusivity_uncertainty_m2_s: 1.2e-6,
    reference_temperature_c: 25.,
    reference_pressure_pa: 101325.,
    diffusion_reference: "https://doi.org/10.1080/00032718908052375",
    molar_mass_reference: "https://webbook.nist.gov/cgi/cbook.cgi?Name=ammonia",
};
pub const GAS_CELL_EDGE_M: f64 = 0.005;
pub const GAS_CELL_VOLUME_M3: f64 = GAS_CELL_EDGE_M * GAS_CELL_EDGE_M * GAS_CELL_EDGE_M;
const INITIAL_TRACE_PPM: f64 = 5.; // fixed, low, arbitrary educational initial field
const TARGET_DT_S: f64 = 0.05;
// A checkpoint may cover many already-completed device-resident ticks.
const MAX_SCALAR_CHECKPOINT_DT_S: f64 = 10.;

/// Passive conservative gas diffusion with finite-volume concentration. The
/// carrier air molar density is the ideal reference density, not a computed
/// local pressure. All boundary and masked faces are impermeable (zero flux).
#[derive(Clone)]
pub struct GasDiffusionWorld {
    pub species: GasSpecies,
    active: Vec<bool>,
    faces: Vec<(usize, usize)>,
    moles: Vec<f64>,
    next: Vec<f64>,
    carrier_moles_per_cell: f64,
    active_count: usize,
    pub elapsed_s: f64,
}
impl Default for GasDiffusionWorld {
    fn default() -> Self {
        Self::new()
    }
}
impl GasDiffusionWorld {
    fn empty_with_mask(species: GasSpecies, active: Vec<bool>) -> Self {
        assert_eq!(active.len(), N);
        assert!(species.diffusivity_m2_s.is_finite() && species.diffusivity_m2_s > 0.);
        assert!(species.reference_pressure_pa.is_finite() && species.reference_pressure_pa > 0.);
        assert!(
            species.reference_temperature_c.is_finite()
                && species.reference_temperature_c > -273.15
        );
        let mut faces = Vec::new();
        for z in 0..NZ {
            for y in 0..NY {
                for x in 0..NX {
                    let i = ix(x, y, z);
                    if !active[i] {
                        continue;
                    }
                    for j in [
                        if x + 1 < NX {
                            Some(ix(x + 1, y, z))
                        } else {
                            None
                        },
                        if y + 1 < NY {
                            Some(ix(x, y + 1, z))
                        } else {
                            None
                        },
                        if z + 1 < NZ {
                            Some(ix(x, y, z + 1))
                        } else {
                            None
                        },
                    ]
                    .into_iter()
                    .flatten()
                    {
                        if active[j] {
                            faces.push((i, j));
                        }
                    }
                }
            }
        }
        let active_count = active.iter().filter(|v| **v).count();
        let carrier_moles_per_cell = Atmosphere::ideal_total_moles(
            GAS_CELL_VOLUME_M3,
            species.reference_pressure_pa,
            species.reference_temperature_c,
        );
        Self {
            species,
            active,
            faces,
            moles: vec![0.; N],
            next: vec![0.; N],
            carrier_moles_per_cell,
            active_count,
            elapsed_s: 0.,
        }
    }
    /// Fixed virtual initial condition, not a source or real-world release.
    pub fn new() -> Self {
        let mut w = Self::empty_with_mask(AMMONIA, vec![true; N]);
        let trace_mol = w.carrier_moles_per_cell * INITIAL_TRACE_PPM * 1e-6;
        for z in 9..15 {
            for y in 2..5 {
                for x in 9..15 {
                    w.moles[ix(x, y, z)] = trace_mol;
                }
            }
        }
        w
    }
    pub fn reset(&mut self) {
        *self = Self::new();
    }
    pub fn is_active(&self, i: usize) -> bool {
        self.active.get(i).copied().unwrap_or(false)
    }
    pub fn moles(&self) -> &[f64] {
        &self.moles
    }
    pub fn total_moles(&self) -> f64 {
        self.moles.iter().sum()
    }
    pub fn concentration_ppm(&self, i: usize) -> Option<f64> {
        if self.is_active(i) {
            Some(1e6 * self.moles[i] / self.carrier_moles_per_cell)
        } else {
            None
        }
    }
    /// Shared CPU/GPU integration schedule; the shader receives only the
    /// dimensionless coefficient, never species-specific rules.
    pub fn diffusion_plan(&self, dt: f64) -> Option<(usize, f64, f64)> {
        if !dt.is_finite() || dt <= 0. {return None;}
        let dt=dt.min(1.);
        let stable_dt=(0.15 * GAS_CELL_EDGE_M * GAS_CELL_EDGE_M / self.species.diffusivity_m2_s).min(TARGET_DT_S);
        let count=(dt/stable_dt).ceil() as usize;
        let coefficient=crate::diffusion::explicit_fraction(self.species.diffusivity_m2_s,dt/count as f64,GAS_CELL_EDGE_M);
        Some((count, coefficient, dt))
    }
    pub fn scalar_ppm(&self) -> Vec<f32> {
        self.moles.iter().map(|q| (q/self.carrier_moles_per_cell*1e6) as f32).collect()
    }
    pub fn active_mask(&self) -> Vec<i32> {
        self.active.iter().map(|&v| i32::from(v)).collect()
    }
    /// Accept a compute backend result only when the nonnegative and sealed
    /// inventory constraints hold. Correct tiny f32 summation drift once
    /// per checkpoint; larger discrepancy is rejected without modifying state.
    /// A checkpoint includes the actual elapsed resident time (up to 10 s),
    /// not the 1 s maximum for a single CPU integration plan.
    pub fn apply_scalar_ppm(&mut self, ppm: &[f32], dt:f64) -> bool {
        if !dt.is_finite() || dt <= 0. || dt > MAX_SCALAR_CHECKPOINT_DT_S { return false; }
        if ppm.len()!=N || ppm.iter().zip(&self.active).any(|(&q,&active)|
            !q.is_finite() || q<0. || (!active && q!=0.)) { return false; }
        let total=self.total_moles();
        let scale=self.carrier_moles_per_cell*1e-6;
        let predicted=ppm.iter().map(|&q| q as f64*scale).sum::<f64>();
        let max=self.moles.iter().copied().fold(0.,f64::max);
        if ppm.iter().any(|&q| q as f64*scale > max*1.00001+1e-24) {return false;}
        if (total-predicted).abs()>1e-5*total.max(1e-24) {return false;}
        if total>0. && predicted<=0. {return false;}
        let correction=if predicted>0. {total/predicted} else {1.};
        if ppm.iter().any(|&q| q as f64*scale*correction > max*1.00001+1e-24) {return false;}
        for (m,&q) in self.moles.iter_mut().zip(ppm) { *m=q as f64*scale*correction; }
        self.elapsed_s+=dt;
        true
    }
    /// Symmetric explicit Fick finite-volume face flux. Each face is evaluated
    /// from the same old state, preserving symmetry and preventing a cascade
    /// across multiple cells in one substep. dt is bounded for six-face CFL.
    pub fn step(&mut self, dt: f64) {
        let Some((count,coefficient,dt))=self.diffusion_plan(dt) else {return;};
        for _ in 0..count {
            self.next.copy_from_slice(&self.moles);
            for &(a, b) in &self.faces {
                let flux = crate::diffusion::face_flux(coefficient, 1., self.moles[a], self.moles[b]);
                self.next[a] -= flux;
                self.next[b] += flux;
            }
            std::mem::swap(&mut self.moles, &mut self.next);
        }
        self.elapsed_s += dt;
    }
    pub fn fields(&self) -> Vec<f32> {
        self.moles
            .iter()
            .enumerate()
            .flat_map(|(i, q)| {
                if self.active[i] {
                    [
                        1.,
                        (q / self.carrier_moles_per_cell * 1e6) as f32,
                        0.,
                        self.species.reference_temperature_c as f32,
                    ]
                } else {
                    [0.; 4]
                }
            })
            .collect()
    }
    /// [volume mean ppm, peak ppm, simulated seconds, total modeled tracer mol]
    pub fn stats(&self) -> [f32; 4] {
        let total = self.total_moles();
        let peak = self.moles.iter().copied().fold(0., f64::max);
        let mean = if self.active_count > 0 {
            total / self.active_count as f64
        } else {
            0.
        };
        [
            (mean / self.carrier_moles_per_cell * 1e6) as f32,
            (peak / self.carrier_moles_per_cell * 1e6) as f32,
            self.elapsed_s as f32,
            total as f32,
        ]
    }
    pub fn probe(&self, x: usize, y: usize, z: usize) -> Option<[f32; 2]> {
        if x >= NX || y >= NY || z >= NZ {
            return None;
        }
        self.concentration_ppm(ix(x, y, z))
            .map(|ppm| [ppm as f32, self.species.reference_temperature_c as f32])
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn exact_face_flux_in_all_six_directions() {
        let mut w = GasDiffusionWorld::empty_with_mask(AMMONIA, vec![true; N]);
        let i = ix(12, 10, 12);
        let q = w.carrier_moles_per_cell * 1e-6;
        w.moles[i] = q;
        w.step(0.05);
        let a = AMMONIA.diffusivity_m2_s * 0.05 / (GAS_CELL_EDGE_M * GAS_CELL_EDGE_M);
        for j in crate::adjacent(12, 10, 12) {
            assert!((w.moles[j] - q * a).abs() < 1e-24);
        }
        assert!((w.moles[i] - q * (1. - 6. * a)).abs() < 1e-24);
        assert_eq!(w.moles.iter().filter(|v| **v > 0.).count(), 7);
        assert!((w.total_moles() - q).abs() < 1e-24);
    }
    #[test]
    fn impermeable_internal_mask_blocks_flux_and_readback() {
        let mut mask = vec![true; N];
        for z in 0..NZ {
            for y in 0..NY {
                mask[ix(12, y, z)] = false;
            }
        }
        let mut w = GasDiffusionWorld::empty_with_mask(AMMONIA, mask);
        w.moles[ix(11, 10, 12)] = w.carrier_moles_per_cell * 1e-6;
        let m = w.total_moles();
        for _ in 0..100 {
            w.step(0.05)
        }
        for z in 0..NZ {
            for y in 0..NY {
                for x in 12..NX {
                    assert_eq!(w.moles[ix(x, y, z)], 0.);
                }
            }
        }
        assert!((w.total_moles() - m).abs() < 1e-20);
        assert_eq!(w.probe(12, 10, 12), None);
        assert_eq!(
            &w.fields()[4 * ix(12, 10, 12)..4 * ix(12, 10, 12) + 4],
            &[0.; 4]
        );
    }
    #[test]
    fn uniform_trace_remains_exactly_uniform() {
        let mut w = GasDiffusionWorld::empty_with_mask(AMMONIA, vec![true; N]);
        let q = w.carrier_moles_per_cell * 1e-6;
        w.moles.fill(q);
        for _ in 0..100 {
            w.step(0.05)
        }
        assert!(w.moles.iter().all(|&m| m == q));
    }
    #[test]
    fn corner_face_does_not_wrap_across_sealed_chamber() {
        let mut w = GasDiffusionWorld::empty_with_mask(AMMONIA, vec![true; N]);
        w.moles[0] = w.carrier_moles_per_cell * 1e-6;
        w.step(0.05);
        assert_eq!(w.moles.iter().filter(|v| **v > 0.).count(), 4);
        assert_eq!(w.moles[ix(NX - 1, 0, 0)], 0.);
        assert_eq!(w.moles[ix(0, NY - 1, 0)], 0.);
        assert_eq!(w.moles[ix(0, 0, NZ - 1)], 0.);
    }
}
