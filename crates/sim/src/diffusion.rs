//! Coarse-grained Brownian transport (Fick law). Amounts cross only the
//! accessible faces supplied by each geometry. D belongs to a species/phase,
//! never to the renderer or the clock. See docs/diffusion.md.
#[inline]
pub fn explicit_fraction(d_m2_s: f64, dt_s: f64, distance_m: f64) -> f64 {
    d_m2_s * dt_s / (distance_m * distance_m)
}
/// Exact symmetric two-compartment exchange for equal accessible volumes.
#[inline]
pub fn pair_fraction(d_m2_s: f64, dt_s: f64, distance_m: f64) -> f64 {
    -(-2. * explicit_fraction(d_m2_s, dt_s, distance_m)).exp_m1() * 0.5
}
/// Conservative signed face transfer (positive from A to B).
#[inline]
pub fn face_flux(fraction: f64, accessible_volume: f64, a_concentration: f64, b_concentration: f64) -> f64 {
    fraction * accessible_volume * (a_concentration - b_concentration)
}
/// RMS displacement in one spatial direction for a uniform medium.
pub fn rms_axis_m(d_m2_s: f64, time_s: f64) -> f64 {
    (2. * d_m2_s * time_s).sqrt()
}
