use chemlab_sim::chemistry::aldol::{AldolWorldModel, BaseContext, SPECIES};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct AldolWorld {
    base: Base<RefCounted>,
    world: AldolWorldModel,
}
#[godot_api]
impl IRefCounted for AldolWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            world: AldolWorldModel::default(),
        }
    }
}
#[godot_api]
impl AldolWorld {
    #[func]
    fn reset(&mut self, preset: i32) {
        self.world = AldolWorldModel::preset(preset);
    }
    #[func]
    fn add_species(&mut self, species: i32, units: f64) -> f64 {
        if species < 0 {
            return 0.;
        }
        self.world.add_species(species as usize, units)
    }
    #[func]
    fn advance(&mut self, dt: f64, base_kind: i32, compatible: bool) {
        self.world
            .advance(dt, BaseContext::from_ui(base_kind, compatible));
    }
    #[func]
    fn gpu_state(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
    #[func]
    fn apply_gpu_state(&mut self, values: PackedFloat32Array) -> bool {
        self.world.apply_gpu_state(values.as_slice())
    }
    #[func]
    fn gpu_constants(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(AldolWorldModel::gpu_constants().as_slice())
    }
    #[func]
    fn stats(&self) -> PackedFloat32Array {
        PackedFloat32Array::from(self.world.stats().as_slice())
    }
    #[func]
    fn species_note(&self, index: i32) -> GString {
        if index < 0 || index as usize >= SPECIES.len() {
            return "".into();
        }
        SPECIES[index as usize].enolization_note.into()
    }
}
