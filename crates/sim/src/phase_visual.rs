//! Read-only projection of the ledger into bounded visual state. No chemistry,
//! rates, mass, or energy are produced by the renderer.
use crate::{atmosphere::{AIR_REFERENCE_TEMP_C,IDEAL_GAS_R_J_MOL_K}, mixture_vle::pure_psat_kpa, sandbox::{Closure, Vessel, liquid_volume}};

pub const BANDS: usize = 8;
#[derive(Debug)]
pub struct PhaseVisual {
    pub wall_saturation: [f32; BANDS],
    /// Equivalent liquid volume of condensable vapor in the actual headspace.
    pub vapor_liquid_ml: f64,
    pub max_saturation_ratio: f64,
    pub dominant_vapor: String,
    pub condensing_material: String,
    pub water_partial_kpa: f64,
    /// Accepted outgoing amounts, not absolute mechanical pressure or net flow.
    pub vent_out_mmol_s: f64,
    pub vent_water_mmol_s: f64,
    /// Bounded aerosol appearance cues, not calibrated gas opacity.
    pub headspace_water_mist: f64,
    pub vent_water_mist: f64,
}
fn smooth(lo: f64, hi: f64, x: f64) -> f64 {
    let t = ((x-lo)/(hi-lo)).clamp(0.,1.);
    t*t*(3.-2.*t)
}
impl PhaseVisual {
    pub fn from_vessel(v: &Vessel, wall: [f64; BANDS]) -> Self {
        let mut s = Self { wall_saturation: [-1.; BANDS], vapor_liquid_ml: 0.,
            max_saturation_ratio:0., dominant_vapor:String::new(), condensing_material:String::new(),
            water_partial_kpa:0., vent_out_mmol_s:0., vent_water_mmol_s:0., headspace_water_mist:0., vent_water_mist:0. };
        let multiplier = IDEAL_GAS_R_J_MOL_K*(v.temperature+273.15)/v.headspace();
        let mut dominant_volume = 0.;
        let mut dominant_cond = 0.;
        for (name,q) in &v.volatile_rates {
            let liquid = q.max(0.)*liquid_volume(name).unwrap_or(0.);
            if liquid>dominant_cond { dominant_cond=liquid; s.condensing_material=name.clone(); }
        }
        for (name,amount) in &v.inv.species {
            if amount[2]<=1e-9 { continue; }
            let partial = amount[2]*multiplier;
            if name=="Water" { s.water_partial_kpa=partial; }
            let Some(unit)=liquid_volume(name) else { continue; };
            // Evaluate the SAME phase registry as the solver, at the actual
            // wall temperature. Missing domains do not create condensation.
            let mut covered=false;
            for (i,&temperature) in wall.iter().enumerate() {
                let Some(sat) = pure_psat_kpa(name,temperature) else { continue; };
                if sat<=0. || !sat.is_finite() { continue; }
                covered=true;
                let ratio=partial/sat;
                s.wall_saturation[i]=s.wall_saturation[i].max((ratio.max(1e-5).ln()*0.56).clamp(-1.,1.) as f32);
                s.max_saturation_ratio=s.max_saturation_ratio.max(ratio);
            }
            if covered {
                let volume=amount[2]*unit;
                s.vapor_liquid_ml+=volume;
                if volume>dominant_volume { dominant_volume=volume; s.dominant_vapor=name.clone(); }
            }
        }
        // Vapor itself is transparent. A water-rich, hot headspace supports a
        // subtle aerosol cue at active condensation or accepted nucleation.
        let water_cond=v.volatile_rates.get("Water").copied().unwrap_or(0.).max(0.);
        s.headspace_water_mist=smooth(3.,48.,s.water_partial_kpa)*smooth(48.,78.,v.temperature)
            *v.boiling_visual().max(1.-(-water_cond/0.035).exp())*0.55;
        if v.closure==Closure::Open {
            s.vent_out_mmol_s=v.ambient_species.values().map(|q|(-q).max(0.)).sum();
            s.vent_water_mmol_s=(-v.ambient_species.get("Water").copied().unwrap_or(0.)).max(0.);
            // A warm moisture-bearing stream cooling into room air may form
            // droplets near its mixing edge; dry gases stay optically clear.
            // Only a presentation cue; no release dynamics or CFD inferred.
            let room_sat=pure_psat_kpa("Water",AIR_REFERENCE_TEMP_C).unwrap_or(3.17);
            let supersat=smooth(room_sat,20.,s.water_partial_kpa);
            s.vent_water_mist=(1.-(-s.vent_water_mmol_s/0.035).exp())
                * smooth(35.,75.,v.temperature)*supersat;
        }
        s
    }
}

/// Normal-scene indicator view: a local pH is a color only where actual
/// indicator is present. The fifth column is relative indicator density,
/// normalized to the whole-vessel mean (not a calibrated optical spectrum).
pub fn indicator_field(v: &Vessel) -> Vec<f32> {
    use crate::sandbox::FIELD_N;
    let mut samples=v.field_preview();
    let count=v.field.mask.iter().filter(|&&m|m!=0).count().max(1) as f64;
    let mean=v.field.total("Bromothymol blue")/count;
    for row in samples.chunks_exact_mut(5) {
        let x=(((row[0]+1.)*FIELD_N as f32*0.5).floor() as usize).min(FIELD_N-1);
        let y=((row[1]*FIELD_N as f32).floor() as usize).min(FIELD_N-1);
        let z=(((row[2]+1.)*FIELD_N as f32*0.5).floor() as usize).min(FIELD_N-1);
        let cell=x+FIELD_N*(y+FIELD_N*z);
        row[4]=if mean>1e-12 {(v.field.at("Bromothymol blue",cell)/mean).clamp(0.,1.) as f32}else{0.};
    }
    samples
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sandbox::{Sandbox,VesselKind,Phase};
    fn beaker() -> Vessel { let mut w=Sandbox::default(); let id=w.add_vessel(VesselKind::Beaker).unwrap(); w.vessels.remove(&id).unwrap() }
    #[test]
    fn warm_vapor_cool_wall_and_open_flux_only() {
        let mut v=beaker();
        v.temperature=160.; v.closure=Closure::Open;
        v.inv.add("Water",Phase::Gas,5.);
        v.ambient_species.insert("Water".into(),-0.1);
        v.ambient_species.insert("Nitrogen".into(),0.1);
        let s=PhaseVisual::from_vessel(&v,[30.,35.,40.,55.,60.,80.,100.,160.]);
        assert!(s.wall_saturation[0]>s.wall_saturation[7]);
        assert!(s.water_partial_kpa>0. && s.vapor_liquid_ml>0.);
        assert!(s.vent_water_mist>0. && s.vent_out_mmol_s==0.1);
        assert_eq!(s.dominant_vapor,"Water");
        v.closure=Closure::Sealed;
        let sealed=PhaseVisual::from_vessel(&v,[30.;BANDS]);
        assert_eq!(sealed.vent_water_mist,0.);
        assert_eq!(sealed.vent_out_mmol_s,0.);
    }
    #[test]
    fn dry_gas_or_ingress_never_creates_mist() {
        let mut v=beaker();
        v.temperature=100.; v.closure=Closure::Open;
        v.ambient_species.insert("Nitrogen".into(),-0.1);
        v.ambient_species.insert("Water".into(),0.2);
        let s=PhaseVisual::from_vessel(&v,[25.;BANDS]);
        assert_eq!(s.vent_water_mist,0.);
        assert_eq!(s.vent_water_mmol_s,0.);
        assert_eq!(s.vent_out_mmol_s,0.1);
        assert_eq!(s.headspace_water_mist,0.);
    }
    #[test]
    fn indicator_view_uses_its_own_grid_not_dominant_salt() {
        let mut v=beaker();
        let count=v.field.mask.iter().filter(|&&m|m!=0).count();
        let first=v.field.mask.iter().position(|&m|m!=0).unwrap();
        let mut blue=vec![0.;v.field.mask.len()];blue[first]=0.1;
        v.field.values.insert("Bromothymol blue".into(),blue);
        v.field.values.insert("Sodium chloride".into(),vec![1.;v.field.mask.len()]);
        let sample=indicator_field(&v);
        assert_eq!(sample.len()/5,count);
        assert_eq!(sample.chunks_exact(5).filter(|r|r[4]>0.).count(),1);
        assert_eq!(sample[4],1.);
    }
    #[test]
    fn actual_condensate_species_overrides_vapor_guess() {
        let mut v=beaker();
        v.inv.add("Water",Phase::Gas,1.);
        v.volatile_rates.insert("Ethanol".into(),0.2);
        assert_eq!(PhaseVisual::from_vessel(&v,[25.;BANDS]).condensing_material,"Ethanol");
    }
}
