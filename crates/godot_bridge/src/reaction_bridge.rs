use chemlab_sim::chemistry::reaction::{Reaction2x2, ESTER_K};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct EsterWorld {
    base: Base<RefCounted>,
    world: Reaction2x2,
}
#[godot_api]
impl IRefCounted for EsterWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: Reaction2x2::default(),
        }
    }
}
#[godot_api]
impl EsterWorld {
    #[func]
    fn reset(&mut self, preset: i32) {
        self.world = Reaction2x2::new(
            match preset {
                1 => [0., 0., 1., 1.],
                2 => [1., 1., 0., 1.],
                3 => [0.; 4],
                _ => [1., 1., 0., 0.],
            },
            ESTER_K,
        );
    }
    #[func]
    fn advance(&mut self, dt: f64) {
        self.world.advance(dt);
    }
    #[func]
    fn add_species(&mut self, index: i32, amount: f64) -> f64 {
        if index < 0 {
            return 0.;
        }
        self.world.add_species(index as usize, amount)
    }
    #[func]
    fn thermo(&self) -> PackedFloat32Array {
        let dh = chemlab_sim::thermochemistry::esterification_delta_h_j_mol();
        let data = [
            (dh / 1000.) as f32,
            (-dh * self.world.reaction_extent / 1000.) as f32,
        ];
        PackedFloat32Array::from(data.as_slice())
    }
    #[func]
    fn gpu_state(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.gpu_state().as_slice())
    }
    #[func]
    fn apply_gpu_state(&mut self, values: PackedFloat32Array) -> bool {
        self.world.apply_gpu_state(values.as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
