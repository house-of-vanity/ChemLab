//! Newtonian planar Couette benchmark: transient viscosity diffusion between
//! no-slip plates. Exact series for a fixed wall velocity, isothermal properties.
//! Not a bulk CFD solver or a solid constitutive law.
const G: f64 = 9.80665;
#[derive(Clone, Copy, Debug)]
pub struct ShearLayer {
    pub density_kg_m3: f64,
    pub viscosity_pa_s: f64,
    pub gap_m: f64,
    pub wall_speed_m_s: f64,
}
impl ShearLayer {
    pub fn new(rho: f64, mu: f64, gap: f64, wall_speed: f64) -> Option<Self> {
        if ![rho, mu, gap, wall_speed].iter().all(|x| x.is_finite())
            || rho <= 0.
            || mu <= 0.
            || gap <= 0.
            || wall_speed < 0.
        {
            return None;
        }
        Some(Self {
            density_kg_m3: rho,
            viscosity_pa_s: mu,
            gap_m: gap,
            wall_speed_m_s: wall_speed,
        })
    }
    pub fn nu_m2_s(self) -> f64 {
        self.viscosity_pa_s / self.density_kg_m3
    }
    pub fn timescale_s(self) -> f64 {
        self.gap_m.powi(2) / self.nu_m2_s()
    }
    pub fn steady_stress_pa(self) -> f64 {
        self.viscosity_pa_s * self.wall_speed_m_s / self.gap_m
    }
    pub fn hydrostatic_delta_pa(self, depth_m: f64) -> f64 {
        self.density_kg_m3 * G * depth_m.max(0.)
    }
    /// Velocity for a wall started at t=0. Interior initial velocity is zero;
    /// boundaries obey no slip. At very small dimensionless time use the
    /// half-space diffusion approximation to avoid Gibbs error.
    pub fn velocity_m_s(self, fraction: f64, time_s: f64) -> f64 {
        let y = fraction.clamp(0., 1.);
        if y == 0. {
            return 0.;
        }
        if y == 1. {
            return self.wall_speed_m_s;
        }
        if !time_s.is_finite() || time_s <= 0. {
            return 0.;
        }
        let tau = time_s / self.timescale_s();
        if tau < 1e-4 {
            return self.wall_speed_m_s * erfc_approx((1. - y) / (2. * tau.sqrt()));
        }
        let pi = std::f64::consts::PI;
        let mut u = y;
        for n in 1..=128 {
            let k = n as f64;
            let term = (-k * k * pi * pi * tau).exp();
            if term < 1e-14 {
                break;
            }
            let sign = if n % 2 == 0 { 1. } else { -1. };
            u += 2. * sign * (k * pi * y).sin() * term / (k * pi);
        }
        self.wall_speed_m_s * u.clamp(0., 1.)
    }
}
// Abramowitz-Stegun 7.1.26, max absolute error ~1.5e-7 for erf.
fn erfc_approx(x: f64) -> f64 {
    let t = 1. / (1. + 0.3275911 * x);
    t * (0.254829592
        + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429))))
        * (-x * x).exp()
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn no_slip_and_steady_solution() {
        let l = ShearLayer::new(1000., 0.001, 0.01, 0.02).unwrap();
        assert_eq!(l.velocity_m_s(0., 1.), 0.);
        assert_eq!(l.velocity_m_s(1., 0.), 0.02);
        assert_eq!(l.velocity_m_s(0.5, 0.), 0.);
        assert!((l.velocity_m_s(0.5, 1e5) - 0.01).abs() < 1e-12);
        assert!((l.steady_stress_pa() - 0.002).abs() < 1e-12);
        assert!((l.hydrostatic_delta_pa(0.1) - 980.665).abs() < 1e-8);
    }
    #[test]
    fn viscosity_controls_momentum_diffusion() {
        let a = ShearLayer::new(1000., 0.001, 0.01, 0.02).unwrap();
        let b = ShearLayer::new(1000., 1., 0.01, 0.02).unwrap();
        assert!(b.velocity_m_s(0.5, 0.5) > a.velocity_m_s(0.5, 0.5));
        assert!((b.timescale_s() * 1000. - a.timescale_s()).abs() < 1e-10);
    }
    #[test]
    fn analytical_transient_midplane() {
        let l = ShearLayer::new(1000., 0.001, 0.01, 0.02).unwrap();
        let t = l.timescale_s();
        let expected =
            0.02 * (0.5 - 2. / std::f64::consts::PI * (-std::f64::consts::PI.powi(2)).exp());
        assert!((l.velocity_m_s(0.5, t) - expected).abs() < 1e-11);
    }
}
