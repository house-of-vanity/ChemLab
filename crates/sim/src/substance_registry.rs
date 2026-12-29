//! Versioned, static educational evidence registry. Loading and indexing happen
//! once. Coverage declarations do not execute reactions or imply inertness.
//! No runtime network access; the inventory's legacy names remain save keys.
use crate::sandbox::Phase;
use nanoserde::DeJson;
use std::collections::{BTreeMap, BTreeSet};
use std::sync::OnceLock;

pub const REGISTRY_JSON: &str = include_str!("../data/substance_properties.json");

#[derive(Clone, Debug, DeJson)]
pub struct Property {
    pub value: f64,
    pub unit: String,
    pub temperature_k: Option<f64>,
    pub pressure_pa: Option<f64>,
    pub temperature_min_k: Option<f64>,
    pub temperature_max_k: Option<f64>,
    pub pressure_min_pa: Option<f64>,
    pub pressure_max_pa: Option<f64>,
    pub source: String,
    pub evidence: String,
    /// Measurement, derived model value, representative reference, or
    /// illustrative estimate. Legacy records without this field remain valid.
    pub provenance: Option<String>,
    /// Reported uncertainty in the same unit as value, not a model error.
    pub uncertainty: Option<f64>,
    pub uncertainty_kind: Option<String>,
    pub notes: Option<String>,
}

/// Structural descriptors are not reaction rates, compatibility or acid strengths.
/// Atom indices refer to the exact canonical SMILES preserved in the record.
#[derive(Clone, Debug, DeJson)]
pub struct Site {
    pub atom_index: u32,
    pub element: String,
    pub formal_charge: i32,
    pub lone_pairs: Option<u32>,
    pub availability: String,
    pub roles: Vec<String>,
}
#[derive(Clone, Debug, DeJson)]
pub struct FunctionalGroup {
    pub id: String,
    pub count: u32,
    pub anchors: Vec<Vec<u32>>,
}
#[derive(Clone, Debug, DeJson)]
pub struct MolecularClassification {
    pub status: String,
    pub source: String,
    pub smiles: Option<String>,
    pub formal_charge: Option<i32>,
    pub atom_count: u32,
    pub family: String,
    pub groups: Vec<FunctionalGroup>,
    pub sites: Vec<Site>,
    pub material_roles: Vec<String>,
    pub note: String,
    pub rules_source: String,
}
impl MolecularClassification {
    pub fn group_count(&self, id: &str) -> u32 {
        self.groups.iter().find(|g| g.id==id).map_or(0, |g| g.count)
    }
    pub fn sites_with_role<'a>(&'a self, role: &'a str) -> impl Iterator<Item=&'a Site> {
        self.sites.iter().filter(move |s| s.roles.iter().any(|r| r==role))
    }
    fn valid(&self) -> bool {
        if self.source.trim().is_empty() || self.rules_source.trim().is_empty() || self.note.trim().is_empty()
            || !self.material_roles.iter().all(|r| valid_id(r)) { return false; }
        if self.status=="material-family" {
            return self.atom_count==0 && self.smiles.is_none() && self.formal_charge.is_none() && self.groups.is_empty() && self.sites.is_empty();
        }
        if !matches!(self.status.as_str(),"verified-structure"|"verified-name"|"representation-reviewed")
            || self.atom_count==0 || self.atom_count>10000 || self.formal_charge.is_none()
            || self.smiles.as_ref().is_none_or(|x| x.is_empty()) { return false; }
        let mut group_ids=BTreeSet::new();
        let mut atom_ids=BTreeSet::new();
        self.groups.iter().all(|g| valid_id(&g.id) && group_ids.insert(&g.id)
            && g.count as usize==g.anchors.len() && g.count>0 && g.anchors.iter().all(|a| !a.is_empty() && a.iter().all(|i| *i<self.atom_count)))
        && self.sites.iter().all(|s| s.atom_index<self.atom_count && atom_ids.insert(s.atom_index)
            && !s.element.is_empty() && s.lone_pairs.is_none_or(|n| n<=4)
            && matches!(s.availability.as_str(),"not-applicable"|"no-available-pair"|"context-dependent"|"resonance-modulated"|"delocalized-suppressed"|"covalently-bound"|"elemental-electronic-state")
            && s.roles.iter().all(|r|valid_id(r))
            && (!s.roles.iter().any(|r|r=="electron-pair-donor") || s.lone_pairs.is_some_and(|n|n>0)))
    }
}

/// Literature measurement only. A solvent-scale value is not a bimolecular rate.
#[derive(Clone, Debug, DeJson)]
pub struct MayrReference {
    pub scale: String,
    pub site: String,
    pub solvent: String,
    pub temperature_k: f64,
    pub n: Option<f64>,
    pub s_n: Option<f64>,
    pub e: Option<f64>,
    pub source: String,
}
impl MayrReference {
    fn valid(&self) -> bool {
        !self.site.is_empty() && !self.solvent.is_empty() && positive(self.temperature_k)
          && !self.source.is_empty() && match self.scale.as_str() {
            "solvent-first-order" | "solute-second-order" => self.n.is_some_and(f64::is_finite)
              && self.s_n.is_some_and(positive) && self.e.is_none(),
            "electrophile" => self.e.is_some_and(f64::is_finite) && self.n.is_none() && self.s_n.is_none(),
            _ => false,
          }
    }
}
#[derive(Clone, Debug, DeJson)]
pub struct Substance {
    pub id: String,
    pub name: String,
    pub formula: Option<String>,
    pub molar_mass_g_mol: Option<f64>,
    pub phase: String,
    pub source: String,
    pub model_volume: Option<bool>,
    /// Presentation-only profile; never a kinetic or thermodynamic parameter.
    pub visual_profile: Option<String>,
    /// Artistic presentation intensity, not a reaction rate.
    pub visual_style: Option<String>,
    pub classification: Option<MolecularClassification>,
    pub mayr: Option<Vec<MayrReference>>,
    pub properties: BTreeMap<String, Property>,
}

#[derive(Clone, Debug, DeJson)]
pub struct FormalTerm { pub substance: String, pub phase: String, pub coefficient: f64 }

#[derive(Clone, Debug, DeJson)]
pub struct Interaction {
    pub id: String,
    pub participants: Vec<String>,
    pub kind: String,
    pub status: String,
    pub source: String,
    pub notes: Option<String>,
    /// Origin of the evidence/model, independent of runtime coverage status.
    pub provenance: Option<String>,
    pub derivation_method: Option<String>,
    pub derivation_domain: Option<String>,
    /// A qualitative limitation or a stated error metric, not a rate.
    pub derivation_uncertainty: Option<String>,
    pub references: Option<Vec<String>>,
    pub illustrative_rate: Option<f64>,
    pub model_kind: Option<String>,
    pub interfacial_tension_n_m: Option<f64>,
    /// Optional stabilized dispersion parameter, only for evidenced liquid pairs.
    pub emulsion_stability: Option<f64>,
    pub formal_reactants: Option<Vec<FormalTerm>>,
    pub formal_products: Option<Vec<FormalTerm>>,
    /// Qualitative educational caption, never an inventory or kinetic model.
    pub visual_result: Option<String>,
    pub phases: Option<BTreeMap<String, String>>,
    pub temperature_min_k: Option<f64>,
    pub temperature_max_k: Option<f64>,
    pub pressure_min_pa: Option<f64>,
    pub pressure_max_pa: Option<f64>,
}

#[derive(DeJson)]
struct RegistryFile {
    schema_version: u32,
    substances: Vec<Substance>,
    interactions: Vec<Interaction>,
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum DomainStatus {
    /// All explicitly declared bounds checked; this is not evidence that
    /// unknown factors (other species, concentrations) are accounted for.
    WithinDeclaredBounds,
    Unspecified,
    OutsideDeclaredBounds,
}
#[derive(Clone, Copy, Debug)]
pub struct Candidate<'a> {
    pub interaction: &'a Interaction,
    pub domain: DomainStatus,
}
#[derive(Debug)]
pub struct SubstanceRegistry {
    pub schema_version: u32,
    substances: Vec<Substance>,
    interactions: Vec<Interaction>,
    names: BTreeMap<String, usize>,
    ids: BTreeMap<String, usize>,
    by_participant: BTreeMap<usize, Vec<usize>>,
}

fn valid_id(id: &str) -> bool {
    !id.is_empty() && id.len() <= 100 && id.as_bytes()[0].is_ascii_alphanumeric()
        && id.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
}
fn valid_phase(s: &str) -> bool {
    matches!(s, "solid" | "liquid" | "gas" | "unknown")
}
fn phase_name(p: Phase) -> &'static str {
    match p { Phase::Liquid => "liquid", Phase::Solid => "solid", Phase::Gas => "gas" }
}
fn positive(v: f64) -> bool { v.is_finite() && v > 0. }
fn optional_positive(v: Option<f64>) -> bool { v.is_none_or(positive) }
fn valid_bounds(lo: Option<f64>, hi: Option<f64>) -> bool {
    optional_positive(lo) && optional_positive(hi) &&
        !matches!((lo, hi), (Some(a), Some(b)) if a > b)
}
fn in_bounds(t: f64, lo: Option<f64>, hi: Option<f64>) -> bool {
    lo.is_none_or(|x| t >= x) && hi.is_none_or(|x| t <= x)
}
fn units_ok(key: &str, unit: &str) -> bool {
    match key {
        "density_kg_m3" => matches!(unit, "kg/m3" | "kg/m^3"),
        "heat_capacity_j_kg_k" => matches!(unit, "J/(kg K)" | "J/(kg*K)" | "J/kg/K"),
        "vapor_pressure_pa" => unit == "Pa",
        "water_solubility_g_l" => matches!(unit, "g/L" | "g/l"),
        "melting_point_k" | "boiling_point_k" => unit == "K",
        "henry_mol_kg_bar" => matches!(unit, "mol/(kg bar)" | "mol/(kg*bar)" | "mol/kg/bar"),
        "diffusivity_m2_s" => matches!(unit, "m2/s" | "m^2/s"),
        "dynamic_viscosity_pa_s" => unit == "Pa s",
        "thermal_conductivity_w_m_k" => unit == "W/(m K)",
        "surface_tension_n_m" => unit == "N/m",
        "enthalpy_vaporization_j_mol" => unit == "J/mol",
        "refractive_index" | "film_stability" | "fluorescence_pka" | "fluorescence_pka_upper" | "fluorescence_yield" | "fluorescence_dim_relative_yield" => unit == "1",
        "fluorescence_excitation_nm" | "fluorescence_emission_nm" | "fluorescence_excitation_width_nm" => unit == "nm",
        _ => false,
    }
}
impl Property {
    fn valid(&self, key: &str) -> bool {
        self.value.is_finite() && (self.value > 0. || (matches!(key, "water_solubility_g_l" | "film_stability") && self.value == 0.))
            && units_ok(key, &self.unit) && !self.source.trim().is_empty()
            && (!matches!(key, "fluorescence_yield" | "fluorescence_dim_relative_yield" | "film_stability") || self.value <= 1.)
            && matches!(self.evidence.as_str(), "validated" | "approximate")
            && self.provenance.as_deref().is_none_or(|p| matches!(p, "measured" | "derived" | "reference" | "illustrative_estimate"))
            && self.uncertainty.is_none_or(|x| x.is_finite() && x >= 0.)
            && (self.uncertainty.is_some() == self.uncertainty_kind.is_some())
            && self.uncertainty_kind.as_deref().is_none_or(|k| !k.is_empty())
            && optional_positive(self.temperature_k) && optional_positive(self.pressure_pa)
            && valid_bounds(self.temperature_min_k, self.temperature_max_k)
            && valid_bounds(self.pressure_min_pa, self.pressure_max_pa)
            && self.temperature_k.is_none_or(|x| in_bounds(x, self.temperature_min_k, self.temperature_max_k))
            && self.pressure_pa.is_none_or(|x| in_bounds(x, self.pressure_min_pa, self.pressure_max_pa))
    }
    /// A reference value alone does not establish a temperature/pressure range.
    /// Exact-reference comparisons allow tiny floating-point roundoff.
    pub fn applies_at(&self, temperature_k: f64, pressure_pa: f64) -> bool {
        if !positive(temperature_k) || !positive(pressure_pa) { return false; }
        let t_ok = if self.temperature_min_k.is_some() && self.temperature_max_k.is_some() {
            in_bounds(temperature_k, self.temperature_min_k, self.temperature_max_k)
        } else {
            self.temperature_k.is_some_and(|t| (temperature_k-t).abs() <= 1e-6*t)
                && in_bounds(temperature_k, self.temperature_min_k, self.temperature_max_k)
        };
        let p_ok = if self.pressure_min_pa.is_some() && self.pressure_max_pa.is_some() {
            in_bounds(pressure_pa, self.pressure_min_pa, self.pressure_max_pa)
        } else if let Some(p) = self.pressure_pa {
            (pressure_pa-p).abs() <= 1e-6*p && in_bounds(pressure_pa, self.pressure_min_pa, self.pressure_max_pa)
        } else {
            // Pressure applicability was not stated; only metadata, not extrapolation.
            false
        };
        t_ok && p_ok
    }
}
impl Substance {
    /// Explicit opt-in room-temperature pure condensed-phase reference volume,
    /// not a partial molar volume or a solution equation of state. Legacy
    /// solvents still use the established reduced volume model for compatibility.
    pub fn reference_molar_volume_ml_mmol(&self, phase: Phase) -> Option<f64> {
        if self.model_volume != Some(true) || phase == Phase::Gas || self.phase != phase_name(phase) {
            return None;
        }
        let density = self.properties.get("density_kg_m3")?;
        if !density.temperature_k.is_some_and(|t| (273.15..=323.15).contains(&t))
            || density.pressure_pa.is_some_and(|p| !(50_000. ..=200_000.).contains(&p)) {
            return None;
        }
        let result = self.molar_mass_g_mol? / density.value;
        positive(result).then_some(result)
    }
}
impl Interaction {
    pub fn domain_at(&self, temperature_k: f64, pressure_pa: f64) -> DomainStatus {
        if !positive(temperature_k) || !positive(pressure_pa)
            || !in_bounds(temperature_k, self.temperature_min_k, self.temperature_max_k)
            || !in_bounds(pressure_pa, self.pressure_min_pa, self.pressure_max_pa) {
            DomainStatus::OutsideDeclaredBounds
        } else if self.temperature_min_k.is_some() && self.temperature_max_k.is_some()
            && self.pressure_min_pa.is_some() && self.pressure_max_pa.is_some() {
            DomainStatus::WithinDeclaredBounds
        } else {
            DomainStatus::Unspecified
        }
    }
}

impl SubstanceRegistry {
    pub fn from_json(json: &str) -> Result<Self, String> {
        if json.len() > 5_000_000 { return Err("registry too large".into()); }
        let parsed = RegistryFile::deserialize_json(json).map_err(|e| format!("invalid registry JSON: {e:?}"))?;
        if parsed.schema_version != 1 { return Err("unsupported registry schema".into()); }
        if parsed.substances.len() > 50_000 || parsed.interactions.len() > 100_000 {
            return Err("registry entry count outside bounds".into());
        }
        let mut names = BTreeMap::new();
        let mut ids = BTreeMap::new();
        for (i, s) in parsed.substances.iter().enumerate() {
            if !valid_id(&s.id) || s.name.trim() != s.name || s.name.is_empty() || s.name.len() > 100
                || !valid_phase(&s.phase) || !optional_positive(s.molar_mass_g_mol)
                || ((s.formula.as_ref().is_some_and(|f| !f.trim().is_empty()) || s.molar_mass_g_mol.is_some() || s.phase != "unknown")
                    && s.source.trim().is_empty()) {
                return Err(format!("invalid substance: {}", s.id));
            }
            if ids.insert(s.id.clone(), i).is_some() || names.insert(s.name.clone(), i).is_some() {
                return Err(format!("duplicate substance id/name: {}", s.id));
            }
            if s.visual_profile.as_deref().is_some_and(|p| p != "surface-skater" || s.phase != "solid" || s.model_volume != Some(false)) { return Err(format!("invalid visual profile: {}",s.id)); }
            if s.visual_style.as_deref().is_some_and(|v| !matches!(v,"subdued"|"lively") || s.visual_profile.is_none()) { return Err(format!("invalid visual style: {}",s.id)); }
            if s.classification.as_ref().is_some_and(|c|!c.valid()){return Err(format!("invalid structural classification: {}",s.id));}
            if s.mayr.as_ref().is_some_and(|r| r.is_empty() || r.iter().any(|m| !m.valid())) { return Err(format!("invalid Mayr reference: {}",s.id)); }
            for (key, p) in &s.properties {
                if !p.valid(key) { return Err(format!("invalid property {} for {}", key, s.id)); }
            }
            if s.model_volume == Some(true) && ![Phase::Liquid, Phase::Solid]
                    .iter().any(|&p| s.reference_molar_volume_ml_mmol(p).is_some()) {
                return Err(format!("opt-in reference molar volume lacks applicable data: {}", s.id));
            }
        }
        let mut interaction_ids = BTreeSet::new();
        let mut by_participant: BTreeMap<usize, Vec<usize>> = BTreeMap::new();
        for (i, link) in parsed.interactions.iter().enumerate() {
            // Legacy externally loaded records may omit the entire block; partial
            // or contradictory provenance is invalid, and builtin data are audited.
            let has_provenance = link.provenance.is_some() || link.derivation_method.is_some()
                || link.derivation_domain.is_some() || link.derivation_uncertainty.is_some()
                || link.references.is_some();
            if has_provenance && (
                !link.provenance.as_deref().is_some_and(|p| matches!(p,"measured"|"derived"|"reference"|"illustrative_estimate"))
                || (link.provenance.as_deref()==Some("illustrative_estimate") && link.status=="validated")
                || !link.derivation_method.as_deref().is_some_and(|v| !v.trim().is_empty())
                || !link.derivation_domain.as_deref().is_some_and(|v| !v.trim().is_empty())
                || !link.derivation_uncertainty.as_deref().is_some_and(|v| !v.trim().is_empty())
                || !link.references.as_ref().is_some_and(|r| !r.is_empty() && r.iter().all(|v| !v.trim().is_empty()))
            ) { return Err(format!("invalid interaction evidence provenance: {}",link.id)); }
            if link.model_kind.as_deref()==Some("aqueous-speciation") && (link.kind!="equilibrium" || link.status!="approximate") {
                return Err(format!("invalid dissolved-family speciation record: {}",link.id));
            }
            if !valid_id(&link.id) || !interaction_ids.insert(link.id.clone())
                || link.participants.is_empty() || link.participants.len() > 16
                || !matches!(link.kind.as_str(), "miscibility" | "solubility" | "inert_gas" | "equilibrium" | "reaction" | "other")
                || !matches!(link.status.as_str(), "validated" | "approximate" | "not_modeled" | "unknown")
                || (link.status != "unknown" && link.source.trim().is_empty())
                || link.interfacial_tension_n_m.is_some_and(|x| !positive(x)||x>1.||link.model_kind.as_deref()!=Some("liquid-dispersion"))
                || link.emulsion_stability.is_some_and(|x| !x.is_finite()||!(0. ..=1.).contains(&x)||link.model_kind.as_deref()!=Some("liquid-dispersion"))
                || link.illustrative_rate.is_some_and(|x|!positive(x)||x>10.||link.status!="not_modeled")
                || !valid_bounds(link.temperature_min_k, link.temperature_max_k)
                || !valid_bounds(link.pressure_min_pa, link.pressure_max_pa) {
                return Err(format!("invalid or duplicate interaction: {}", link.id));
            }
            let mut seen = BTreeSet::new();
            for id in &link.participants {
                let Some(&j) = ids.get(id) else { return Err(format!("unknown participant {id}")); };
                if !seen.insert(j) { return Err(format!("duplicate participant {id}")); }
                by_participant.entry(j).or_default().push(i);
            }
            if link.model_kind.as_deref()==Some("formal-stoichiometry") {
                let (Some(reactants),Some(products))=(&link.formal_reactants,&link.formal_products) else {return Err(format!("missing formal terms: {}",link.id));};
                if link.kind!="reaction" || link.status!="approximate" || reactants.is_empty() || products.is_empty() || reactants.len()>8 || products.len()>8
                    || reactants.iter().chain(products).any(|t|!ids.contains_key(&t.substance)||!matches!(t.phase.as_str(),"solid"|"liquid"|"gas")||!positive(t.coefficient)||t.coefficient.fract()!=0.||t.coefficient>32.)
                    || reactants.iter().any(|t|!link.participants.contains(&t.substance)) {
                    return Err(format!("invalid formal ledger: {}",link.id));
                }
            } else if link.formal_reactants.is_some()||link.formal_products.is_some() {return Err(format!("formal terms without model: {}",link.id));}
            if let Some(phases) = &link.phases {
                if phases.iter().any(|(id, p)| !link.participants.contains(id) || !valid_phase(p) || p == "unknown") {
                    return Err(format!("invalid interaction phase: {}", link.id));
                }
            }
        }
        Ok(Self {
            schema_version: parsed.schema_version,
            substances: parsed.substances,
            interactions: parsed.interactions,
            names, ids, by_participant,
        })
    }

    pub fn substances(&self) -> &[Substance] { &self.substances }
    pub fn interactions(&self) -> &[Interaction] { &self.interactions }
    pub fn by_name(&self, name: &str) -> Option<&Substance> {
        self.names.get(name).map(|&i| &self.substances[i])
    }
    pub fn by_id(&self, id: &str) -> Option<&Substance> {
        self.ids.get(id).map(|&i| &self.substances[i])
    }
    pub fn property(&self, name: &str, key: &str) -> Option<&Property> {
        self.by_name(name)?.properties.get(key)
    }
    /// O(present + incident links), aside from ordered-set lookups and bounded
    /// participant counts. Only links whose *all* species are present are
    /// returned. Missing links mean unknown coverage, never proof of inertness.
    pub fn candidates<'a>(&'a self, names: &[&str]) -> Vec<&'a Interaction> {
        let present: BTreeSet<_> = names.iter().filter_map(|name| self.names.get(*name).copied()).collect();
        let incident: BTreeSet<_> = present.iter().filter_map(|i| self.by_participant.get(i))
            .flat_map(|indices| indices.iter().copied()).collect();
        incident.into_iter().map(|i| &self.interactions[i]).filter(|link| {
            link.participants.iter().all(|id| self.ids.get(id).is_some_and(|i| present.contains(i)))
        }).collect()
    }
    /// Coverage query for present species/phase and declared conditions. Unknown
    /// domains remain visible. Explicitly incompatible phase/domain entries are
    /// omitted; callers can still use candidates() to show coverage gaps.
    pub fn applicable_candidates<'a>(&'a self, present: &[(&str, Phase)], temperature_k: f64, pressure_pa: f64) -> Vec<Candidate<'a>> {
        let names: Vec<_> = present.iter().map(|(name, _)| *name).collect();
        self.candidates(&names).into_iter().filter_map(|link| {
            if let Some(required) = &link.phases {
                if !required.iter().all(|(id, p)| self.by_id(id).is_some_and(|s| {
                    present.iter().any(|(name, phase)| *name == s.name && phase_name(*phase) == p)
                })) { return None; }
            }
            let domain = link.domain_at(temperature_k, pressure_pa);
            (domain != DomainStatus::OutsideDeclaredBounds).then_some(Candidate { interaction: link, domain })
        }).collect()
    }
    pub fn reference_molar_volume(&self, name: &str, phase: Phase) -> Option<f64> {
        self.by_name(name)?.reference_molar_volume_ml_mmol(phase)
    }
}
/// Parse once; invalid bundled data is never applied to a simulation. The
/// detailed parser error remains available to tests via from_json().
pub fn registry() -> Result<&'static SubstanceRegistry, &'static str> {
    static REGISTRY: OnceLock<Result<SubstanceRegistry, String>> = OnceLock::new();
    REGISTRY.get_or_init(|| {let r=SubstanceRegistry::from_json(REGISTRY_JSON)?;if r.substances.iter().any(|s|s.classification.is_none()){return Err("missing bundled structural classification".into());}Ok(r)}).as_ref().map_err(|_| "invalid bundled substance registry")
}

#[cfg(test)]
mod tests {
    use super::*;
    const SAMPLE: &str = r#"{"schema_version":1,
    "substances":[
      {"id":"water","name":"Water","formula":"H2O","molar_mass_g_mol":18.01528,"phase":"liquid","source":"existing reference","properties":{}},
      {"id":"sample","name":"Reference solid","formula":null,"molar_mass_g_mol":100,"phase":"solid","source":"synthetic unit test only","model_volume":true,"properties":{"density_kg_m3":{"value":1000,"unit":"kg/m3","temperature_k":298.15,"pressure_pa":101325,"source":"synthetic unit test only","evidence":"approximate"}}},
      {"id":"tracer","name":"Tracer","formula":null,"molar_mass_g_mol":null,"phase":"unknown","source":"","properties":{}}
    ],
    "interactions":[
      {"id":"test-contact","participants":["water","sample"],"kind":"solubility","status":"not_modeled","source":"synthetic unit test only","phases":{"sample":"solid"},"temperature_min_k":290,"temperature_max_k":310,"pressure_min_pa":90000,"pressure_max_pa":110000},
      {"id":"test-other","participants":["water","tracer"],"kind":"other","status":"unknown","source":""}
    ]}"#;

    #[test] fn bundled_registry_parses() { let r = SubstanceRegistry::from_json(REGISTRY_JSON).unwrap(); assert_eq!(r.substances.len(), 83); assert!(registry().is_ok()); }
    #[test] fn liquid_film_reference_coverage() {
        let r=registry().unwrap();
        for name in ["Acetone","Ethyl acetoacetate","Benzaldehyde","Water","Acetic acid","Ethanol","Ethyl acetate","Glycerol","Benzene","Toluene","Bromobenzene","Bromoethane","Allyl bromide","THF","Diethyl ether","Silicone oil","Propylene glycol","Triacetin"] {
            for k in ["density_kg_m3","dynamic_viscosity_pa_s","surface_tension_n_m","refractive_index"] {
                let p=r.property(name,k).unwrap_or_else(||panic!("{name}: {k}"));
                assert!(p.valid(k) && p.provenance.is_some(),"{name}: {k}");
            }
            assert!(r.property(name,"film_stability").is_none(),"Unknown foam stability must not be invented");
        }
        let oil=r.property("Silicone oil","dynamic_viscosity_pa_s").unwrap();
        assert!((oil.value-0.019).abs()<1e-9);
        assert_eq!(oil.provenance.as_deref(),Some("derived"));
        assert!(!oil.applies_at(350.,101325.)); // no extrapolation into solver
        let acetone=r.property("Acetone","surface_tension_n_m").unwrap();
        assert_eq!(acetone.provenance.as_deref(),Some("measured"));
        assert!(acetone.uncertainty.is_some());
        assert!(r.property("Sulfuric acid","dynamic_viscosity_pa_s").is_some());
        assert!(r.property("Sulfuric acid","surface_tension_n_m").is_none());
        assert!(crate::sandbox::liquid_volume("Sulfuric acid").is_none());
    }
    #[test] fn potassium_formal_model_only() {
        let r=registry().unwrap();let k=r.by_name("Potassium").unwrap();assert_eq!(k.formula.as_deref(),Some("K"));
        assert_eq!(k.model_volume,Some(false));assert!(r.property("Potassium","density_kg_m3").unwrap().value<1000.);
        let mut world=crate::sandbox::Sandbox::default();let id=world.add_vessel(crate::sandbox::VesselKind::Beaker).unwrap();
        assert_eq!(world.add(id,"Potassium",Phase::Solid,1.),0.);
        assert!(r.interactions().iter().any(|i|i.id=="potassium-water"&&i.model_kind.as_deref()==Some("formal-stoichiometry")));
        let na=r.by_name("Sodium metal").unwrap();assert_eq!(na.formula.as_deref(),Some("Na"));assert_eq!(na.visual_profile,k.visual_profile);assert_eq!(na.visual_style.as_deref(),Some("subdued"));assert_eq!(r.by_name("Sodium").unwrap().formula.as_deref(),Some("Na+"));
        assert_eq!(world.add(id,"Sodium metal",Phase::Solid,1.),0.);
    }
    #[test] fn classified_groups_and_sites_have_separate_roles() {
        let r=registry().unwrap();
        assert!(r.substances().iter().all(|s|s.classification.is_some()));
        let water=r.by_name("Water").unwrap().classification.as_ref().unwrap();
        assert_eq!(water.sites_with_role("electron-pair-donor").next().unwrap().lone_pairs,Some(2));
        let a=r.by_name("Acetone").unwrap().classification.as_ref().unwrap();
        assert_eq!(a.group_count("ketone"),1);
        assert_eq!(a.sites_with_role("alpha-h-site").count(),2);
        assert_eq!(a.sites_with_role("electrophile-candidate").next().unwrap().element,"C");
        assert_eq!(a.sites_with_role("proton-acceptor-candidate").next().unwrap().element,"O");
        let edta=r.by_name("EDTA").unwrap().classification.as_ref().unwrap();
        assert_eq!(edta.group_count("carboxylic-acid"),4);
        assert_eq!(edta.group_count("tertiary-amine"),2);
        let ammonium=r.by_name("Ammonium").unwrap().classification.as_ref().unwrap();
        assert_eq!(ammonium.sites_with_role("electron-pair-donor").count(),0);
        let p=r.by_name("Silicone oil").unwrap().classification.as_ref().unwrap();
        assert_eq!(p.status,"material-family");assert!(p.smiles.is_none());
    }
    #[test] fn explicit_interaction_archive_provenance() {
        let r=registry().unwrap();
        assert!(r.interactions().iter().all(|i| i.provenance.is_some()
            && i.derivation_method.is_some() && i.derivation_domain.is_some()
            && i.derivation_uncertainty.is_some() && i.references.as_ref().is_some_and(|v| !v.is_empty())));
        let glycine = r.applicable_candidates(&[("Glycine",Phase::Liquid),("Water",Phase::Liquid)],298.15,101325.);
        assert!(glycine.iter().any(|c| c.interaction.id=="glycine-water-aqueous-speciation"
            && c.interaction.model_kind.as_deref()==Some("aqueous-speciation")));
        let pure_solid = r.applicable_candidates(&[("Glycine",Phase::Solid),("Water",Phase::Liquid)],298.15,101325.);
        assert!(!pure_solid.iter().any(|c| c.interaction.id=="glycine-water-aqueous-speciation"));
        assert!(r.interactions().iter().any(|i| i.id=="glycerol-propylene-glycol-volumetry-evidence"
            && i.status=="not_modeled" && i.model_kind.is_none()));
        let partial=SAMPLE.replacen(r#""kind":"solubility""#,r#""provenance":"derived","kind":"solubility""#,1);
        assert_ne!(partial,SAMPLE);
        assert!(SubstanceRegistry::from_json(&partial).is_err());
    }
    #[test] fn typed_properties_and_phase_volume() {
        let r = SubstanceRegistry::from_json(SAMPLE).unwrap();
        assert_eq!(r.by_name("Reference solid").unwrap().id, "sample");
        assert!(r.by_name("missing").is_none());
        assert_eq!(r.reference_molar_volume("Reference solid", Phase::Solid), Some(0.1));
        assert_eq!(r.reference_molar_volume("Reference solid", Phase::Liquid), None);
        let d = r.property("Reference solid", "density_kg_m3").unwrap();
        assert!(d.applies_at(298.15,101325.));
        assert!(!d.applies_at(305.,101325.));
        assert!(r.property("Water","density_kg_m3").is_none());
    }
    #[test] fn sparse_candidates_require_all_species_and_domains() {
        let r = SubstanceRegistry::from_json(SAMPLE).unwrap();
        assert!(r.candidates(&["Water"]).is_empty());
        assert_eq!(r.candidates(&["Water","Reference solid","not registered","Water"]).len(),1);
        assert!(r.applicable_candidates(&[("Water",Phase::Liquid),("Reference solid",Phase::Liquid)],298.15,101325.).is_empty());
        assert!(r.applicable_candidates(&[("Water",Phase::Liquid),("Reference solid",Phase::Solid)],350.,101325.).is_empty());
        let a = r.applicable_candidates(&[("Water",Phase::Liquid),("Reference solid",Phase::Solid),("Tracer",Phase::Liquid)],298.15,101325.);
        assert_eq!(a.len(),2);
        assert_eq!(a[0].domain,DomainStatus::WithinDeclaredBounds);
        assert_eq!(a[0].interaction.status,"not_modeled");
        assert_eq!(a[1].domain,DomainStatus::Unspecified);
    }
    #[test] fn invalid_schema_duplicate_ids_and_units_rejected() {
        for bad in [
            SAMPLE.replace("\"schema_version\":1","\"schema_version\":2"),
            SAMPLE.replace("\"id\":\"sample\"","\"id\":\"water\""),
            SAMPLE.replace("\"name\":\"Reference solid\"","\"name\":\"Water\""),
            SAMPLE.replace("\"unit\":\"kg/m3\"","\"unit\":\"g/mL\""),
            SAMPLE.replace("\"value\":1000","\"value\":-1"),
            SAMPLE.replace("\"participants\":[\"water\",\"sample\"]","\"participants\":[\"water\",\"missing\"]"),
            SAMPLE.replace("\"participants\":[\"water\",\"sample\"]","\"participants\":[\"water\",\"water\"]"),
            SAMPLE.replace("\"temperature_max_k\":310","\"temperature_max_k\":270"),
        ] { assert!(SubstanceRegistry::from_json(&bad).is_err()); }
    }
}
