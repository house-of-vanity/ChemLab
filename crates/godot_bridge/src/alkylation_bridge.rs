use chemlab_sim::chemistry::alkylation::Alkylation;
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct AlkylationWorld {
    base: Base<RefCounted>,
    world: Alkylation,
}
#[godot_api]
impl IRefCounted for AlkylationWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: Alkylation::default(),
        }
    }
}
#[godot_api]
impl AlkylationWorld {
    #[func]
    fn reset(&mut self) {
        self.world = Alkylation::default();
    }
    #[func]
    fn advance(&mut self, dt: f64, catalyst: bool, transfer: bool, condenser: bool) {
        self.world.advance(dt, catalyst, transfer, condenser);
    }
    #[func]
    fn accept_compute_snapshot(&mut self, values: PackedFloat32Array, dt:f64)->bool {
        self.world.accept_compute_snapshot(values.as_slice(),dt)
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
