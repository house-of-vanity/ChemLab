use chemlab_sim::crystallization::CrystallizationModel;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct CrystalWorld {
    base: Base<RefCounted>,
    world: CrystallizationModel,
}
#[godot_api]
impl IRefCounted for CrystalWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: CrystallizationModel::default(),
        }
    }
}
#[godot_api]
impl CrystalWorld {
    #[func]
    fn reset(&mut self) {
        self.world = CrystallizationModel::default();
    }
    #[func]
    fn add_salt(&mut self, grams: f64) -> f64 {
        self.world.add_salt_kg(grams / 1000.) * 1000.
    }
    #[func]
    fn add_water(&mut self, grams: f64) -> f64 {
        self.world.add_water_kg(grams / 1000.) * 1000.
    }
    #[func]
    fn set_temperature(&mut self, celsius: f64) -> bool {
        self.world.set_temperature(celsius)
    }
    #[func]
    fn advance(&mut self, seconds: f64) {
        self.world.advance(seconds);
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
