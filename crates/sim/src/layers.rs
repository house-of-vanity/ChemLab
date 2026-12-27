//! Conservative spherical-column model: three species, two liquid phases.
//! See docs/layers.md for the bridge layout, references and limitations.
use crate::materials::{glycerol_water_properties, water_liquid_properties};
pub const LAYER_COUNT: usize = 40;
pub const RADIUS_M: f64 = 0.06;
pub const DZ_M: f64 = 2. * RADIUS_M / LAYER_COUNT as f64;
pub const CAPACITY_ML: f64 = 4. / 3. * std::f64::consts::PI * RADIUS_M * RADIUS_M * RADIUS_M * 1e6;
pub const REF_TEMP_C: f64 = 25.;
const G: f64 = 9.80665;
const EPS: f64 = 1e-12;
// These equivalent volumes are transported with fixed 25 C pure-phase density;
// composition and temperature change density diagnostics, not the geometric capacity.
fn ref_densities() -> [f64; 3] {
    [
        water_liquid_properties(298.15).unwrap().density_kg_m3,
        glycerol_water_properties(298.15, 1.).unwrap().density_kg_m3,
        oil_properties(25.).unwrap().0,
    ]
}
/// Shin-Etsu KF-96 100 cSt, typical density and viscosity-temperature tables.
/// Log-interpolate kinematic viscosity ratios; linearly interpolate density ratios.
pub fn oil_properties(t_c: f64) -> Option<(f64, f64)> {
    if !t_c.is_finite() || !(20.0..=30.0).contains(&t_c) {
        return None;
    }
    let (rho_ratio, nu_ratio) = if t_c <= 25. {
        let f = (25. - t_c) / 25.;
        (1. + 0.023 * f, 1.71_f64.powf(f))
    } else {
        let f = (t_c - 25.) / 25.;
        (1. - 0.022 * f, 0.646_f64.powf(f))
    };
    let rho = 965. * rho_ratio;
    Some((rho, rho * 100e-6 * nu_ratio))
}
/// Glycerol-water 25 C mass-diffusivity reference interpolation, scaled with
/// water's relative T/mu as an approximate temperature correction.
pub fn aqueous_diffusivity(t_c: f64, glycerol_w: f64) -> Option<f64> {
    if !t_c.is_finite()
        || !(20.0..=30.0).contains(&t_c)
        || !glycerol_w.is_finite()
        || !(0.0..=1.0).contains(&glycerol_w)
    {
        return None;
    }
    let f = ((glycerol_w - 0.02) / 0.78).clamp(0., 1.);
    let d = (9.28e-10_f64.ln() * (1. - f) + 1.63e-10_f64.ln() * f).exp();
    let mu = water_liquid_properties(t_c + 273.15)?.dynamic_viscosity_pa_s;
    let mu_ref = water_liquid_properties(298.15)?.dynamic_viscosity_pa_s;
    Some(d * (t_c + 273.15) / 298.15 * mu_ref / mu)
}
/// Sphere slice capacity between horizontal faces, reference mL.
pub fn slice_capacity_ml(i: usize) -> f64 {
    assert!(i < LAYER_COUNT);
    let lo = -RADIUS_M + DZ_M * i as f64;
    let hi = lo + DZ_M;
    (std::f64::consts::PI
        * (RADIUS_M * RADIUS_M * (hi - lo) - (hi.powi(3) - lo.powi(3)) / 3.)
        * 1e6)
        .max(0.)
}
#[derive(Clone, Copy, Debug, Default)]
struct Slice {
    amounts: [f64; 3],
}
impl Slice {
    fn total(self) -> f64 {
        self.amounts.iter().sum()
    }
    fn aqueous(self) -> f64 {
        self.amounts[0] + self.amounts[1]
    }
    fn aqueous_glycerol_w(self, rho: [f64; 3]) -> f64 {
        let m0 = self.amounts[0] * rho[0];
        let m1 = self.amounts[1] * rho[1];
        if m0 + m1 > EPS {
            m1 / (m0 + m1)
        } else {
            0.
        }
    }
    fn aq_props(self, t_c: f64, rho: [f64; 3]) -> (f64, f64) {
        let p = glycerol_water_properties(t_c + 273.15, self.aqueous_glycerol_w(rho)).unwrap();
        (p.density_kg_m3, p.dynamic_viscosity_pa_s)
    }
    fn effective_props(self, t_c: f64, rho: [f64; 3], oil: (f64, f64)) -> (f64, f64) {
        let s = self.total();
        if s <= EPS {
            return (0., 0.);
        }
        let a = self.aqueous() / s;
        let (ra, ma) = self.aq_props(t_c, rho);
        // Effective mixed-cell diagnostics, not emulsion constitutive law.
        (
            a * ra + (1. - a) * oil.0,
            (a * ma.ln() + (1. - a) * oil.1.ln()).exp(),
        )
    }
}
#[derive(Clone, Debug)]
pub struct LayerModel {
    slices: [Slice; LAYER_COUNT],
    temp_c: f64,
    time_s: f64,
    rho_ref: [f64; 3],
    activity: [f64; LAYER_COUNT],
    phase: [f64; LAYER_COUNT],
    sweep_parity: usize,
}
impl Default for LayerModel {
    fn default() -> Self {
        let mut s = Self::empty();
        s.add_liquid(1, 150.);
        s.add_liquid(0, 150.);
        s.add_liquid(2, 150.);
        s
    }
}
impl LayerModel {
    pub fn empty() -> Self {
        Self {
            slices: [Slice::default(); LAYER_COUNT],
            temp_c: 25.,
            time_s: 0.,
            rho_ref: ref_densities(),
            activity: [0.; LAYER_COUNT],
            phase: [0.; LAYER_COUNT],
            sweep_parity: 0,
        }
    }
    pub fn set_temperature(&mut self, t: f64) -> bool {
        if !t.is_finite() || !(20.0..=30.0).contains(&t) {
            return false;
        }
        self.temp_c = t;
        true
    }
    pub fn totals_ml(&self) -> [f64; 3] {
        let mut totals = [0.; 3];
        for s in self.slices {
            for (a, b) in totals.iter_mut().zip(s.amounts) {
                *a += b;
            }
        }
        totals
    }
    pub fn add_liquid(&mut self, species: usize, ml: f64) -> f64 {
        if species >= 3 || !ml.is_finite() || ml <= 0. {
            return 0.;
        }
        let requested = ml.min(CAPACITY_ML);
        let mut remain = requested;
        for (i, s) in self.slices.iter_mut().enumerate() {
            let n = remain.min((slice_capacity_ml(i) - s.total()).max(0.));
            s.amounts[species] += n;
            remain -= n;
            if remain <= 0. {
                break;
            }
        }
        requested - remain
    }
    /// Relative aqueous composition uniformity (1=homogeneous); oil layering
    /// index is oil's relative topward inventory segregation, 1=sorted.
    fn indices(&self, totals: [f64; 3]) -> (f64, f64) {
        let a = totals[0] + totals[1];
        let x = if a > EPS { totals[1] / a } else { 0. };
        let mut var = 0.;
        let mut mixed = 0.;
        for s in self.slices {
            let n = s.aqueous();
            if n > EPS {
                var += n * (s.amounts[1] / n - x).powi(2);
            }
            if s.total() > EPS {
                mixed += s.amounts[2] * n / s.total();
            }
        }
        let aq = if a * x * (1. - x) > EPS {
            (1. - var / (a * x * (1. - x))).clamp(0., 1.)
        } else {
            1.
        };
        // Count inversion pairs: oil below any aqueous liquid; split cells
        // carry half of their internal pair inversion by convention.
        let mut inv = 0.;
        let mut below_oil = 0.;
        for s in self.slices {
            inv += s.aqueous() * (below_oil + 0.5 * s.amounts[2]);
            below_oil += s.amounts[2];
        }
        let _ = mixed;
        let sep = if a * totals[2] > EPS {
            (1. - 2. * inv / (a * totals[2])).clamp(0., 1.)
        } else {
            1.
        };
        (aq, sep)
    }
    pub fn stats(&self) -> [f32; 15] {
        let t = self.totals_ml();
        let (mix, sep) = self.indices(t);
        let w = water_liquid_properties(self.temp_c + 273.15).unwrap();
        let g = glycerol_water_properties(self.temp_c + 273.15, 1.).unwrap();
        let o = oil_properties(self.temp_c).unwrap();
        [
            t[0],
            t[1],
            t[2],
            self.temp_c,
            self.time_s,
            t.iter().sum(),
            CAPACITY_ML,
            w.density_kg_m3,
            g.density_kg_m3,
            o.0,
            w.dynamic_viscosity_pa_s,
            g.dynamic_viscosity_pa_s,
            o.1,
            mix,
            sep,
        ]
        .map(|x| x as f32)
    }
    pub fn fields(&self) -> Vec<f32> {
        let oil = oil_properties(self.temp_c).unwrap();
        self.slices
            .iter()
            .enumerate()
            .flat_map(|(i, s)| {
                let n = s.total();
                let (rho, mu) = s.effective_props(self.temp_c, self.rho_ref, oil);
                let f = if n > EPS {
                    s.amounts.map(|v| v / n)
                } else {
                    [0.; 3]
                };
                [
                    f[0],
                    f[1],
                    f[2],
                    (n / slice_capacity_ml(i)).clamp(0., 1.),
                    rho,
                    mu,
                ]
                .map(|x| x as f32)
            })
            .collect()
    }
    /// Local normalized agitation and its illustrative rotation phase. This is
    /// a reduced-order transport field, not a velocity vector or turbulent CFD.
    pub fn stir_fields(&self) -> Vec<f32> {
        self.activity
            .iter()
            .zip(self.phase)
            .flat_map(|(a, p)| [*a as f32, p.cos() as f32, p.sin() as f32])
            .collect()
    }
    /// Device-resident column layout: two vec4s per layer.
    /// Amounts are reference mL; agitation and phase are unscaled. The
    /// first layer stores the sweep parity so a checkpoint can change backend.
    pub fn gpu_state(&self) -> Vec<f32> {
        self.slices.iter().enumerate().flat_map(|(i,s)| [
            s.amounts[0] as f32,s.amounts[1] as f32,s.amounts[2] as f32,
            self.activity[i] as f32,self.phase[i] as f32,
            if i==0 {self.sweep_parity as f32} else {0.},0.,0.
        ]).collect()
    }
    /// Temperature-dependent properties and common parameters evaluated once
    /// when the host changes the temperature; no CPU cell integration.
    pub fn gpu_constants(&self) -> [f32;18] {
        let t=self.temp_c;
        let w=water_liquid_properties(t+273.15).unwrap();
        let oil=oil_properties(t).unwrap();
        let a=0.705-0.0017*t;
        let b=(4.9+0.036*t)*a.powf(2.5);
        let rw=1000.*(1.-((t-3.98)/615.).abs().powf(1.71));
        let rg=1273.-0.612*t;
        let coeff=1.78e-6*t*t-1.82e-4*t+1.41e-2;
        let ln_mu_w=1.790_f64.ln()+(-1230.-t)*t/(36100.+360.*t);
        let ln_mu_g=12100_f64.ln()+(-1233.+t)*t/(9900.+70.*t);
        let diffusion_scale=(t+273.15)/298.15*water_liquid_properties(298.15).unwrap().dynamic_viscosity_pa_s/w.dynamic_viscosity_pa_s;
        [self.rho_ref[0],self.rho_ref[1],w.density_kg_m3,w.dynamic_viscosity_pa_s,oil.0,oil.1,diffusion_scale,
         rw,rg,coeff,ln_mu_w,ln_mu_g,a,b,DZ_M,G,EPS,t].map(|x|x as f32)
    }
    /// Accept a checkpoint transactionally. Each layer's reference volume and
    /// each species' global amount are invariants of all three flux mechanisms.
    /// Check f32 error before repairing roundoff in the host checkpoint only.
    pub fn apply_gpu_state(&mut self, values:&[f32], elapsed:f64)->bool {
        if values.len()!=LAYER_COUNT*8 || !elapsed.is_finite() || elapsed<=0. {return false;}
        if values.iter().any(|q|!q.is_finite()) || !(values[5]==0. || values[5]==1.) {return false;}
        let expected=self.totals_ml();
        let mut candidate=self.slices;
        let mut activity=self.activity;
        let mut phase=self.phase;
        let mut raw=[0.;3];
        for i in 0..LAYER_COUNT {
            let v=&values[8*i..8*i+8];
            if v[..3].iter().any(|q|*q<0.) || !(0. ..=1.000001).contains(&v[3]) ||
                v[4]<0. || v[4]>std::f32::consts::TAU+1e-5 {return false;}
            let amount=[v[0] as f64,v[1] as f64,v[2] as f64];
            let volume=amount.iter().sum::<f64>();
            let old=self.slices[i].total();
            if (volume-old).abs()>old*5e-5+1e-6 || volume>slice_capacity_ml(i)+1e-3 {return false;}
            if old>EPS && volume<=EPS {return false;}
            if old<=EPS && volume>1e-6 {return false;}
            for j in 0..3 {
                raw[j]+=amount[j];
                candidate[i].amounts[j]=if volume>EPS {amount[j]*old/volume} else {0.};
            }
            activity[i]=(v[3] as f64).clamp(0.,1.);
            phase[i]=(v[4] as f64).rem_euclid(std::f64::consts::TAU);
        }
        for j in 0..3 {
            if (raw[j]-expected[j]).abs()>expected[j]*5e-5+1e-6 {return false;}
        }
        let mut delta=expected;
        for c in candidate {for j in 0..3 {delta[j]-=c.amounts[j];}}
        // Move tiny residuals locally between species without changing a row's
        // volume. This is validation/checkpoint normalization, not physics.
        for j in 0..3 {for k in 0..3 {
            if delta[j]>=0. || delta[k]<=0. {continue;}
            for c in &mut candidate {
                let v=(-delta[j]).min(delta[k]).min(c.amounts[j]);
                if v<=0. {continue;}
                c.amounts[j]-=v;c.amounts[k]+=v;delta[j]+=v;delta[k]-=v;
            }
        }}
        if delta.iter().any(|q|q.abs()>1e-8) {return false;}
        self.slices=candidate;self.activity=activity;self.phase=phase;
        self.sweep_parity=values[5] as usize;
        self.time_s=(self.time_s+elapsed).min(f32::MAX as f64);
        true
    }
    fn advance_stir_field(&mut self, h: f64, stir: f64, oil: (f64, f64)) {
        let old = self.activity;
        for i in 0..LAYER_COUNT {
            let cell = self.slices[i];
            if cell.total() <= EPS {
                self.activity[i] = 0.;
                self.phase[i] = 0.;
                continue;
            }
            let mu = cell.effective_props(self.temp_c, self.rho_ref, oil).1;
            // Fixed virtual mechanical drive: larger viscosity decreases mobility.
            // The upstream source is from the PRIOR substep; no global fan-out.
            let mobility = 1. / (1. + mu / 0.04);
            let transmit = 0.06 / DZ_M * mobility;
            let loss = 0.12 + 0.40 * (1. - mobility);
            let source = if i < 4 { stir * mobility } else { old[i - 1] };
            let target = source * transmit / (transmit + loss);
            let f = -(-(transmit + loss) * h).exp_m1();
            self.activity[i] = (old[i] + (target - old[i]) * f).clamp(0., 1.);
            self.phase[i] =
                (self.phase[i] + self.activity[i] * 6. * h).rem_euclid(std::f64::consts::TAU);
        }
        // Equal reference volumes are exchanged only at adjacent occupied faces.
        // Disjoint red/black pairs avoid a sweep carrying the whole flask at once.
        for parity in [self.sweep_parity, 1 - self.sweep_parity] {
            for i in (parity..LAYER_COUNT - 1).step_by(2) {
                let strength = self.activity[i].min(self.activity[i + 1]);
                if strength <= EPS {
                    continue;
                }
                let (left, right) = self.slices.split_at_mut(i + 1);
                let a = &mut left[i];
                let b = &mut right[0];
                let va = a.total();
                let vb = b.total();
                if va <= EPS || vb <= EPS {
                    continue;
                }
                let rate = 0.06 / DZ_M * strength;
                let f = 0.5 * (-(-2. * h * rate).exp_m1());
                let volume = va.min(vb) * f;
                let aa = a.amounts;
                let bb = b.amounts;
                let qa = volume / va;
                let qb = volume / vb;
                for j in 0..3 {
                    a.amounts[j] = aa[j] * (1. - qa) + bb[j] * qb;
                    b.amounts[j] = bb[j] * (1. - qb) + aa[j] * qa;
                }
            }
        }
    }
    pub fn advance(&mut self, dt: f64, stir: f64) {
        if !dt.is_finite() || dt <= 0. || !stir.is_finite() {
            return;
        }
        let stir = stir.clamp(0., 1.);
        let steps = (dt / 0.25).ceil().clamp(1., 512.) as usize;
        let h = dt / steps as f64;
        let oil = oil_properties(self.temp_c).unwrap();
        for _ in 0..steps {
            self.advance_stir_field(h, stir, oil);
            // Alternate sweep direction; only paired occupied volumes exchange.
            for p in 0..LAYER_COUNT - 1 {
                let i = if self.sweep_parity == 0 {
                    p
                } else {
                    LAYER_COUNT - 2 - p
                };
                let (left, right) = self.slices.split_at_mut(i + 1);
                let a = &mut left[i];
                let b = &mut right[0];
                if a.total() <= EPS || b.total() <= EPS {
                    continue;
                }

                let (rb, mb) = b.aq_props(self.temp_c, self.rho_ref);
                // Oil can move upward only by exchanging reference volume
                // with a denser aqueous parcel above. No solubility exchange.
                let settle = (1. - 0.5 * (self.activity[i] + self.activity[i + 1])).powi(2);
                let v = stokes_scale(rb - oil.0, mb, rb);
                let f = -(-h * settle * v / DZ_M).exp_m1();
                let moved = f * a.amounts[2].min(b.aqueous());
                if moved > EPS {
                    let x = b.amounts[0] / b.aqueous();
                    a.amounts[2] -= moved;
                    b.amounts[2] += moved;
                    a.amounts[0] += moved * x;
                    b.amounts[0] -= moved * x;
                    a.amounts[1] += moved * (1. - x);
                    b.amounts[1] -= moved * (1. - x);
                }
                // Unstable aqueous density gradient can overturn by exchange
                // of same-volume parcels; never sorts miscible species directly.
                let (ra, ma_now) = a.aq_props(self.temp_c, self.rho_ref);
                let (rb, mb_now) = b.aq_props(self.temp_c, self.rho_ref);
                let v = stokes_scale(rb - ra, 0.5 * (ma_now + mb_now), rb);
                let f = -(-h * settle * v / DZ_M).exp_m1();
                let n = a.aqueous().min(b.aqueous());
                if n > EPS {
                    let x = a.amounts[1] / a.aqueous();
                    let y = b.amounts[1] / b.aqueous();
                    let conv = n * f * (x - y);
                    let w = 0.5
                        * (a.aqueous_glycerol_w(self.rho_ref) + b.aqueous_glycerol_w(self.rho_ref));
                    let diff = aqueous_diffusivity(self.temp_c, w).unwrap();
                    let fd = crate::diffusion::pair_fraction(diff, h, DZ_M);
                    let delta = (conv + n * fd * (x - y)).clamp(
                        -a.amounts[0].min(b.amounts[1]),
                        a.amounts[1].min(b.amounts[0]),
                    );
                    a.amounts[1] -= delta;
                    b.amounts[1] += delta;
                    a.amounts[0] += delta;
                    b.amounts[0] -= delta;
                }
            }
            self.sweep_parity = 1 - self.sweep_parity;
        }
        self.time_s = (self.time_s + dt).min(f32::MAX as f64);
    }
}
/// A deliberately bounded low-Reynolds-number transport scale, not a fitted
/// settling time. Assumed 0.15 mm inclusion radius, rigid-sphere Stokes scale,
/// capped at Re=0.5; interfacial shape/coalescence not modeled.
fn stokes_scale(delta_rho: f64, mu: f64, rho: f64) -> f64 {
    const R: f64 = 0.00015;
    let v = (2. / 9. * G * delta_rho.max(0.) * R * R / mu).min(0.5 * mu / (2. * R * rho));
    v.max(0.)
}
