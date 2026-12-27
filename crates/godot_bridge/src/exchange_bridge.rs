use chemlab_sim::gas_exchange::GasExchange;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct ExchangeWorld {
    base: Base<RefCounted>,
    world: GasExchange,
}

#[godot_api]
impl IRefCounted for ExchangeWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: GasExchange::default(),
        }
    }
}

#[godot_api]
impl ExchangeWorld {
    #[func]
    fn reset(&mut self, preset: i32) {
        self.world.reset(preset);
    }
    #[func]
    fn set_temperature(&mut self, temp_c: f64) -> f64 {
        self.world.set_temperature(temp_c)
    }
    #[func]
    fn advance(&mut self, dt: f64) {
        self.world.advance(dt);
    }
    #[func]
    fn gpu_state(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.world.gpu_state().as_slice())
    }
    #[func]
    fn accept_gpu_state(&mut self,state:PackedFloat32Array)->bool {
        self.world.accept_gpu_state(state.as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
}
