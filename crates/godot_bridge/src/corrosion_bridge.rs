use chemlab_sim::corrosion::CorrosionModel;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct CorrosionWorld {
    base: Base<RefCounted>,
    world: CorrosionModel,
}
#[godot_api]
impl IRefCounted for CorrosionWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: CorrosionModel::default(),
        }
    }
}
#[godot_api]
impl CorrosionWorld {
    #[func]
    fn reset(&mut self, vacuum: bool) {
        self.world.reset(vacuum);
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
