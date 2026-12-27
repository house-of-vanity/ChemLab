use godot::prelude::*;
use chemlab_sim::World;
#[derive(GodotClass)]
#[class(base=RefCounted)]
struct ChemWorld { base: Base<RefCounted>, world: World }
#[godot_api]
impl IRefCounted for ChemWorld { fn init(base:Base<RefCounted>)->Self { Self{base,world:World::new()} } }
#[godot_api]
impl ChemWorld {
 #[func] fn reset(&mut self){self.world=World::new();}
 #[func] fn add_water(&mut self,x:i32,z:i32,grams:f32){self.world.add_water(x.clamp(0,23) as usize,z.clamp(0,23) as usize,grams);}
 #[func] fn prepare(&mut self,dt:f32,heater:f32,cooling:f32){self.world.prepare(dt,heater,cooling);}
 #[func] fn heat_cpu(&self,dt:f32)->PackedFloat32Array{PackedFloat32Array::from(self.world.heat_cpu(dt).as_slice())}
 #[func] fn apply_heat(&mut self,data:PackedFloat32Array)->bool{self.world.apply_heat(data.as_slice())}
 #[func] fn finish(&mut self,dt:f32){self.world.finish(dt);}
 #[func] fn step_cpu(&mut self,dt:f32,heater:f32,cooling:f32){self.world.step_cpu(dt,heater,cooling);}
 #[func] fn fields(&self)->PackedFloat32Array{PackedFloat32Array::from(self.world.packed().as_slice())}
 #[func] fn stats(&self)->PackedFloat32Array{PackedFloat32Array::from(self.world.stats().as_slice())}
 #[func] fn surface(&self)->PackedFloat32Array{PackedFloat32Array::from(self.world.surface().as_slice())}
 #[func] fn vapor(&self)->PackedFloat32Array{PackedFloat32Array::from(self.world.vapor().as_slice())}
}
struct ChemLibrary;
#[gdextension]
unsafe impl ExtensionLibrary for ChemLibrary {}
