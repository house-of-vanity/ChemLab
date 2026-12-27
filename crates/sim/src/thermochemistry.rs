//! Reusable constant-pressure thermochemical primitives in SI units.
//! References are pure material standard states, not concentrated-mixture models.
//! See docs/thermochemistry.md for source measurements and scope.

pub const GAS_CONSTANT_J_MOL_K: f64 = 8.314_462_618_153_24;
pub const REFERENCE_TEMPERATURE_K: f64 = 298.15;
/// Numerical validity bound, not a physical activation limit or a safety limit.
/// Extremely large rate changes require a different solver/time scale.
pub const MAX_ABS_LOG_RATE_RATIO: f64 = 50.0;

#[derive(Clone, Copy, Debug)]
pub struct ThermochemicalReference {
    pub name: &'static str,
    pub formation_enthalpy_j_mol: f64,
    pub heat_capacity_j_mol_k: f64,
}

// NIST condensed formation and heat capacity references (see documentation).
// Same order as chemistry::reaction::ESTER_SPECIES.
pub const ESTERIFICATION_REFERENCES: [ThermochemicalReference; 4] = [
    ThermochemicalReference {
        name: "Acetic acid (l)",
        formation_enthalpy_j_mol: -483_520.,
        heat_capacity_j_mol_k: 123.1,
    },
    ThermochemicalReference {
        name: "Ethanol (l)",
        formation_enthalpy_j_mol: -277_600.,
        heat_capacity_j_mol_k: 112.4,
    },
    ThermochemicalReference {
        name: "Ethyl acetate (l)",
        formation_enthalpy_j_mol: -478_820.,
        heat_capacity_j_mol_k: 169.6,
    },
    ThermochemicalReference {
        name: "Water (l)",
        formation_enthalpy_j_mol: -285_830.,
        heat_capacity_j_mol_k: 75.38,
    },
];
pub const WATER_STANDARD_VAPOR_FORMATION_J_MOL: f64 = -241_826.;

/// Stoichiometric coefficients are signed: reactants negative, products positive.
/// All supplied formation enthalpies must refer to the same temperature and
/// standard state convention; balance of species is the caller's responsibility.
pub fn reaction_enthalpy_j_mol(terms: &[(f64, f64)]) -> Option<f64> {
    if terms.is_empty() {
        return None;
    }
    let mut sum = 0.0;
    for &(nu, h) in terms {
        if !nu.is_finite() || !h.is_finite() {
            return None;
        }
        sum += nu * h;
        if !sum.is_finite() {
            return None;
        }
    }
    Some(sum)
}

/// Ideal additive extensive heat capacity. Inputs (amount mol, molar Cp J/mol/K).
/// No excess heat capacity correction. An empty or zero-capacity system has no
/// well-defined temperature update and returns None.
pub fn heat_capacity_j_k(terms: &[(f64, f64)]) -> Option<f64> {
    let mut capacity = 0.0;
    for &(amount, cp) in terms {
        if !amount.is_finite() || amount < 0.0 || !cp.is_finite() || cp <= 0.0 {
            return None;
        }
        capacity += amount * cp;
        if !capacity.is_finite() {
            return None;
        }
    }
    (capacity > 0.0).then_some(capacity)
}

/// Sensible heat deposited into the system by a reaction. Negative extent
/// represents the reverse direction. Endothermic reaction reduces sensible heat.
pub fn reaction_heat_j(delta_h_j_mol: f64, extent_mol: f64) -> Option<f64> {
    if !delta_h_j_mol.is_finite() || !extent_mol.is_finite() {
        return None;
    }
    let q = -delta_h_j_mol * extent_mol;
    q.is_finite().then_some(q)
}

/// Apply signed heat at constant positive heat capacity without phase changes.
/// Caller must ensure final state remains in its Cp/phase validity interval.
pub fn temperature_after_heat_k(initial_k: f64, heat_j: f64, cp_j_k: f64) -> Option<f64> {
    if !initial_k.is_finite()
        || initial_k <= 0.0
        || !heat_j.is_finite()
        || !cp_j_k.is_finite()
        || cp_j_k <= 0.0
    {
        return None;
    }
    let final_k = initial_k + heat_j / cp_j_k;
    (final_k.is_finite() && final_k > 0.0).then_some(final_k)
}

/// Ideal adiabatic isobaric energy closure when reaction changes heat capacity.
/// H_total = H_chemical(ref) + Cp * (T - T_ref). This solves the same ledger
/// for final T and avoids pretending Cp_before is still valid after the reaction.
/// ΔH must be referenced at `REFERENCE_TEMPERATURE_K`. No mixing or phase-change
/// enthalpy is implied; external heat and transfer must be separately metered.
pub fn adiabatic_temperature_after_reaction_k(
    initial_k: f64,
    before_cp_j_k: f64,
    after_cp_j_k: f64,
    delta_h_ref_j_mol: f64,
    extent_mol: f64,
) -> Option<f64> {
    if !initial_k.is_finite()
        || initial_k <= 0.0
        || !before_cp_j_k.is_finite()
        || before_cp_j_k <= 0.0
        || !after_cp_j_k.is_finite()
        || after_cp_j_k <= 0.0
    {
        return None;
    }
    let q = reaction_heat_j(delta_h_ref_j_mol, extent_mol)?;
    let sensible_before = before_cp_j_k * (initial_k - REFERENCE_TEMPERATURE_K);
    temperature_after_heat_k(REFERENCE_TEMPERATURE_K, sensible_before + q, after_cp_j_k)
}

/// Arrhenius k(T)/k(T_ref), valid only when the same measured apparent activation
/// energy and pre-exponential factor apply. Signed apparent Ea is permitted.
/// Returns None for nonfinite inputs or |ln(ratio)| > 50, rather than silently
/// saturating or creating infinitely fast reactions. This function supplies no
/// empirical rate coefficients or activation energies for specific reactions.
pub fn arrhenius_ratio(activation_j_mol: f64, reference_k: f64, temperature_k: f64) -> Option<f64> {
    if !activation_j_mol.is_finite()
        || !reference_k.is_finite()
        || reference_k <= 0.0
        || !temperature_k.is_finite()
        || temperature_k <= 0.0
    {
        return None;
    }
    if activation_j_mol == 0.0 || reference_k == temperature_k {
        return Some(1.0);
    }
    let log_ratio = (activation_j_mol / GAS_CONSTANT_J_MOL_K)
        * ((temperature_k - reference_k) / reference_k)
        / temperature_k;
    if !log_ratio.is_finite() || log_ratio.abs() > MAX_ABS_LOG_RATE_RATIO {
        return None;
    }
    Some(log_ratio.exp())
}

/// Standard-state liquid reaction enthalpy at 298.15 K from independent pure
/// component formation data. It is not a concentration-dependent heat of mixing.
pub fn esterification_delta_h_j_mol() -> f64 {
    let [a, b, c, d] = ESTERIFICATION_REFERENCES.map(|s| s.formation_enthalpy_j_mol);
    c + d - a - b
}

/// Constant Cp estimate at 298.15 K. `amounts` specifies physical moles, unlike
/// the existing normalized esterification demonstration's model amounts.
pub fn esterification_ideal_heat_capacity_j_k(amounts: [f64; 4]) -> Option<f64> {
    let terms: [(f64, f64); 4] = std::array::from_fn(|i| {
        (
            amounts[i],
            ESTERIFICATION_REFERENCES[i].heat_capacity_j_mol_k,
        )
    });
    heat_capacity_j_k(&terms)
}
