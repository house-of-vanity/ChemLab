//! Shared enthalpy convention: total = sensible + stored chemical/phase enthalpy.
use std::ops::{Add, Div, Mul, Sub};

/// Convert total enthalpy and a separately accounted chemical/phase term to
/// temperature, relative to the chosen reference. Works in f32 or f64.
pub fn temperature_c<T>(total: T, stored: T, capacity: T, reference: T) -> T
where
    T: Sub<Output = T> + Div<Output = T> + Add<Output = T>,
{
    (total - stored) / capacity + reference
}
/// Inverse of temperature_c. Units: capacity J/K, enthalpy J, temperature C.
pub fn total_enthalpy_j<T>(temperature: T, stored: T, capacity: T, reference: T) -> T
where
    T: Sub<Output = T> + Mul<Output = T> + Add<Output = T>,
{
    (temperature - reference) * capacity + stored
}
