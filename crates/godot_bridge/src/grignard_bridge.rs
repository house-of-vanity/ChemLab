use chemlab_sim::chemistry::grignard::{GrignardModel, GrignardRuntime};
use godot::classes::{IRefCounted, RefCounted};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct GrignardWorld {
    base: Base<RefCounted>,
    model: GrignardModel,
    runtime: GrignardRuntime,
}
#[godot_api]
impl IRefCounted for GrignardWorld {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            base,
            model: GrignardModel::default(),
            runtime: GrignardRuntime::default(),
        }
    }
}
#[godot_api]
impl GrignardWorld {
    #[func]
    fn reset(&mut self) {
        self.model = GrignardModel::default();
        self.runtime=GrignardRuntime::default();
    }
    #[func]
    fn select(&mut self, bromide: i32, carbonyl: i32, solvent: i32) -> bool {
        self.model.select(bromide as usize, carbonyl as usize, solvent as usize) && self.runtime.select(bromide as usize, carbonyl as usize, solvent as usize)
    }
    #[func]
    fn next(&mut self) -> bool {
        self.model.next()
    }
    #[func]
    fn stage(&self) -> i32 {
        self.model.stage as i32
    }
    #[func]
    fn board(&self) -> GString {
        GString::from(self.model.board().as_str())
    }
    #[func]
    fn product(&self) -> GString {
        GString::from(
            format!(
                "{} | {} | {}",
                self.model.alcohol_name(),
                GrignardModel::formula(self.model.alcohol()),
                self.model.alcohol_class()
            )
            .as_str(),
        )
    }
    #[func]
    fn compute_catalog(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.runtime.compute_catalog().as_slice())
    }
    #[func]
    fn accept_compute_snapshot(&mut self, values:PackedFloat32Array,dt:f64)->bool {
        self.runtime.accept_compute_snapshot(values.as_slice(),dt)
    }
    #[func]
    fn runtime_step(&mut self, dt:f32) { self.runtime.advance(dt as f64); }
    #[func]
    fn runtime_time(&self)->f32 { self.runtime.time as f32 }
    #[func]
    fn runtime_inventory(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.runtime.snapshot().amounts.iter().flatten().map(|q| *q as f32).collect::<Vec<_>>().as_slice())
    }
    #[func]
    fn runtime_atoms(&self)->PackedFloat32Array {
        PackedFloat32Array::from(self.runtime.atom_totals().map(|q|q as f32).as_slice())
    }
    #[func]
    fn atom_ledger(&self) -> PackedInt32Array {
        PackedInt32Array::from(self.model.total_atoms().0.map(|x| x as i32).as_slice())
    }
    #[func]
    fn organomagnesium_formula(&self) -> GString {
        GString::from(GrignardModel::formula(self.model.organomagnesium()).as_str())
    }
    #[func]
    fn alkoxide_formula(&self) -> GString {
        GString::from(GrignardModel::formula(self.model.alkoxide()).as_str())
    }
}
