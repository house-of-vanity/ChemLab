use godot::classes::{IRefCounted, RefCounted};
use godot::prelude::*;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct ScalarGridCompute {base:Base<RefCounted>}
#[godot_api]
impl IRefCounted for ScalarGridCompute {
    fn init(base:Base<RefCounted>)->Self {Self{base}}
}
#[godot_api]
impl ScalarGridCompute {
    #[func]
    fn solve_cpu(&self,dims:Vector3i,mask:PackedInt32Array,field:PackedFloat32Array,k:f32,steps:i32)->PackedFloat32Array {
        if dims.x<=0 || dims.y<=0 || dims.z<=0 || steps<1 || steps>512{return PackedFloat32Array::new();}
        chemlab_sim::diffusion::scalar_grid_steps([dims.x as usize,dims.y as usize,dims.z as usize],
            mask.as_slice(),field.as_slice(),k,steps as usize).map_or_else(PackedFloat32Array::new,|v|PackedFloat32Array::from(v.as_slice()))
    }
}
