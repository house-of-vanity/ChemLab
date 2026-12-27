//! Educational virtual dilute aqueous sulfate solution. Ideal activities only.
//! No concentrated-acid preparation, reaction recipes, or pressure model.
use crate::thermal::{temperature_c, total_enthalpy_j};
// Aqueous scenes can refine their grid independently of GPU distillation.
pub const NX: usize = 48;
pub const NY: usize = 40;
pub const NZ: usize = 48;
pub const N: usize = NX * NY * NZ;
pub const fn ix(x: usize, y: usize, z: usize) -> usize { x + NX * (y + NY * z) }
const REFINEMENT: f64 = 2.;
const LIQUID_FALL_TIME: f64 = 0.02258; // sqrt(2 * cell edge / g)


pub const STOCK_CONCENTRATION_MOL_L: f64 = 0.02;
pub const MAX_SODIUM_MOL_L: f64 = 0.02;
pub const NAOH_DISSOLUTION_ENTHALPY_J_MOL: f64 = -44_510.;
const MAX_PELLET_MICROMOL: f64 = 100.;
/// Local numerical limit, not saturation: concentrated activities are not modeled.
pub const MAX_LOCAL_SODIUM_MOL_L: f64 = 3.0;
/// Reference dilute binary NaOH diffusivity, rounded to 2e-9 m^2/s at 25  degrees C
/// (Noulty & Leaist, J Solution Chem 1984, DOI 10.1007/BF00647692).
pub const NAOH_DIFFUSIVITY_M2_S: f64 = 2e-9;
/// ICSC 0360: 109 g per 100 mL water at 20  degrees C, density 2.1 g/cm^3.
const NAOH_SOLUBILITY_MOL_KG: f64 = 27.25;
const NAOH_MOLAR_VOLUME_M3: f64 = 0.040 / 2100.;
/// Reduced spherical diffusion-limited dissolution model; not measured pellet kinetics.
pub fn solid_dissolution_rate(remaining: f64, concentration: f64, temp: f64, stir: f64, y: f64) -> f64 {
    let radius = (3. * remaining * NAOH_MOLAR_VOLUME_M3 / (4. * std::f64::consts::PI)).cbrt();
    let mobility = water_mobility_factor(temp);
    let d = NAOH_DIFFUSIVITY_M2_S * mobility;
    let viscosity = 0.00089 * (temp + 273.15) / (REF_K * mobility);
    let velocity = 0.08 * stir / (1. + (y / (5. * REFINEMENT)).powi(2));
    let re = 1000. * velocity * 2. * radius / viscosity;
    let sc = viscosity / (1000. * d);
    let enhancement = 1. + 0.3 * re.sqrt() * sc.cbrt();
    4. * std::f64::consts::PI * radius * d * 1000. * (NAOH_SOLUBILITY_MOL_KG - concentration).max(0.) * enhancement
}

pub const REFERENCE_TEMP_C: f64 = 25.;
pub const KA2_REFERENCE: f64 = 0.012;
pub const KW_REFERENCE: f64 = 1e-14;
/// Association H+ + SO4^2- -> HSO4- has +21.81 kJ/mol; dissociation is opposite.
/// IUPAC technical report, DOI 10.1515/pac-2024-0304.
pub const SECOND_DISSOCIATION_ENTHALPY_J_MOL: f64 = -21810.;
const WATER_IONIZATION_ENTHALPY_J_MOL: f64 = 55_800.; // approximate local van't Hoff slope
const GAS_CONSTANT: f64 = 8.314462618;
const CP: f64 = 4180.;
const REF_K: f64 = 298.15;
pub const CELL_EDGE_M: f64 = 0.005 / REFINEMENT;
pub const CELL_WATER_KG: f64 = 1000. * CELL_EDGE_M * CELL_EDGE_M * CELL_EDGE_M;
pub const MOLECULAR_DIFFUSIVITY_M2_S: f64 = 1e-9;
const MAX_STIR_EFFECTIVE_DIFFUSIVITY: f64 = 2e-4; // explicitly heuristic
// Reduced dilute density contrast, per mol/kg and per kelvin.
const BUOYANCY_NA: f64=0.044;
const BUOYANCY_SULFATE: f64=0.060;
const BUOYANCY_THERMAL: f64=0.00025;
const WET_EPS: f64 = 1e-14;
const MAX_DT: f64 = 0.0125;
pub const BEAKER_RADIUS_CELLS: f64 = 10. * REFINEMENT;
pub const INITIAL_WATER_ML: f64 = 200.;

/// Reduced momentum memory for driven liquid transport. Two independent flow
/// modes represent tangential circulation and the slower vertical return.
#[derive(Clone, Copy, Debug, Default)]
pub struct LiquidMotion {
    pub swirl: f64,
    pub turnover: f64,
}
impl LiquidMotion {
    /// Exact interval-average mode amplitude for constant drive. Time
    /// constants are illustrative, scaled by inverse water viscosity.
    pub fn advance(&mut self, dt:f64, drive:f64, temp_c:f64)->[f64;2] {
        if !dt.is_finite() || dt<=0. || !drive.is_finite() || !temp_c.is_finite() {return [self.swirl,self.turnover];}
        let drive=drive.clamp(0.,1.);
        let mobility=water_mobility_factor(temp_c.clamp(0.,100.));
        fn mode(old:&mut f64,goal:f64,dt:f64,tau:f64)->f64 {
            let alpha=-(-dt/tau).exp_m1();
            let mean=goal+(*old-goal)*(alpha*tau/dt);
            *old+=alpha*(goal-*old);
            if goal==0. && *old<1e-4 {*old=0.;}
            mean.clamp(0.,1.)
        }
        let swirl_tau=if drive>self.swirl {0.28} else {4.0*mobility};
        let return_tau=if drive>self.turnover {0.85} else {2.5*mobility};
        [mode(&mut self.swirl,drive,dt,swirl_tau),mode(&mut self.turnover,drive,dt,return_tau)]
    }
    pub fn active(&self)->bool {self.swirl>0. || self.turnover>0.}
}


/// Analytic sulfate speciation at given total dissolved sulfate (mol/L).
/// First dissociation is assumed complete; second follows mass action and
/// electroneutrality including water autoionization. Activities = concentrations
/// divided by standard 1 mol/L (an ideal-dilute approximation).
#[derive(Clone, Copy, Debug)]
pub struct SulfateEquilibrium {
    pub hydrogen_mol_l: f64,
    pub hydroxide_mol_l: f64,
    pub bisulfate_mol_l: f64,
    pub sulfate_mol_l: f64,
    pub ph: f64,
    pub ka2: f64,
    pub kw: f64,
}
fn van_t_hoff(reference: f64, enthalpy: f64, temp_c: f64) -> f64 {
    let k = temp_c + 273.15;
    reference * (-enthalpy / GAS_CONSTANT * (1. / k - 1. / REF_K)).exp()
}
pub fn speciate_sulfate(total_mol_l: f64, temp_c: f64) -> SulfateEquilibrium {
    debug_assert!(
        total_mol_l >= 0. && total_mol_l.is_finite() && temp_c > -273.15 && temp_c.is_finite()
    );
    let c = total_mol_l.max(0.);
    let ka = van_t_hoff(KA2_REFERENCE, SECOND_DISSOCIATION_ENTHALPY_J_MOL, temp_c);
    let kw = van_t_hoff(KW_REFERENCE, WATER_IONIZATION_ENTHALPY_J_MOL, temp_c);
    // Stable exact quadratic solution ignoring Kw, then monotone Newton with
    // water autoionization retained. This avoids cancellation near pure water.
    let b = ka - c;
    let disc = (b * b + 8. * c * ka).sqrt();
    let acid_h = if c == 0. {
        0.
    } else if b >= 0. {
        4. * c * ka / (disc + b)
    } else {
        (disc - b) / 2.
    };
    let mut h = acid_h.max(kw.sqrt());
    if c > 0. {
        for _ in 0..8 {
            let h_plus_ka = h + ka;
            let f = h - kw / h - c * (1. + ka / h_plus_ka);
            let df = 1. + kw / (h * h) + c * ka / (h_plus_ka * h_plus_ka);
            let next = (h - f / df).max(kw.sqrt());
            if (next - h).abs() <= 1e-14 * h.max(1e-7) {
                h = next;
                break;
            }
            h = next;
        }
    }
    let sulfate = c * ka / (h + ka);
    SulfateEquilibrium {
        hydrogen_mol_l: h,
        hydroxide_mol_l: kw / h,
        bisulfate_mol_l: c - sulfate,
        sulfate_mol_l: sulfate,
        ph: -h.log10(),
        ka2: ka,
        kw,
    }
}

/// Ideal dilute charge balance with analytical sodium added as a strong base.
pub fn speciate_solution(total: f64, sodium: f64, temp_c: f64) -> SulfateEquilibrium {
    if sodium <= 0. {
        return speciate_sulfate(total, temp_c);
    }
    let c = total.max(0.);
    let na = sodium.max(0.);
    let ka = van_t_hoff(KA2_REFERENCE, SECOND_DISSOCIATION_ENTHALPY_J_MOL, temp_c);
    let kw = van_t_hoff(KW_REFERENCE, WATER_IONIZATION_ENTHALPY_J_MOL, temp_c);
    let net = 2. * c - na;
    let root = (net * net + 4. * kw).sqrt();
    let mut h = if net >= 0. {
        (root + net) / 2.
    } else {
        2. * kw / (root - net)
    };
    // Strong-electrolyte estimate is an upper bound; use bracketed Newton.
    let mut lo = kw / (na + 2. * c + kw.sqrt());
    let mut hi = h.max(lo);
    for _ in 0..32 {
        let f = h + na - kw / h - c * (1. + ka / (h + ka));
        if f.abs() <= 2e-15 {
            break;
        }
        if f > 0. {
            hi = h;
        } else {
            lo = h;
        }
        let df = 1. + kw / (h * h) + c * ka / (h + ka).powi(2);
        let next = h - f / df;
        h = if next > lo && next < hi {
            next
        } else {
            (lo * hi).sqrt()
        };
    }
    let sulfate = c * ka / (h + ka);
    SulfateEquilibrium {
        hydrogen_mol_l: h,
        hydroxide_mol_l: kw / h,
        bisulfate_mol_l: c * h / (h + ka),
        sulfate_mol_l: sulfate,
        ph: -h.log10(),
        ka2: ka,
        kw,
    }
}

/// Extensive conserved quantities. Dissociated_mol is carried alongside total
/// sulfate as a chemical-energy tracer until local equilibrium is restored.
/// Water-density/additive-volume approximation: 1 kg of solvent = 1 L solution.
#[derive(Clone, Copy, Debug)]
pub struct AqueousCell {
    pub solvent_kg: f64,
    pub sulfate_mol: f64,
    pub sodium_mol: f64,
    pub neutralized_mol: f64,
    pub enthalpy_j: f64,
    pub dissociated_mol: f64,
    pub temperature_c: f64,
    pub ph: f64,
}
impl Default for AqueousCell {
    fn default() -> Self {
        Self {
            solvent_kg: 0.,
            sulfate_mol: 0.,
            sodium_mol: 0.,
            neutralized_mol: 0.,
            enthalpy_j: 0.,
            dissociated_mol: 0.,
            temperature_c: REFERENCE_TEMP_C,
            ph: 7.,
        }
    }
}
impl AqueousCell {
    pub fn at(solvent_kg: f64, concentration_mol_l: f64, temp_c: f64) -> Self {
        if solvent_kg <= 0. {
            return Self::default();
        }
        let eq = speciate_sulfate(concentration_mol_l, temp_c);
        let sulfate_mol = solvent_kg * concentration_mol_l;
        let dissociated_mol = eq.sulfate_mol_l * solvent_kg;
        let enthalpy_j = total_enthalpy_j(
            temp_c,
            SECOND_DISSOCIATION_ENTHALPY_J_MOL * dissociated_mol,
            CP * solvent_kg,
            REFERENCE_TEMP_C,
        );
        Self {
            solvent_kg,
            sulfate_mol,
            sodium_mol: 0.,
            neutralized_mol: 0.,
            enthalpy_j,
            dissociated_mol,
            temperature_c: temp_c,
            ph: eq.ph,
        }
    }
    pub fn wet(self) -> bool {
        self.solvent_kg > WET_EPS
    }
    pub fn concentration_mol_l(self) -> f64 {
        if self.solvent_kg > 0. {
            (self.sulfate_mol / self.solvent_kg).max(0.)
        } else {
            0.
        }
    }
    pub fn sodium_concentration_mol_l(self) -> f64 {
        if self.solvent_kg > 0. {
            (self.sodium_mol / self.solvent_kg).max(0.)
        } else {
            0.
        }
    }
    fn neutralized_at(self, eq: SulfateEquilibrium) -> f64 {
        // Approximate OH- consumption by acid; excludes water's intrinsic OH-.
        (self.sodium_mol - eq.hydroxide_mol_l * self.solvent_kg).clamp(0., self.sodium_mol)
    }
    pub fn chemical_enthalpy_j(self) -> f64 {
        SECOND_DISSOCIATION_ENTHALPY_J_MOL * self.dissociated_mol
            + NAOH_DISSOLUTION_ENTHALPY_J_MOL * self.sodium_mol
            - WATER_IONIZATION_ENTHALPY_J_MOL * self.neutralized_mol
    }
    pub fn sensible_enthalpy_j(self) -> f64 {
        self.enthalpy_j - self.chemical_enthalpy_j()
    }
    fn aliquot(self, kg: f64) -> Parcel {
        let ratio = (kg / self.solvent_kg).clamp(0., 1.);
        Parcel {
            solvent: self.solvent_kg * ratio,
            sulfate: self.sulfate_mol * ratio,
            sodium: self.sodium_mol * ratio,
            neutralized: self.neutralized_mol * ratio,
            enthalpy: self.enthalpy_j * ratio,
            dissociated: self.dissociated_mol * ratio,
        }
    }
    fn remove(&mut self, p: Parcel) {
        self.solvent_kg -= p.solvent;
        self.sulfate_mol -= p.sulfate;
        self.sodium_mol -= p.sodium;
        self.neutralized_mol -= p.neutralized;
        self.enthalpy_j -= p.enthalpy;
        self.dissociated_mol -= p.dissociated;
    }
    fn add(&mut self, p: Parcel) {
        self.solvent_kg += p.solvent;
        self.sulfate_mol += p.sulfate;
        self.sodium_mol += p.sodium;
        self.neutralized_mol += p.neutralized;
        self.enthalpy_j += p.enthalpy;
        self.dissociated_mol += p.dissociated;
    }
    /// Restore coupled local equilibrium without changing total enthalpy.
    /// Returns signed released chemical heat in J (positive exothermic).
    pub fn equilibrate(&mut self) -> f64 {
        if !self.wet() {
            if self.solvent_kg == 0. {
                self.temperature_c = REFERENCE_TEMP_C;
                self.ph = 7.;
            }
            return 0.;
        }
        // Exact pure-solvent fast path: no solute species to equilibrate.
        // Keep water autoionization's temperature-dependent pH and enthalpy.
        if self.sulfate_mol==0. && self.sodium_mol==0. {
            let before=self.chemical_enthalpy_j();
            self.dissociated_mol=0.; self.neutralized_mol=0.;
            self.temperature_c=temperature_c(self.enthalpy_j,0.,self.solvent_kg*CP,REFERENCE_TEMP_C);
            self.ph= -0.5 * van_t_hoff(KW_REFERENCE,WATER_IONIZATION_ENTHALPY_J_MOL,self.temperature_c).log10();
            return before;
        }
        let concentration = self.concentration_mol_l();
        let before = self.chemical_enthalpy_j();
        let sodium = self.sodium_concentration_mol_l();
        let capacity = self.solvent_kg * CP;
        let mut t = temperature_c(
            self.enthalpy_j,
            self.chemical_enthalpy_j(),
            capacity,
            REFERENCE_TEMP_C,
        );
        // The stock is dilute and the coupling is weak. Iterate the enthalpy
        // relation and mass-action equation to the same temperature.
        for _ in 0..6 {
            let eq = speciate_solution(concentration, sodium, t);
            let q = eq.sulfate_mol_l * self.solvent_kg;
            let next = temperature_c(
                self.enthalpy_j,
                SECOND_DISSOCIATION_ENTHALPY_J_MOL * q
                    + NAOH_DISSOLUTION_ENTHALPY_J_MOL * self.sodium_mol
                    - WATER_IONIZATION_ENTHALPY_J_MOL * self.neutralized_at(eq),
                capacity,
                REFERENCE_TEMP_C,
            );
            if (next - t).abs() < 1e-11 {
                t = next;
                break;
            }
            t = next;
        }
        let eq = speciate_solution(concentration, sodium, t);
        self.neutralized_mol = self.neutralized_at(eq);
        self.dissociated_mol = eq.sulfate_mol_l * self.solvent_kg;
        self.temperature_c = temperature_c(
            self.enthalpy_j,
            self.chemical_enthalpy_j(),
            capacity,
            REFERENCE_TEMP_C,
        );
        self.ph = eq.ph;
        before - self.chemical_enthalpy_j()
    }
}
#[derive(Clone, Copy, Debug, Default)]
struct Parcel {
    solvent: f64,
    sulfate: f64,
    sodium: f64,
    neutralized: f64,
    enthalpy: f64,
    dissociated: f64,
}
fn two_mut(c: &mut [AqueousCell], a: usize, b: usize) -> (&mut AqueousCell, &mut AqueousCell) {
    if a < b {
        let (l, r) = c.split_at_mut(b);
        (&mut l[a], &mut r[0])
    } else {
        let (l, r) = c.split_at_mut(a);
        (&mut r[0], &mut l[b])
    }
}
fn liquid_move(a: &mut AqueousCell, b: &mut AqueousCell, requested: f64) {
    let amount = requested
        .min(a.solvent_kg)
        .min((CELL_WATER_KG - b.solvent_kg).max(0.))
        .max(0.);
    if amount <= 0. {
        return;
    }
    let p = a.aliquot(amount);
    a.remove(p);
    b.add(p);
}
fn sulfate_move(a: &mut AqueousCell, b: &mut AqueousCell, requested: f64) {
    let n = requested.min(a.sulfate_mol).max(0.);
    if n <= 0. {
        return;
    }
    let q = a.dissociated_mol * (n / a.sulfate_mol);
    let e = SECOND_DISSOCIATION_ENTHALPY_J_MOL * q;
    a.sulfate_mol -= n;
    b.sulfate_mol += n;
    a.dissociated_mol -= q;
    b.dissociated_mol += q;
    a.enthalpy_j -= e;
    b.enthalpy_j += e;
}
fn sodium_move(a: &mut AqueousCell, b: &mut AqueousCell, requested: f64) {
    let n = requested.min(a.sodium_mol).max(0.);
    if n <= 0. {
        return;
    }
    let q = a.neutralized_mol * n / a.sodium_mol;
    let e = NAOH_DISSOLUTION_ENTHALPY_J_MOL * n - WATER_IONIZATION_ENTHALPY_J_MOL * q;
    a.sodium_mol -= n;
    b.sodium_mol += n;
    a.neutralized_mol -= q;
    b.neutralized_mol += q;
    a.enthalpy_j -= e;
    b.enthalpy_j += e;
}
// Temperature-indexed property table avoids expensive IAPWS evaluations per voxel face.
// Stokes-Einstein-like relative mobility correction for dilute water; the base
// diffusivity remains the measured reference at 25 C. Not ion-specific at other T.
fn water_mobility_factor(temp_c: f64) -> f64 {
    static TABLE: std::sync::OnceLock<[f64; 101]> = std::sync::OnceLock::new();
    let table = TABLE.get_or_init(|| {
        let mu_ref = crate::materials::water_viscosity_pa_s(298.15).unwrap();
        std::array::from_fn(|i| {
            let k = i as f64 + 273.15;
            k / 298.15 * mu_ref / crate::materials::water_viscosity_pa_s(k).unwrap()
        })
    });
    let t = temp_c.clamp(0., 100.);
    let lo = t.floor() as usize;
    let hi = (lo + 1).min(100);
    let alpha = t - lo as f64;
    table[lo] + (table[hi] - table[lo]) * alpha
}
/// Paired conservative exchange representing unresolved buoyant overturning.
fn buoyant_exchange(lower:&mut AqueousCell, upper:&mut AqueousCell, dt:f64) {
    if !lower.wet() || !upper.wet() {return;}
    let contrast=BUOYANCY_NA*(upper.sodium_concentration_mol_l()-lower.sodium_concentration_mol_l())
        +BUOYANCY_SULFATE*(upper.concentration_mol_l()-lower.concentration_mol_l())
        -BUOYANCY_THERMAL*(upper.temperature_c-lower.temperature_c);
    if contrast<=1e-8 {return;} // stable or effectively neutral density: no overturn
    let buoyancy=9.81*contrast;
    let mobility=water_mobility_factor((lower.temperature_c+upper.temperature_c)*0.5);
    let nu=8.9e-7/mobility;
    let speed=(buoyancy*CELL_EDGE_M).sqrt().min(buoyancy*CELL_EDGE_M*CELL_EDGE_M/(12.*nu));
    let amount=(0.25*speed*dt/CELL_EDGE_M).min(0.15)*lower.solvent_kg.min(upper.solvent_kg);
    if amount<=0. {return;}
    let a=lower.aliquot(amount);let b=upper.aliquot(amount);
    lower.remove(a);upper.remove(b);lower.add(b);upper.add(a);
}
fn diffuse_and_conduct(a: &mut AqueousCell, b: &mut AqueousCell, dt: f64, stir: f64) {
    if !a.wet() || !b.wet() {
        return;
    }
    let accessible = a.solvent_kg.min(b.solvent_kg);
    let mobility = water_mobility_factor((a.temperature_c + b.temperature_c) * 0.5);
    let d = MOLECULAR_DIFFUSIVITY_M2_S * mobility + MAX_STIR_EFFECTIVE_DIFFUSIVITY * stir;
    let k = crate::diffusion::explicit_fraction(d, dt, CELL_EDGE_M).min(0.15);
    let dn = crate::diffusion::face_flux(k, accessible, a.concentration_mol_l(), b.concentration_mol_l());
    if dn >= 0. {
        sulfate_move(a, b, dn)
    } else {
        sulfate_move(b, a, -dn)
    }
    let k_na = crate::diffusion::explicit_fraction(NAOH_DIFFUSIVITY_M2_S * mobility + MAX_STIR_EFFECTIVE_DIFFUSIVITY * stir, dt, CELL_EDGE_M).min(0.15);
    let dn = crate::diffusion::face_flux(k_na, accessible, a.sodium_concentration_mol_l(), b.sodium_concentration_mol_l());
    if dn >= 0. {
        sodium_move(a, b, dn);
    } else {
        sodium_move(b, a, -dn);
    }
    // Conduct sensible heat over a wetted face; stable explicit limiter.
    let g = (0.60 * CELL_EDGE_M * dt * accessible / CELL_WATER_KG).min(0.12 * CP * accessible);
    let q = g * (a.temperature_c - b.temperature_c);
    a.enthalpy_j -= q;
    b.enthalpy_j += q;
}

#[derive(Clone)]
struct BeakerGeometry {
    mask: Vec<bool>,
    active: Vec<usize>,
    vertical: Vec<(usize, usize)>,
    horizontal: Vec<(usize, usize)>,
    passes: [Vec<(usize, usize)>; 6],
    rings: Vec<(Vec<usize>, f64)>,
    turns: Vec<([usize; 4], f64)>,
}
impl BeakerGeometry {
    fn new() -> Self {
        let center = (NX as f64 - 1.) / 2.;
        let mut mask = vec![false; N];
        for z in 0..NZ {
            for y in 0..NY {
                for x in 0..NX {
                    mask[ix(x, y, z)] = (x as f64 - center).powi(2) + (z as f64 - center).powi(2)
                        <= BEAKER_RADIUS_CELLS.powi(2);
                }
            }
        }
        let mut g = Self {
            mask,
            active: Vec::new(),
            vertical: Vec::new(),
            horizontal: Vec::new(),
            passes: std::array::from_fn(|_| Vec::new()),
            rings: Vec::new(),
            turns: Vec::new(),
        };
        for z in 0..NZ {
            for y in 0..NY {
                for x in 0..NX {
                    let i = ix(x, y, z);
                    if !g.mask[i] {
                        continue;
                    }
                    g.active.push(i);
                    if y + 1 < NY && g.mask[ix(x, y + 1, z)] {
                        g.vertical.push((i, ix(x, y + 1, z)));
                        g.passes[2+y%2].push((i,ix(x,y+1,z)));
                    }
                    for j in [
                        if x + 1 < NX {
                            Some(ix(x + 1, y, z))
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
                        if g.mask[j] {
                            g.horizontal.push((i, j));
                            let pass=if j==i+1 {x%2} else {4+z%2};
                            g.passes[pass].push((i,j));
                        }
                    }
                }
            }
        }
        // Closed nearest-neighbor rings, bottom driven magnetic swirl; no path
        // crosses the curved wall. Additional vertical plaquettes approximate
        // toroidal return circulation. This is not a solved velocity field.
        for y in 0..NY {
            let attenuation = 1. / (1. + (y as f64 / (5. * REFINEMENT)).powi(2));
            for r in 1..=14 {
                let lo = NX / 2 - r;
                let hi = NX / 2 + r - 1;
                let mut ring = vec![];
                for x in lo..hi {
                    ring.push(ix(x, y, lo));
                }
                for z in lo..hi {
                    ring.push(ix(hi, y, z));
                }
                for x in (lo + 1..=hi).rev() {
                    ring.push(ix(x, y, hi));
                }
                for z in (lo + 1..=hi).rev() {
                    ring.push(ix(lo, y, z));
                }
                if ring.iter().all(|&i| g.mask[i]) {
                    g.rings.push((ring, attenuation));
                }
            }
            if y + 1 < NY {
                for z in (2..NZ - 2).step_by(2) {
                    for x in (2..NX - 2).step_by(2) {
                        let mut q = [
                            ix(x, y, z),
                            ix(x + 1, y, z),
                            ix(x + 1, y + 1, z),
                            ix(x, y + 1, z),
                        ];
                        if x >= NX / 2 {
                            q.reverse()
                        }
                        if g.mask[q[0]] && q.iter().all(|&i| g.mask[i]) {
                            g.turns.push((q, attenuation));
                        }
                    }
                }
            }
        }
        g
    }
}
fn rotate_aliquots(
    cells: &mut [AqueousCell],
    ring: &[usize],
    fraction: f64,
    scratch: &mut Vec<Parcel>,
) {
    let min_mass = ring
        .iter()
        .map(|&i| cells[i].solvent_kg)
        .fold(f64::INFINITY, f64::min);
    let amount = min_mass * fraction;
    if amount <= WET_EPS {
        return;
    }
    scratch.clear();
    for &i in ring {
        let p = cells[i].aliquot(amount);
        cells[i].remove(p);
        scratch.push(p);
    }
    for (k, p) in scratch.iter().enumerate() {
        cells[ring[(k + 1) % ring.len()]].add(*p);
    }
}

/// Educational beaker with conserved water solvent, analytical sulfate and
/// sensible+chemical enthalpy. No scalar pH transport: derive it from species.
#[derive(Clone)]
struct BasePellet {
    x: usize,
    y: f64,
    z: usize,
    initial_mol: f64,
    remaining_mol: f64,
}
#[derive(Clone)]
pub struct AqueousWorld {
    pub cells: Vec<AqueousCell>,
    geometry: BeakerGeometry,
    pellets: Vec<BasePellet>,
    pub added_base_mol: f64,
    pub elapsed_s: f64,
    pub added_solvent_kg: f64,
    pub added_sulfate_mol: f64,
    pub added_enthalpy_j: f64,
    pub chemical_heat_j: f64,
}
impl Default for AqueousWorld {
    fn default() -> Self {
        Self::new()
    }
}
impl AqueousWorld {
    pub fn empty() -> Self {
        Self {
            cells: vec![AqueousCell::default(); N],
            geometry: BeakerGeometry::new(),
            pellets: Vec::new(),
            added_base_mol: 0.,
            elapsed_s: 0.,
            added_solvent_kg: 0.,
            added_sulfate_mol: 0.,
            added_enthalpy_j: 0.,
            chemical_heat_j: 0.,
        }
    }
    pub fn new() -> Self {
        let mut w = Self::empty();
        let mut remaining = INITIAL_WATER_ML / 1000.;
        for y in 0..NY {
            let ids: Vec<_> = w
                .geometry
                .active
                .iter()
                .copied()
                .filter(|&i| (i / NX) % NY == y)
                .collect();
            let amount = (remaining / ids.len() as f64).min(CELL_WATER_KG).max(0.);
            for i in ids {
                w.cells[i] = AqueousCell::at(amount, 0., REFERENCE_TEMP_C);
                remaining -= amount;
            }
            if remaining <= 1e-12 {
                break;
            }
        }
        w
    }
    pub fn is_active(&self, i: usize) -> bool {
        self.geometry.mask.get(i).copied().unwrap_or(false)
    }
    fn pour(&mut self, ml: f64, x: usize, z: usize, concentration: f64) -> f64 {
        if !ml.is_finite() || ml <= 0. || x >= NX || z >= NZ || !self.is_active(ix(x, 0, z)) {
            return 0.;
        }
        let mut remaining = ml / 1000.;
        let mut accepted = 0.;
        let mut columns = vec![];
        for zz in z.saturating_sub(4)..=(z + 4).min(NZ - 1) {
            for xx in x.saturating_sub(4)..=(x + 4).min(NX - 1) {
                if self.is_active(ix(xx, 0, zz)) {
                    columns.push((xx, zz));
                }
            }
        }
        columns.sort_by_key(|&(xx, zz)| xx.abs_diff(x).pow(2) + zz.abs_diff(z).pow(2));
        // Begin on each local free surface and add upward in round-robin order;
        // no deposition outside the clicked beaker footprint or through a wall.
        let mut levels: Vec<_> = columns
            .iter()
            .map(|&(xx, zz)| {
                let top = (0..NY).rev().find(|&y| self.cells[ix(xx, y, zz)].wet());
                match top {
                    Some(y) if self.cells[ix(xx, y, zz)].solvent_kg >= CELL_WATER_KG - 1e-12 => {
                        y + 1
                    }
                    Some(y) => y,
                    None => 0,
                }
            })
            .collect();
        for _ in 0..NY {
            let mut any = false;
            for (k, &(xx, zz)) in columns.iter().enumerate() {
                let y = levels[k];
                if y >= NY {
                    continue;
                }
                let i = ix(xx, y, zz);
                let amount = remaining.min((CELL_WATER_KG - self.cells[i].solvent_kg).max(0.));
                levels[k] += 1;
                if amount <= 0. {
                    continue;
                }
                any = true;
                let added = AqueousCell::at(amount, concentration, REFERENCE_TEMP_C);
                self.cells[i].add(added.aliquot(amount));
                self.added_solvent_kg += amount;
                self.added_sulfate_mol += added.sulfate_mol;
                self.added_enthalpy_j += added.enthalpy_j;
                self.chemical_heat_j += self.cells[i].equilibrate();
                remaining -= amount;
                accepted += amount;
                if remaining <= 1e-12 {
                    return accepted * 1000.;
                }
            }
            if !any {
                break;
            }
        }
        accepted * 1000.
    }
    pub fn add_acid(&mut self, ml: f64, x: usize, z: usize) -> f64 {
        self.pour(ml, x, z, STOCK_CONCENTRATION_MOL_L)
    }
    pub fn add_water(&mut self, ml: f64, x: usize, z: usize) -> f64 {
        self.pour(ml, x, z, 0.)
    }
    /// Introduce a bounded virtual solid dose at the local free surface.
    pub fn add_base_pellet(&mut self, micromol: f64, x: usize, z: usize) -> f64 {
        if !micromol.is_finite()
            || micromol <= 0.
            || x >= NX
            || z >= NZ
            || !self.is_active(ix(x, 0, z))
            || self.pellets.len() >= 256
        {
            return 0.;
        }
        let mass: f64 = self.cells.iter().map(|c| c.solvent_kg).sum();
        let capacity = (MAX_SODIUM_MOL_L * mass - self.added_base_mol).max(0.);
        let n = (micromol.min(MAX_PELLET_MICROMOL) * 1e-6).min(capacity);
        if n <= 0. {
            return 0.;
        }
        let y = (0..NY)
            .rev()
            .find(|&y| self.cells[ix(x, y, z)].wet())
            .map(|y| (y + 1).min(NY - 1))
            .unwrap_or(NY - 1) as f64;
        self.pellets.push(BasePellet {
            x,
            y,
            z,
            initial_mol: n,
            remaining_mol: n,
        });
        self.added_base_mol += n;
        n * 1e6
    }
    pub fn sodium_fields(&self) -> Vec<f32> {
        self.cells
            .iter()
            .map(|c| c.sodium_concentration_mol_l() as f32)
            .collect()
    }
    pub fn solid_base_mol(&self) -> f64 {
        self.pellets.iter().map(|p| p.remaining_mol).sum()
    }
    pub fn base_stats(&self) -> [f32; 2] {
        let sodium: f64 = self.cells.iter().map(|c| c.sodium_mol).sum();
        [
            (sodium * 1000.) as f32,
            (self.solid_base_mol() * 1000.) as f32,
        ]
    }
    pub fn pellet_fields(&self) -> Vec<f32> {
        self.pellets
            .iter()
            .flat_map(|p| {
                [
                    p.x as f32,
                    p.y as f32,
                    p.z as f32,
                    (p.remaining_mol / p.initial_mol) as f32,
                ]
            })
            .collect()
    }
    fn dissolve_pellets(&mut self, dt: f64, stir: f64) {
        for p in &mut self.pellets {
            let i = ix(p.x, (p.y + 1e-5).floor() as usize, p.z);
            let speed = REFINEMENT * if self.cells[i].wet() { 3. } else { 30. };
            // Quantize fall position to 0.25 um so f32 and f64 select the same contact cell.
            p.y = ((p.y - speed * dt).max(0.) * 10000.).round() / 10000.;
            let i = ix(p.x, (p.y + 1e-5).floor() as usize, p.z);
            let c = &mut self.cells[i];
            if !self.geometry.mask[i] || !c.wet() {
                continue;
            }
            let capacity = (MAX_LOCAL_SODIUM_MOL_L * c.solvent_kg - c.sodium_mol).max(0.);
            let contact = (c.solvent_kg / CELL_WATER_KG).clamp(0., 1.);
            let n = (solid_dissolution_rate(p.remaining_mol, c.sodium_concentration_mol_l(), c.temperature_c, stir, p.y) * contact * dt)
                .min(capacity)
                .min(p.remaining_mol);
            c.sodium_mol += n;
            p.remaining_mol -= n;
            // Solid reference enthalpy zero; dissolution lowers chemical energy.
            self.chemical_heat_j -= NAOH_DISSOLUTION_ENTHALPY_J_MOL * n;
        }
        self.pellets.retain(|p| p.remaining_mol > 0.);
    }
    /// Same disjoint-face schedule on CPU and GPU. Each color is a batch
    /// of non-overlapping pairs; gravity first, lateral leveling second.
    fn transport_cpu(&mut self, dt: f64, swirl: f64, turnover: f64, scratch: &mut Vec<Parcel>) {
        let fall=(dt/LIQUID_FALL_TIME).min(1.);
        for pass in 2..4 {
            for &(a,b) in &self.geometry.passes[pass] {
                let (a,b)=two_mut(&mut self.cells,a,b);
                liquid_move(b,a,b.solvent_kg*fall);
            }
        }
        let level=(4.*REFINEMENT*REFINEMENT*dt).min(0.15);
        for pass in [0,1,4,5] {
            for &(a,b) in &self.geometry.passes[pass] {
                let (a,b)=two_mut(&mut self.cells,a,b);
                let dm=level*(a.solvent_kg-b.solvent_kg);
                if dm>0. {liquid_move(a,b,dm);} else {liquid_move(b,a,-dm);}
            }
        }
        if swirl > 0. {
            for (ring, attenuation) in &self.geometry.rings {
                let f = (0.08 * dt / CELL_EDGE_M * swirl * attenuation).min(0.40);
                rotate_aliquots(&mut self.cells, ring, f, scratch);
            }
        }
        if turnover > 0. {
            for parity in 0..2 {
                for (ring, attenuation) in &self.geometry.turns {
                    let y=ring.iter().map(|&i|(i/NX)%NY).min().unwrap();
                    if y%2!=parity {continue;}
                    let f = (0.025 * dt / CELL_EDGE_M * turnover * attenuation).min(0.15);
                    rotate_aliquots(&mut self.cells, ring, f, scratch);
                }
            }
        }
        for pass in 0..6 {
            for &(a,b) in &self.geometry.passes[pass] {
                let (a,b)=two_mut(&mut self.cells,a,b);
                if pass==2 || pass==3 {buoyant_exchange(a,b,dt);}
                diffuse_and_conduct(a,b,dt,swirl.max(turnover));
            }
        }
    }
    fn finish_transport(&mut self,dt:f64,stir:f64) {
        self.dissolve_pellets(dt,stir);
        for &i in &self.geometry.active {
            if self.cells[i].wet() {
                self.chemical_heat_j += self.cells[i].equilibrate();
            } else if self.cells[i].solvent_kg == 0. {
                self.cells[i].temperature_c = REFERENCE_TEMP_C;
                self.cells[i].ph = 7.;
            }
        }
    }
    fn substep(&mut self,dt:f64,swirl:f64,turnover:f64,scratch:&mut Vec<Parcel>) {
        self.transport_cpu(dt,swirl,turnover,scratch);
        self.finish_transport(dt,swirl.max(turnover));
    }
    /// Export conserved extensive fields scaled by voxel solvent capacity.
    /// Two vec4s: fill,sulfate,sodium,neutralized; enthalpy,dissociated,T,mask.
    /// Only upload layers containing liquid. Gravity cannot move volume
    /// above the current uppermost occupied layer; external pours are CPU
    /// events and change this bound before the next batch.
    pub fn transport_height(&self)->usize {
        self.geometry.active.iter().copied().filter(|&i|self.cells[i].solvent_kg>0.)
            .map(|i|(i/NX)%NY+1).chain(self.pellets.iter().map(|p|p.y.floor() as usize+1)).max().unwrap_or(1)
    }
    pub fn transport_fields(&self,height:usize)->Vec<f32> {
        if height==0 || height>NY {return Vec::new();}
        let mut packed=Vec::with_capacity(NX*height*NZ*8);
        let f=1./CELL_WATER_KG;
        for z in 0..NZ {for y in 0..height {for x in 0..NX {
            let i=ix(x,y,z);let c=self.cells[i];
            packed.extend_from_slice(&[(c.solvent_kg*f) as f32,(c.sulfate_mol*f) as f32,(c.sodium_mol*f) as f32,
            (c.neutralized_mol*f) as f32,(c.enthalpy_j*f) as f32,(c.dissociated_mol*f) as f32,
            c.temperature_c as f32,if self.geometry.mask[i]{1.}else{0.}]);
        }}}
        packed
    }
    pub fn mobility_table()->Vec<f32> {(0..=100).map(|t| water_mobility_factor(t as f64) as f32).collect()}
    pub fn transport_constants()->[f32;23] {
        [CELL_EDGE_M as f32,CELL_WATER_KG as f32,LIQUID_FALL_TIME as f32,
            REFINEMENT as f32,SECOND_DISSOCIATION_ENTHALPY_J_MOL as f32,
            NAOH_DISSOLUTION_ENTHALPY_J_MOL as f32,WATER_IONIZATION_ENTHALPY_J_MOL as f32,CP as f32,MOLECULAR_DIFFUSIVITY_M2_S as f32,(WET_EPS/CELL_WATER_KG) as f32,KA2_REFERENCE as f32,KW_REFERENCE as f32,GAS_CONSTANT as f32,REF_K as f32,REFERENCE_TEMP_C as f32,MAX_STIR_EFFECTIVE_DIFFUSIVITY as f32,NAOH_MOLAR_VOLUME_M3 as f32,MAX_LOCAL_SODIUM_MOL_L as f32,NAOH_DIFFUSIVITY_M2_S as f32,NAOH_SOLUBILITY_MOL_KG as f32,BUOYANCY_NA as f32,BUOYANCY_SULFATE as f32,BUOYANCY_THERMAL as f32]
    }
    pub fn transport_step_limit()->f64 {MAX_DT}
    pub fn transport_plan(dt:f64)->Option<(usize,f64)> {
        if !dt.is_finite() || dt<=0. || dt>0.05000001{return None;}
        let n=(dt/MAX_DT-1e-6).ceil().max(1.) as usize;Some((n,dt/n as f64))
    }
    /// Transactional acceptance of f32 external transport. Enforce closed
    /// boundaries, positivity, capacity and all six extensive ledgers.
    /// Correct only roundoff-sized residuals, before local chemical equilibrium.
    pub fn apply_transport(&mut self,values:&[f32],dt:f64)->bool {
        self.accept_backend(values,dt,false,None)
    }
    /// Fixed-size stable particle slots for the resident device. Moles are
    /// normalized by cell solvent capacity; geometric coordinates are grid units.
    pub fn transport_pellets(&self)->Vec<f32> {
        let mut out=vec![0.;256*8];
        for (i,p) in self.pellets.iter().enumerate() {
            let f=1./CELL_WATER_KG;
            out[i*8..i*8+5].copy_from_slice(&[p.x as f32,p.y as f32,p.z as f32,(p.initial_mol*f) as f32,(p.remaining_mol*f) as f32]);
        }
        out
    }
    /// Read-only-to-GPU snapshot: transport and chemical equilibrium have
    /// already run on the device. CPU only validates the extensive budgets,
    /// reconstructs local display pH, and updates the recoverable checkpoint.
    pub fn apply_resident(&mut self,values:&[f32],dt:f64)->bool {
        if !self.pellets.is_empty(){return false;}
        self.accept_backend(values,dt,true,Some(Vec::new()))
    }
    /// Full device checkpoint including remaining solid sodium inventory.
    pub fn apply_full_resident(&mut self,values:&[f32],particles:&[f32],dt:f64)->bool {
        if particles.len()!=256*8{return false;}
        let mut next=Vec::new();
        let mut old_cursor=0;
        for p in particles.chunks_exact(8) {
            if p[..5].iter().any(|q|!q.is_finite()) || p[4]<0. || p[3]<0. || p[4]>p[3] {return false;}
            if p[4]==0. {continue;}
            if p[0].fract()!=0. || p[2].fract()!=0. || p[0]<0. || p[2]<0. || p[1]<0. {return false;}
            let (x,z)=(p[0] as usize,p[2] as usize);
            if x>=NX || z>=NZ || p[1]>=NY as f32 || !self.is_active(ix(x,0,z)) {return false;}
            let init=p[3] as f64*CELL_WATER_KG;let rem=p[4] as f64*CELL_WATER_KG;
            let mut found=false;
            while old_cursor<self.pellets.len(){
                let old=&self.pellets[old_cursor];old_cursor+=1;
                if old.x==x && old.z==z && (init-old.initial_mol).abs()<=1e-6*old.initial_mol &&
                    rem<=old.remaining_mol*(1.+1e-6) && p[1] as f64<=old.y+1e-5 {
                    next.push(BasePellet{x,y:p[1] as f64,z,initial_mol:old.initial_mol,remaining_mol:rem.min(old.remaining_mol)});
                    found=true;break;
                }
            }
            if !found{eprintln!("GPU particle identity rejected {:?}",p);return false;}
        }
        self.accept_backend(values,dt,true,Some(next))
    }
    fn accept_backend(&mut self,values:&[f32],dt:f64,resident:bool,mut next_pellets:Option<Vec<BasePellet>>)->bool {
        let layer=NX*NZ*8;
        if values.is_empty() || values.len()%layer!=0 || !dt.is_finite() || dt<=0. || dt>(if resident {5.} else {0.05000001}) {return false;}
        let height=values.len()/layer;
        if height>NY || height<self.transport_height(){return false;}
        let mut next=Vec::with_capacity(values.len()/8);
        let mut old_sum=[0.;6];let mut new_sum=[0.;6];let mut abs_sum=[0.;6];let mut new_abs_sum=[0.;6];
        for (j,p) in values.chunks_exact(8).enumerate() {
            let i=ix(j%NX,(j/NX)%height,j/(NX*height));
            if p.iter().any(|q| !q.is_finite()) || p[7] != if self.geometry.mask[i]{1.}else{0.} {return false;}
            if !self.geometry.mask[i] && p[..6].iter().any(|&q|q!=0.) {return false;}
            if p[0]<0. || p[0]>1.000002 || p[1]<0. || p[2]<0. || p[3]<0. || p[5]<0. {return false;}
            let old=self.cells[i];let a=[old.solvent_kg,old.sulfate_mol,old.sodium_mol,old.neutralized_mol,old.enthalpy_j,old.dissociated_mol];
            let b=std::array::from_fn::<f64,6,_>(|j|p[j] as f64*CELL_WATER_KG);
            for j in 0..6 {old_sum[j]+=a[j];new_sum[j]+=b[j];abs_sum[j]+=a[j].abs();new_abs_sum[j]+=b[j].abs();}
            next.push(AqueousCell{solvent_kg:b[0].min(CELL_WATER_KG),sulfate_mol:b[1],sodium_mol:b[2],neutralized_mol:b[3],
                enthalpy_j:b[4],dissociated_mol:b[5],temperature_c:old.temperature_c,ph:old.ph});
        }
        let before_chem=SECOND_DISSOCIATION_ENTHALPY_J_MOL*old_sum[5]+NAOH_DISSOLUTION_ENTHALPY_J_MOL*old_sum[2]-WATER_IONIZATION_ENTHALPY_J_MOL*old_sum[3];
        if let Some(ref mut particles)=next_pellets {
            let total=old_sum[2]+self.solid_base_mol();
            let solid=particles.iter().map(|p|p.remaining_mol).sum::<f64>();
            if (new_sum[2]+solid-total).abs()>2e-5*total.max(1e-12){eprintln!("GPU solid ledger {} vs {}",new_sum[2]+solid,total);return false;}
            // Restore tiny f32 particle rounding in a wholly undissolved state.
            if new_sum[2]==0. && solid>0. {
                for p in particles.iter_mut(){p.remaining_mol*=total/solid;}
                old_sum[2]=0.;
            } else {
                old_sum[2]=(total-solid).max(0.);
            }
            abs_sum[2]=total;
        }
        for j in 0..6 {
            if resident && (j==3 || j==5){continue;}
            let tolerance=if j==4 {2e-5*abs_sum[j].max(new_abs_sum[j])+1e-12} else {2e-5*abs_sum[j].max(1e-12)};
            if (new_sum[j]-old_sum[j]).abs()>tolerance {eprintln!("GPU ledger {} expected {} got {} scale {}",j,old_sum[j],new_sum[j],abs_sum[j]);return false;}
        }
        // Rescale positive inventories to the reference sum. Water capacity is
        // restored by distributing its tiny residual across wet spare volume.
        let sum_water=next.iter().map(|c|c.solvent_kg).sum::<f64>();
        let residual=old_sum[0]-sum_water;
        if residual<0. && sum_water>0. {
            for c in &mut next {c.solvent_kg*=old_sum[0]/sum_water;}
        } else if residual>0. {
            let mut left=residual;
            for c in &mut next {
                if c.wet() {let q=left.min((CELL_WATER_KG-c.solvent_kg).max(0.));c.solvent_kg+=q;left-=q;if left<=1e-16{break;}}
            }
            if left>1e-12{return false;}
        }
        let mut scale=[1.;6];
        for j in [1,2,3,5] {
            if resident && (j==3 || j==5){continue;}
            if old_sum[j]>0. && new_sum[j]<=0. {return false;}
            if new_sum[j]>0. {scale[j]=old_sum[j]/new_sum[j];}
        }
        for c in &mut next {
            c.sulfate_mol*=scale[1];c.sodium_mol*=scale[2];c.neutralized_mol*=scale[3];c.dissociated_mol*=scale[5];
            if old_sum[0]>0. {c.enthalpy_j+=(old_sum[4]-new_sum[4])*c.solvent_kg/old_sum[0];}
        }
        if resident {
            // Validate completed chemistry; changes of the two reaction
            // tracers are expected, but no elemental or energy change is.
            let before=before_chem;
            let mut after=0.;
            for c in &mut next {
                if c.wet() {
                    if c.dissociated_mol>c.sulfate_mol+1e-12 || c.neutralized_mol>c.sodium_mol+1e-12 {eprintln!("GPU reaction inventory {:?}",c);return false;}
                    c.temperature_c=temperature_c(c.enthalpy_j,c.chemical_enthalpy_j(),c.solvent_kg*CP,REFERENCE_TEMP_C);
                    if !c.temperature_c.is_finite() || !(0. ..=100.).contains(&c.temperature_c){return false;}
                    let eq=speciate_solution(c.concentration_mol_l(),c.sodium_concentration_mol_l(),c.temperature_c);
                    let q=eq.sulfate_mol_l*c.solvent_kg;
                    let neutral=c.neutralized_at(eq);
                    if (q-c.dissociated_mol).abs()>1e-6*c.solvent_kg+1e-14 ||
                        (neutral-c.neutralized_mol).abs()>1e-6*c.solvent_kg+1e-14 {eprintln!("GPU equilibrium delta {} {}",q-c.dissociated_mol,neutral-c.neutralized_mol);return false;}
                    c.ph=eq.ph;
                }
                after+=c.chemical_enthalpy_j();
            }
            self.chemical_heat_j+=before-after;
        }
        for (j,c) in next.into_iter().enumerate(){self.cells[ix(j%NX,(j/NX)%height,j/(NX*height))]=c;}
        if let Some(particles)=next_pellets {self.pellets=particles;}
        if !resident {self.finish_transport(dt,0.);}
        self.elapsed_s+=dt;
        true
    }
    pub fn step(&mut self, dt: f64, stir: f64) {self.step_flow(dt,stir,stir);}
    pub fn step_flow(&mut self, dt: f64, swirl: f64, turnover: f64) {
        if !dt.is_finite() || !swirl.is_finite() || !turnover.is_finite() {
            return;
        }
        let dt = dt.clamp(0., 1.);
        if dt == 0. {
            return;
        }
        let swirl=swirl.clamp(0.,1.);let turnover=turnover.clamp(0.,1.);
        let stir=swirl.max(turnover);
        // Batch nonstirred field substeps and equilibrate at the 50-ms
        // coupling boundary. GPU and CPU reference use identical split.
        if stir==0. {
            if let Some((count,sub))=Self::transport_plan(dt) {
                let mut scratch=Vec::with_capacity(64);
                for _ in 0..count {self.transport_cpu(sub,0.,0.,&mut scratch);}
                self.finish_transport(dt,0.);self.elapsed_s+=dt;return;
            }
        }
        let n = (dt / MAX_DT - 1e-6).ceil().max(1.) as usize;
        let sub = dt / n as f64;
        let mut scratch = Vec::with_capacity(64);
        for _ in 0..n {
            self.substep(sub, swirl, turnover, &mut scratch)
        }
        self.elapsed_s += dt;
    }
    /// Advance quiescent transport at a larger stable step. Only when
    /// particles are dissolved, gravity has settled and neighboring
    /// horizontal fill levels agree to within 0.1% of a cell.
    /// No stirring, no skipped chemistry; zero indicates callers must
    /// continue ordinary time stepping until the vessel settles.
    pub fn passive_step(&mut self, requested_s: f64) -> f64 {
        if !requested_s.is_finite() || requested_s <= 0. || !self.pellets.is_empty() {
            return 0.;
        }
        let tolerance = CELL_WATER_KG * 0.001;
        if self.geometry.vertical.iter().any(|&(a,b)|
            self.cells[b].solvent_kg.min((CELL_WATER_KG - self.cells[a].solvent_kg).max(0.)) > tolerance)
            || self.geometry.horizontal.iter().any(|&(a,b)|
                (self.cells[a].solvent_kg - self.cells[b].solvent_kg).abs() > tolerance) {
            return 0.;
        }
        // Heat conduction imposes a more restrictive stability limit than
        // molecular diffusion. At 2 s the per-face thermal fraction is < 0.027.
        let dt = requested_s.min(2.);
        self.substep(dt, 0., 0., &mut Vec::with_capacity(64));
        self.elapsed_s += dt;
        dt
    }
    /// Local dilute BTB base-form fraction. The indicator is a nonperturbing
    /// optical tracer at fixed reference concentration; pH comes exclusively
    /// from this cell's conserved chemical inventory, never bulk averaging.
    pub fn btb_fields(&self) -> Vec<f32> {
        self.cells
            .iter()
            .enumerate()
            .map(|(i, c)| {
                if self.is_active(i) && c.wet() {
                    crate::optics::btb_fractions(c.ph).map_or(0., |f| f[1] as f32)
                } else {
                    0.
                }
            })
            .collect()
    }
    pub fn fields(&self) -> Vec<f32> {
        self.cells
            .iter()
            .enumerate()
            .flat_map(|(i, c)| {
                if self.is_active(i) {
                    [
                        (c.solvent_kg / CELL_WATER_KG) as f32,
                        c.concentration_mol_l() as f32,
                        c.ph as f32,
                        c.temperature_c as f32,
                    ]
                } else {
                    [0.; 4]
                }
            })
            .collect()
    }
    pub fn probe(&self, x: usize, y: usize, z: usize) -> Option<[f32; 3]> {
        if x >= NX || y >= NY || z >= NZ {
            return None;
        }
        let i = ix(x, y, z);
        let c = self.cells[i];
        if !self.is_active(i) || !c.wet() {
            return None;
        }
        Some([
            c.ph as f32,
            c.temperature_c as f32,
            c.concentration_mol_l() as f32,
        ])
    }
    pub fn stats(&self) -> [f32; 8] {
        let mut mass = 0.;
        let mut sulfate = 0.;
        let mut sodium = 0.;
        let mut weighted_t = 0.;
        let mut peak = REFERENCE_TEMP_C;
        for &i in &self.geometry.active {
            let c = self.cells[i];
            mass += c.solvent_kg;
            sulfate += c.sulfate_mol;
            sodium += c.sodium_mol;
            weighted_t += c.solvent_kg * c.temperature_c;
            if c.wet() {
                peak = peak.max(c.temperature_c);
            }
        }
        let mean = if mass > 0. {
            weighted_t / mass
        } else {
            REFERENCE_TEMP_C
        };
        let avg = if mass > 0. { sulfate / mass } else { 0. };
        let variance = if mass > 0. {
            self.geometry
                .active
                .iter()
                .map(|&i| {
                    let c = self.cells[i];
                    c.solvent_kg * (c.concentration_mol_l() - avg).powi(2)
                })
                .sum::<f64>()
                / mass
        } else {
            0.
        };
        [
            (mass * 1000.) as f32,
            (sulfate * 1000.) as f32,
            speciate_solution(avg, if mass > 0. { sodium / mass } else { 0. }, mean).ph as f32,
            mean as f32,
            peak as f32,
            self.elapsed_s as f32,
            self.chemical_heat_j as f32,
            variance.sqrt() as f32,
        ]
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn dilute_water_mobility_reference_and_temperature_scaling() {
        assert!((water_mobility_factor(25.) - 1.).abs() < 1e-12);
        // Independent published values near 25 C (0.890 mPa s) and 40 C
        // (0.653 mPa s), with T/mu scaling for dilute water.
        let reference = (313.15 / 298.15) * 0.890 / 0.653;
        assert!((water_mobility_factor(40.) - reference).abs() < 0.02);
    }
    #[test]
    fn passive_face_diffusion_matches_fick_coefficient() {
        let mut a = AqueousCell::at(CELL_WATER_KG, 0.02, 25.);
        let mut b = AqueousCell::at(CELL_WATER_KG, 0., 25.);
        let n = a.sulfate_mol;
        let energy = a.enthalpy_j + b.enthalpy_j;
        diffuse_and_conduct(&mut a, &mut b, 0.025, 0.);
        let expected =
            MOLECULAR_DIFFUSIVITY_M2_S * 0.025 / (CELL_EDGE_M * CELL_EDGE_M) * CELL_WATER_KG * 0.02;
        assert!((b.sulfate_mol - expected).abs() < 1e-18);
        assert!((a.sulfate_mol + b.sulfate_mol - n).abs() < 1e-18);
        assert!((a.enthalpy_j + b.enthalpy_j - energy).abs() < 1e-12);
    }
}


#[cfg(test)]
mod buoyancy_tests {
    use super::*;
    #[test]
    fn dense_top_overturns_but_dense_bottom_remains_stable() {
        let light=AqueousCell::at(CELL_WATER_KG,0.,25.);
        let mut heavy=light;
        heavy.sodium_mol=0.02*CELL_WATER_KG;heavy.equilibrate();
        let mut lower=heavy;let mut upper=light;
        buoyant_exchange(&mut lower,&mut upper,0.0125);
        assert_eq!(upper.sodium_mol,0.);
        let mut lower=light;let mut upper=heavy;
        let sodium=lower.sodium_mol+upper.sodium_mol;
        let heat=lower.enthalpy_j+upper.enthalpy_j;
        buoyant_exchange(&mut lower,&mut upper,0.0125);
        assert!(lower.sodium_mol>0.);
        assert!((lower.sodium_mol+upper.sodium_mol-sodium).abs()<1e-18);
        assert!((lower.enthalpy_j+upper.enthalpy_j-heat).abs()<1e-12);
        assert!((lower.solvent_kg-CELL_WATER_KG).abs()<1e-18);
    }
    #[test]
    fn warmer_bottom_overturns_without_solute() {
        let mut lower=AqueousCell::at(CELL_WATER_KG,0.,35.);
        let mut upper=AqueousCell::at(CELL_WATER_KG,0.,20.);
        let before=upper.enthalpy_j;
        let total=lower.enthalpy_j+upper.enthalpy_j;
        buoyant_exchange(&mut lower,&mut upper,0.0125);
        assert!(upper.enthalpy_j>before);
        assert!((lower.enthalpy_j+upper.enthalpy_j-total).abs()<1e-12);
    }
}
