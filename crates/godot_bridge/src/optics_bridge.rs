use chemlab_sim::optics::{
    btb_fractions, solution_transmittance, BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL,
    BTB_ABSORPTION_REFERENCE,
};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct OpticalWorld {
    base: Base<RefCounted>,
    ph: f64,
    concentration_umol_l: f64,
    path_cm: f64,
}
#[godot_api]
impl IRefCounted for OpticalWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            ph: 7.5,
            concentration_umol_l: 8.,
            path_cm: 1.,
        }
    }
}
#[godot_api]
impl OpticalWorld {
    #[func]
    fn reset(&mut self) {
        self.ph = 7.5;
        self.concentration_umol_l = 8.;
        self.path_cm = 1.;
    }
    #[func]
    fn set_ph(&mut self, value: f64) -> bool {
        if !value.is_finite() || !(4.5..=11.).contains(&value) {
            return false;
        }
        self.ph = value;
        true
    }
    #[func]
    fn set_concentration_umol_l(&mut self, value: f64) -> bool {
        if !value.is_finite() || !(0. ..=16.).contains(&value) {
            return false;
        }
        self.concentration_umol_l = value;
        true
    }
    #[func]
    fn set_path_cm(&mut self, value: f64) -> bool {
        if !value.is_finite() || !(0.1..=2.).contains(&value) {
            return false;
        }
        self.path_cm = value;
        true
    }
    #[func]
    fn gpu_inputs(&self)->PackedFloat32Array {
        let r=BTB_ABSORPTION_REFERENCE;
        let eps=|i:usize|r[i].epsilon_m2_mol(BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL).unwrap() as f32;
        PackedFloat32Array::from([self.ph as f32,self.concentration_umol_l as f32,self.path_cm as f32,
            chemlab_sim::optics::BROMOTHYMOL_BLUE_PKA as f32,eps(0),eps(1),
            r[0].ph as f32,r[1].ph as f32,r[0].wavelength_nm as f32,r[1].wavelength_nm as f32,0.,0.].as_slice())
    }
    /// Fixed reference measurements are at different pH conditions, not an
    /// arbitrary-slider-pH spectrum. UI should label them accordingly.
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        let fractions = btb_fractions(self.ph).unwrap();
        let refs = BTB_ABSORPTION_REFERENCE;
        let concentration = self.concentration_umol_l * 0.001;
        let path = self.path_cm * 0.01;
        let transmission = refs.map(|r| {
            let eps = r
                .epsilon_m2_mol(BROMOTHYMOL_BLUE_MOLAR_MASS_KG_MOL)
                .unwrap();
            solution_transmittance(path, &[(concentration, [eps])]).unwrap()[0]
        });
        PackedFloat32Array::from(
            [
                self.ph as f32,
                self.concentration_umol_l as f32,
                self.path_cm as f32,
                fractions[0] as f32,
                fractions[1] as f32,
                transmission[0] as f32,
                transmission[1] as f32,
                refs[0].ph as f32,
                refs[1].ph as f32,
                refs[0].wavelength_nm as f32,
                refs[1].wavelength_nm as f32,
            ]
            .as_slice(),
        )
    }
}
