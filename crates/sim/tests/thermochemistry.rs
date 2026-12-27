//! Independent reference and numerical closure tests for thermochemistry.
mod common;
use chemlab_sim::thermochemistry::*;
use common::close;

#[test]
fn independently_measured_ester_hydrolysis_matches_formation_hess_cycle() {
    // Wadso 1958, direct liquid-phase calorimetry, reverse of esterification.
    // Compare independent combustion-derived component Hf records (NIST SRD69).
    // Combined component measurement uncertainty ~0.9 kJ/mol, plus 0.2 kJ/mol
    // hydrolysis uncertainty. A 1.2 kJ/mol acceptance band is conservative.
    close(
        "esterification standard state enthalpy J/mol",
        esterification_delta_h_j_mol(),
        -3700.,
        1200.,
        0.,
    );
    let terms: [(f64, f64); 4] = std::array::from_fn(|i| {
        (
            if i < 2 { -1. } else { 1. },
            ESTERIFICATION_REFERENCES[i].formation_enthalpy_j_mol,
        )
    });
    close(
        "generic Hess-law sum",
        reaction_enthalpy_j_mol(&terms).unwrap(),
        esterification_delta_h_j_mol(),
        1e-9,
        0.,
    );
}

#[test]
fn water_phase_change_reference_matches_independent_nbs_calorimetry() {
    // Osborne, Stimson, Ginnings (1939), NBS saturated-water table 2, at 25 C:
    // 583.2 international cal/g = ~43.98 kJ/mol. Compare standard ideal-gas
    // to saturated vapor. Small pressure and gas nonideality differences allowed.
    let direct = 583.2 * 4.1868 * 18.0153;
    let calculated = reaction_enthalpy_j_mol(&[
        (-1., ESTERIFICATION_REFERENCES[3].formation_enthalpy_j_mol),
        (1., WATER_STANDARD_VAPOR_FORMATION_J_MOL),
    ])
    .unwrap();
    close(
        "water vaporization at 25 C J/mol",
        calculated,
        direct,
        100.,
        0.,
    );
    let absorbed = reaction_heat_j(calculated, 1.0).unwrap();
    assert!(absorbed < 0.);
    close(
        "reverse heat",
        reaction_heat_j(calculated, -1.).unwrap(),
        -absorbed,
        1e-9,
        0.,
    );
}

#[test]
fn heat_capacity_references_match_other_calorimetry() {
    // NIST alternate pure-liquid calorimetry: ethanol 112.36 (Ogawa & Murakami,
    // 1986), ethyl acetate 169.30 (Jimenez et al. 1986), acetic acid 123.5
    // (von Reis 1881), all around 298 K. Water 75.35 at 300 K (JANAF table).
    for ((i, expected), tolerance) in [(0, 123.5), (1, 112.36), (2, 169.30), (3, 75.35)]
        .into_iter()
        .zip([1.0, 0.6, 1.0, 0.1])
    {
        close(
            "calorimetric molar Cp J/mol/K",
            ESTERIFICATION_REFERENCES[i].heat_capacity_j_mol_k,
            expected,
            tolerance,
            0.,
        );
    }
    let cp_water = esterification_ideal_heat_capacity_j_k([0., 0., 0., 1.]).unwrap();
    close(
        "water heating 1K",
        temperature_after_heat_k(298.15, 75.35, cp_water).unwrap(),
        299.15,
        0.002,
        0.,
    );
}

#[test]
fn chemical_and_sensible_enthalpy_close_after_reaction_changes_composition() {
    let h = esterification_delta_h_j_mol();
    let cp_a = esterification_ideal_heat_capacity_j_k([1., 1., 0., 0.]).unwrap();
    let cp_b = esterification_ideal_heat_capacity_j_k([0.9, 0.9, 0.1, 0.1]).unwrap();
    let t = adiabatic_temperature_after_reaction_k(298.15, cp_a, cp_b, h, 0.1).unwrap();
    assert!(t > 298.15);
    // Independent ledger reconstructed directly from formation enthalpies and Cp.
    let state_h = |n: [f64; 4], t: f64| -> f64 {
        n.into_iter()
            .zip(ESTERIFICATION_REFERENCES)
            .map(|(n, s)| n * (s.formation_enthalpy_j_mol + s.heat_capacity_j_mol_k * (t - 298.15)))
            .sum()
    };
    close(
        "adiabatic total enthalpy J",
        state_h([0.9, 0.9, 0.1, 0.1], t),
        state_h([1., 1., 0., 0.], 298.15),
        1e-8,
        0.,
    );
    close(
        "reverse restores initial temperature K",
        adiabatic_temperature_after_reaction_k(t, cp_b, cp_a, h, -0.1).unwrap(),
        298.15,
        1e-9,
        0.,
    );
}

#[test]
fn arrhenius_contract_uses_kelvin_and_is_reciprocal() {
    // Analytic formula verification only, illustrative Ea not an ester fit.
    let a = arrhenius_ratio(50_000., 298.15, 308.15).unwrap();
    let b = arrhenius_ratio(50_000., 308.15, 298.15).unwrap();
    assert!(a > 1. && b < 1.);
    close("reciprocal ratio", a * b, 1., 1e-12, 0.);
    close(
        "identity",
        arrhenius_ratio(50_000., 298.15, 298.15).unwrap(),
        1.,
        0.,
        0.,
    );
    close(
        "zero apparent Ea",
        arrhenius_ratio(0., 298.15, 308.15).unwrap(),
        1.,
        0.,
        0.,
    );
    close(
        "log-rate slope",
        a.ln(),
        50_000. / 8.31446261815324 * (1. / 298.15 - 1. / 308.15),
        1e-12,
        0.,
    );
}

#[test]
fn invalid_input_and_numerical_limits_do_not_create_nonfinite_values() {
    assert!(reaction_enthalpy_j_mol(&[]).is_none());
    assert!(reaction_enthalpy_j_mol(&[(f64::NAN, 0.)]).is_none());
    assert!(reaction_enthalpy_j_mol(&[(2., f64::MAX)]).is_none());
    assert!(heat_capacity_j_k(&[(0., 100.)]).is_none());
    assert!(heat_capacity_j_k(&[(-1., 100.)]).is_none());
    assert!(heat_capacity_j_k(&[(1., f64::NAN)]).is_none());
    assert!(reaction_heat_j(f64::MAX, 2.).is_none());
    assert!(temperature_after_heat_k(298., -1e9, 1.).is_none());
    assert!(temperature_after_heat_k(0., 1., 1.).is_none());
    assert!(adiabatic_temperature_after_reaction_k(298., 0., 1., 0., 1.).is_none());
    assert!(arrhenius_ratio(50_000., 0., 300.).is_none());
    assert!(arrhenius_ratio(f64::MAX, 298., 400.).is_none());
    assert!(arrhenius_ratio(50_000., 298., 1.).is_none());
}
