use chemlab_sim::layers::LayerModel;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct LayerWorld {
    base: Base<RefCounted>,
    world: LayerModel,
}
#[godot_api]
impl IRefCounted for LayerWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: LayerModel::default(),
        }
    }
}
#[godot_api]
impl LayerWorld {
    #[func]
    fn reset(&mut self) {
        self.world = LayerModel::default();
    }
    #[func]
    fn reset_empty(&mut self) {
        self.world = LayerModel::empty();
    }
    #[func]
    fn add_liquid(&mut self, species: i32, model_ml: f64) -> f64 {
        if species < 0 {
            return 0.;
        }
        self.world.add_liquid(species as usize, model_ml)
    }
    #[func]
    fn set_temperature(&mut self, c: f64) -> bool {
        self.world.set_temperature(c)
    }
    #[func]
    fn advance(&mut self, dt: f64, stir: f64) {
        self.world.advance(dt, stir);
    }
    #[func]
    fn stir_fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stir_fields().as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
    #[func]
    fn fields(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.fields().as_slice())
    }
}
