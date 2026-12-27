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
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
