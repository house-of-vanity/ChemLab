use chemlab_sim::{materials::glycerol_water_properties, shear::ShearLayer};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct MaterialWorld {
    base: Base<RefCounted>,
    temp_c: f64,
    glycerol: f64,
    time: f64,
}
#[godot_api]
impl IRefCounted for MaterialWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            temp_c: 25.,
            glycerol: 0.,
            time: 0.,
        }
    }
}
impl MaterialWorld {
    fn layer(&self) -> ShearLayer {
        let p = glycerol_water_properties(self.temp_c + 273.15, self.glycerol).unwrap();
        ShearLayer::new(p.density_kg_m3, p.dynamic_viscosity_pa_s, 0.01, 0.02).unwrap()
    }
}
#[godot_api]
impl MaterialWorld {
    #[func]
    fn reset(&mut self) {
        self.time = 0.;
    }
    #[func]
    fn set_material(&mut self, temp: f64, fraction: f64) {
        if temp.is_finite() && fraction.is_finite() {
            self.temp_c = temp.clamp(20., 30.);
            self.glycerol = fraction.clamp(0., 1.);
            self.time = 0.;
        }
    }
    #[func]
    fn advance(&mut self, dt: f64) {
        if dt.is_finite() && dt > 0. {
            self.time = (self.time + dt).min(1e7);
        }
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        let l = self.layer();
        let a = [
            self.temp_c,
            self.glycerol,
            self.time,
            l.density_kg_m3,
            l.viscosity_pa_s,
            l.nu_m2_s(),
            l.timescale_s(),
            l.steady_stress_pa(),
            l.hydrostatic_delta_pa(0.01),
        ]
        .map(|x| x as f32);
        PackedFloat32Array::from(a.as_slice())
    }
    #[func]
    fn profile(&self) -> PackedFloat32Array {
        let l = self.layer();
        let a: [f32; 21] =
            std::array::from_fn(|i| l.velocity_m_s(i as f64 / 20., self.time) as f32);
        PackedFloat32Array::from(a.as_slice())
    }
}
